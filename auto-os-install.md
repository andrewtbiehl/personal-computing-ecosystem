# Automated operating system (OS) installation

This is living documentation of a work-in-progress approach to automating the
installation of an OS on a personal computer. There is as of yet no assurance that this
approach is generalized, optimal, successful, or even technically automated.

## Infrastructure

This procedure is currently neither hardware- nor software-agnostic; hence both the
hardware and software being used for development are listed below.

### Hardware

- One "target" computer and one "provisioning" computer
  - (Intel-based) MacBook Air (11-inch, Early 2015)
  - (Intel-based) MacBook Air (11-inch, Mid 2013)
- Two (2) USB-A to Ethernet adapters
  - *It is possible that some adapter-to-computer/OS pairings are incompatible; some
    "mixing and matching" may prove necessary.*
- Ethernet cable
- Sandisk Cruzer Blade USB-A thumb drive (8 GB)

### Software

- "Target" OS: Debian 13 (Trixie)

## Procedure

### Preliminary steps

1. Ensure that the state of the provisioning computer is functionally identical to that
   of a target computer at the conclusion of performing
   [version `v0.4.0`](https://github.com/andrewtbiehl/personal-computing-ecosystem/tree/v0.4.0)
   of this procedure.
   - *This may or may not require "bootstrapping" the state of the provisioning computer
     via an earlier version of this procedure.*
2. Perform the following steps on the provisioning computer.
   1. Clone this repository to the home directory.
   2. Build a provisioning environment data file.
      1. Connect the thumb drive, run the following command to determine its device
         identifier, and then disconnect the thumb drive.
         ```sh
         lsblk --nodeps --output ID-LINK,SIZE,TRAN
         ```
         We hereafter refer to this identifier via the placeholder `<thumb-drive-id>`.
      2. Connect one compatible Ethernet adapter, run the following command to determine
         the name assigned to the Ethernet adapter interface, and then disconnect the
         Ethernet adapter.
         ```sh
         ip address show
         ```
         We hereafter refer to this name via the placeholder `<interface-name>`.
      3. Choose a root and initial user password for the target computer. We hereafter
         refer to these choices via the placeholders `<root-password>` and
         `<user-password>`, respectively.
      4. Run the following command to add the thumb drive identifier, adapter interface,
         and root and initial user passwords to a provisioning environment data file.
         ```sh
         cat << 'EOF' > ~/personal-computing-ecosystem/provisioning.env
         THUMB_DRIVE_ID=<thumb-drive-id>
         ADAPTER_INTERFACE=<interface-name>
         ROOT_PASSWORD='<root-password>'
         USER_PASSWORD='<user-password>'
         EOF
         ```
   3. Build the live OS disk image via the following command.
      ```sh
      nix build ~/personal-computing-ecosystem/auto-exec-os \
          --extra-experimental-features "nix-command flakes" --no-link \
          --print-out-paths \
        | xargs --replace={} cp --no-preserve=mode {}/iso/auto-exec-os.iso \
          ~/personal-computing-ecosystem/
      ```
      - *The disk image will now be located at
        `~/personal-computing-ecosystem/auto-exec-os.iso`.*
   4. Write the live OS disk image onto the thumb drive.
      1. Connect the thumb drive.
      2. Unmount any auto-mounted partitions on the thumb drive, write the live OS disk
         image to the drive, and then digitally eject the drive, via the following
         command.
         ```sh
         (source ~/personal-computing-ecosystem/provisioning.env \
           && { sudo umount /dev/disk/by-id/"${THUMB_DRIVE_ID:?}"* 2>/dev/null || true; } \
           && sudo dd if=$HOME/personal-computing-ecosystem/auto-exec-os.iso \
             of=/dev/disk/by-id/"${THUMB_DRIVE_ID:?}" bs=4M conv=fsync \
           && sudo eject /dev/disk/by-id/"${THUMB_DRIVE_ID:?}")
         ```
      3. Remove the thumb drive.
   5. Generate a dummy SSH key via the following command.
      ```sh
      ssh-keygen -t ed25519 -N "" -f ~/personal-computing-ecosystem/provisioning-key
      ```
   6. Set up a local software repository for offline "netboot" installation.
      1. Download the target OS netboot installer kernel and initial ramdisk, as well as
         the Nix compressed archive, via the following command.
         ```sh
         wget --directory-prefix=$HOME/personal-computing-ecosystem/ \
           https://snapshot.debian.org/archive/debian/20261122T022821Z/dists/trixie/main/installer-amd64/20250803+deb13u8/images/netboot/debian-installer/amd64/linux \
           https://snapshot.debian.org/archive/debian/20261122T022821Z/dists/trixie/main/installer-amd64/20250803+deb13u8/images/netboot/debian-installer/amd64/initrd.gz \
           https://releases.nixos.org/nix/nix-2.35.6/nix-2.35.6-x86_64-linux.tar.xz
         ```
      2. Create some directories for the repository via the following command.
         ```sh
         (cd ~/personal-computing-ecosystem \
           && mkdir --parents ./debian-repo/pool/main \
             ./debian-repo/pool/netboot-udebs \
             ./debian-repo/dists/trixie/main/binary-amd64 \
             ./debian-repo/dists/trixie/main/debian-installer/binary-amd64)
         ```
      3. Download all packages from the manifest to the repository by repeatedly running
         the following pair of commands, as necessary.
         - Compare the expected and actual count of packages downloaded so far via the
           following command.
           ```sh
           echo "Expected downloads count: $(wc --lines \
               < ~/personal-computing-ecosystem/packages.txt)" \
             && echo "Actual downloads count: $(find \
                 ~/personal-computing-ecosystem/debian-repo/pool/main/ -maxdepth 1 \
                 \( -name "*.deb" -o -name "*.udeb" \) -printf '.' \
               | wc --bytes)"
           ```
         - Idempotently attempt to download all packages via the following command.
           ```sh
           wget --output-document=- \
               https://snapshot.debian.org/archive/debian/20261122T022821Z/dists/trixie/main/binary-amd64/Packages.gz \
               https://snapshot.debian.org/archive/debian/20261122T022821Z/dists/trixie/main/debian-installer/binary-amd64/Packages.gz \
               https://snapshot.debian.org/archive/debian/20261122T022821Z/dists/trixie/non-free/binary-amd64/Packages.gz \
             | zgrep --extended-regexp "^(Package|Filename):" \
             | awk '
               /^Package:/ { pkg=$2 }
               /^Filename:/ { url[pkg] = "https://snapshot.debian.org/archive/debian/20261122T022821Z/" $2 }
               END {
                 while ((getline < "'$HOME'/personal-computing-ecosystem/packages.txt") > 0)
                   if ($1 in url) print url[$1]
               }' \
             | xargs --max-chars=1000000 wget --no-clobber \
               --directory-prefix=$HOME/personal-computing-ecosystem/debian-repo/pool/main
           ```
      4. Move all micro packages to a separate directory in the repository, via the
         following command.
         ```sh
         mv ~/personal-computing-ecosystem/debian-repo/pool/main/*.udeb \
           ~/personal-computing-ecosystem/debian-repo/pool/netboot-udebs/
         ```
      5. Update the repository metadata to register the new packages, via the following
         command.
         ```sh
         (cd ~/personal-computing-ecosystem/debian-repo \
             && apt-ftparchive packages pool/main \
             > dists/trixie/main/binary-amd64/Packages \
             && apt-ftparchive packages pool/netboot-udebs \
             > dists/trixie/main/debian-installer/binary-amd64/Packages) \
           && gzip --no-name --keep --force \
               ~/personal-computing-ecosystem/debian-repo/dists/trixie/main/binary-amd64/Packages \
               ~/personal-computing-ecosystem/debian-repo/dists/trixie/main/debian-installer/binary-amd64/Packages \
           && printf "Component: main\nArchitecture: amd64\n" \
             > ~/personal-computing-ecosystem/debian-repo/dists/trixie/main/binary-amd64/Release \
           && printf "Component: main\nArchitecture: amd64\n" \
             > ~/personal-computing-ecosystem/debian-repo/dists/trixie/main/debian-installer/binary-amd64/Release \
           && (cd ~/personal-computing-ecosystem/debian-repo/dists/trixie \
             && apt-ftparchive \
               --config-file ~/personal-computing-ecosystem/release.conf \
               release . > Release)
         ```
      6. Generate a dummy signing key and sign the repository metadata, via the
         following command.
         ```sh
         mkdir --mode=700 ~/personal-computing-ecosystem/gnupg \
           && gpg --faked-system-time "20261123T000000" \
             --homedir ~/personal-computing-ecosystem/gnupg --batch --passphrase '' \
             --quick-generate-key "Local Debian Mirror" \
           && gpg --faked-system-time "20261123T000100" \
             --homedir ~/personal-computing-ecosystem/gnupg --batch --yes \
             --output ~/personal-computing-ecosystem/debian-repo/dists/trixie/Release.gpg \
             --detach-sign ~/personal-computing-ecosystem/debian-repo/dists/trixie/Release \
           && gpg --faked-system-time "20261123T000100" \
             --homedir ~/personal-computing-ecosystem/gnupg --batch --yes \
             --output ~/personal-computing-ecosystem/debian-repo/dists/trixie/InRelease \
             --clearsign ~/personal-computing-ecosystem/debian-repo/dists/trixie/Release \
           && gpgconf --homedir ~/personal-computing-ecosystem/gnupg --kill gpg-agent
         ```
         - *Faking the system time is done for reproducibility purposes; the specific
           time is chosen to be approximately a day after the chosen Debian snapshot
           time.*
      - *The choice to use the Debian snapshot time of `20261122T022821Z` is due to the
        fact that this was the first snapshot available on the day after the release of
        Debian version 13.8.0.*
3. Perform the following steps on the (initially powered off) target computer.
   1. Boot the computer from the live OS thumb drive.
      1. Insert the bootable thumb drive into the computer.
      2. Press the power button while holding down the `option`/`alt` key to start up
         the computer and enter the boot manager.
      3. Select any of the external drive options labeled "EFI Boot" (represented by
         yellow drive icons).
         - *All options are functionally identical; if there is more than one, choose
           the left-most option for consistency.*
   2. Once the live OS has booted, run the following command to determine the device
      identifier of the internal drive.
      ```sh
      lsblk --nodeps --output ID-LINK,SIZE,TRAN
      ```
      We hereafter refer to this identifier via the placeholder `<internal-drive-id>`.
   3. Power off the computer via the following command.
      ```sh
      poweroff
      ```
   4. Remove the thumb drive.
4. On the provisioning computer, run the following command to append the internal drive
   identifier to the provisioning environment data file.
   ```sh
   cat << 'EOF' >> ~/personal-computing-ecosystem/provisioning.env
   INTERNAL_DRIVE_ID=<internal-drive-id>
   EOF
   ```

### Installation steps

1. Perform the following steps on the provisioning computer.
   1. Ensure the computer is disconnected from the internet.
   2. Connect the Ethernet adapter with the name `<interface-name>` to the computer.
   3. Run the full provisioning installation script via the following command.
      ```sh
      sudo --preserve-env=HOME bash ~/personal-computing-ecosystem/provision.sh
      ```
      - *Once the full installation has completed, the target computer will shut down.*
2. Perform the following steps on the (initially powered off) target computer.
   1. Reset the firmware.
      1. Follow [Apple's official directions](https://support.apple.com/en-us/102539) to
         reset NVRAM and then power off the computer again.
   2. Connect the target computer to the provisioning computer via the Ethernet cable
      and adapters.
   3. Boot the computer from the live OS thumb drive.
      1. Insert the bootable thumb drive into the computer.
      2. Press the power button while holding down the `option`/`alt` key to start up
         the computer and enter the boot manager.
      3. Select any of the external drive options labeled "EFI Boot" (represented by
         yellow drive icons).
         - *All options are functionally identical; if there is more than one, choose
           the left-most option for consistency.*
