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
- USB-A thumb drive (8 GB)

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
2. Clone this repository to the home directory on the provisioning computer.
3. Build the live OS disk image on the provisioning computer via the following command.
   ```sh
   nix build ~/personal-computing-ecosystem/auto-exec-os \
     --extra-experimental-features "nix-command flakes"
   ```
   - *The disk image will now be located at `~/result/iso/`.*
4. Use the provisioning computer to write the live OS disk image onto the thumb drive.
   1. Open the GNOME Disks application.
   2. Connect the thumb drive and select it inside GNOME Disks.
   3. Click "Drive Options" ("&#8942;" icon) and then click "Restore Disk Image...".
   4. Select the disk image file as the "Image to Restore", click "Start Restoring...",
      and click "Restore".
   5. Click "Power off this disk" ("&#9211;" icon).
   6. Remove the thumb drive.
5. Set up a local software repository for offline "netboot" installation.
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
   6. Generate a dummy signing key and sign the repository metadata, via the following
      command.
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
      - *Faking the system time is done for reproducibility purposes; the specific time
        is chosen to be approximately a day after the chosen Debian snapshot time.*
   - *The choice to use the Debian snapshot time of `20261122T022821Z` is due to the
     fact that this was the first snapshot available on the day after the release of
     Debian version 13.8.0.*
6. Perform the following steps on the provisioning computer.
   1. Connect one compatible Ethernet adapter to the computer.
   2. Run the following command to determine the name assigned to the Ethernet adapter
      interface.
      ```sh
      ip address show
      ```
      We hereafter refer to this name via the placeholder `<interface-name>`.
   3. Run the following command to add the adapter interface to a provisioning
      environment data file.
      ```sh
      echo ADAPTER_INTERFACE=<interface-name> \
        > ~/personal-computing-ecosystem/provisioning.env
      ```
   4. Disconnect the Ethernet adapter from the computer.

### Installation steps

1. Perform the following steps on the provisioning computer.
   1. Ensure the computer is disconnected from the internet.
   2. Connect the Ethernet adapter with the name `<interface-name>` to the computer.
   3. Open a new shell session to start up a DHCP server bound to the Ethernet adapter
      interface.
      1. Run the following command to assign the static IP address `192.168.1.1` to the
         adapter interface.
         ```sh
         source ~/personal-computing-ecosystem/provisioning.env \
           && sudo ip address add 192.168.1.1/24 dev "$ADAPTER_INTERFACE" \
           && sudo ip link set dev "$ADAPTER_INTERFACE" up
         ```
      2. Start up the DHCP server via the following command.
         ```sh
         source ~/personal-computing-ecosystem/provisioning.env \
           && sudo dnsmasq \
             --interface="$ADAPTER_INTERFACE" \
             --dhcp-boot=http://192.168.1.1:8000/preseed.txt \
             --dhcp-range=192.168.1.2,192.168.1.2,2m \
             --dhcp-option=6,192.168.1.1 \
             --dhcp-leasefile=/tmp/dnsmasq.leases \
             --no-hosts \
             --port=0 \
             --no-daemon
         ```
   4. Open a new shell session and start up an HTTP server that serves the contents of
      this repository via the following command.
      ```sh
      python3 -m http.server --directory ~/personal-computing-ecosystem
      ```
   5. Open a new shell session and run the following command.
      ```sh
      until grep --quiet "nixos" /tmp/dnsmasq.leases 2>/dev/null; do sleep 5; done \
        && until sshpass -p dummy-password ssh -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@192.168.1.2 true \
          2>/dev/null; do sleep 5; done \
        && sshpass -p dummy-password ssh -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null root@192.168.1.2 \
          < ~/personal-computing-ecosystem/os-installation-setup.sh \
        && until grep --quiet "debian" /tmp/dnsmasq.leases 2>/dev/null; do sleep 5; \
          done \
        && until sshpass -p dummy-password ssh -o StrictHostKeyChecking=no \
          -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 root@192.168.1.2 true \
          2>/dev/null; do sleep 5; done \
        && ansible-playbook \
          --inventory 192.168.1.2, --user root \
          --extra-vars ansible_password=dummy-password \
          --ssh-common-args='-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null' \
          ~/personal-computing-ecosystem/os-post-installation-setup.yaml
      ```
      - *This will prepare the provisioning computer to trigger the automatic OS
        installation (on the target computer), wait until the target computer restarts, and
        then run all post-installation setup steps. Once the post-installation setup has
        completed, the target computer will shut down.*
2. Perform the following steps on the (initially powered off) target computer.
   1. Follow [Apple's official directions](https://support.apple.com/en-us/102539) to
      reset NVRAM and then power off the computer again.
   2. Connect the target computer to the provisioning computer via the Ethernet cable
      and adapters.
   3. Insert the bootable thumb drive into the computer.
   4. Press the power button while holding down the `option`/`alt` key to start up the
      computer and enter the boot manager.
   5. Select any of the external drive options labeled "EFI Boot" (represented by yellow
      drive icons).
      - *All options are functionally identical; if there is more than one, choose the
        left-most option for consistency.*
3. On the provisioning computer, shut down both the DHCP server and the HTTP server and
   then reset the adapter interface configuration via the following command.
   ```sh
   source ~/personal-computing-ecosystem/provisioning.env \
     && sudo rm /tmp/dnsmasq.leases \
     && sudo ip address delete 192.168.1.1/24 dev "$ADAPTER_INTERFACE"
   ```

## Notes

- ***SECURITY WARNING**: Both the root and new user passwords have been hard-coded as
  'password'. This is a weak password choice. Moreover, it is obviously not a good
  practice to use the same password as both the root and new user password. Both
  practices should be avoided in any production setting.*
