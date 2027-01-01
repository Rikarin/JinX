# Real machines

No machine is supported yet, and none has been tried. Which two are to be the
first, one for each architecture, is open:
[#9](https://github.com/Rikarin/JinX/issues/9).

## What there is for any machine

- The image starts by UEFI from a disk of any common kind: USB, NVMe, SATA, and SD
  or eMMC. Their drivers are in the kernel itself, since there is no initramfs.
  `scripts/run-vm.sh --disk usb` and `--disk nvme` start it that way in QEMU, and
  CI does with each image.
- The screen works as the firmware left it until a driver takes it over: one size,
  and drawn by the processor.
- Keyboards, mice and storage on USB, and touchpads over I2C.

## What comes with the first two

- The driver of the GPU and, in Mesa, what draws with it.
- Firmware for the GPU, Wi-Fi, Bluetooth and sound, and the processor's microcode:
  a recipe from a pinned `linux-firmware` with the files of those machines alone,
  as all of it is larger than a root slot, and each file's license beside it in
  `/usr/share/licenses`.
- Wi-Fi itself, for which the image has no program yet.
- Sleeping and waking, tried by hand, since QEMU cannot show it.

## What to choose by

- Every part has a driver in the kernel that is pinned. Nothing is patched in.
- The firmware is UEFI, and its keys can be replaced, for a start that is verified.
- On arm64 the machine is described by ACPI, or its device tree is in the kernel.
  Apple's are neither: their drivers are not in the kernel.
- Someone has it on the desk, and can spare it.
