# Dell OptiPlex Installation Details

## Resetting the firmware

1. Press the power button and immediately and repeatedly press `F12` to start up the
   computer and enter the boot manager.
2. Select "BIOS Setup" in the "OTHER OPTIONS" category to enter the firmware settings
   utility.
3. Select the "Restore Settings" button, select "Factory Settings", and confirm the
   selection as prompted, after which point the computer will restart.
4. Immediately and repeatedly press `F12` to again enter the boot manager.
5. Select "BIOS Setup" in the "OTHER OPTIONS" category to enter the firmware settings
   utility.
6. Ensure the firmware settings are configured as follows.
   - Under "General" > "Boot Sequence", the "Boot List Option" option is set to "UEFI",
     and all boot options have been deleted using the "Delete Boot Option" button.
   - Under "System Configuration" > "SATA Operation", the "Sata Operation" option is set
     to "AHCI".
   - Under "Secure Boot" > "Secure Boot Enable", the "Secure Boot Enable" option is
     unchecked.
   - Under "Virtualization Support" > "Virtualization", the "Enable Intel Virtualization
     Technology" option is checked.
7. Select the "Apply" button if any changes were made and then select the "Exit" button.
8. Wait for the computer to restart and then press and hold the power button to power
   off the computer.

## Booting the computer from the live OS thumb drive

1. Insert the bootable thumb drive into the computer.
2. Press the power button and immediately and repeatedly press `F12` to start up the
   computer and enter the boot manager.
3. Select any instance of the thumb drive in the "UEFI BOOT" category.
   - *All such options are functionally identical; if there is more than one, choose the
     top-most option for consistency.*
