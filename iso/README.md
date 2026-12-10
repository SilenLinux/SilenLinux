# Live ISO

Run `make iso`. The output is `out/iso/silen-linux-x86_64.iso` and
`out/iso/silen-linux-x86_64.iso.sha256`. The image uses GRUB for UEFI and
Dracut for loading the SquashFS root with a temporary writable overlay.

The live image includes Fastfetch, Vim, Nano, Tree, Less and
tools for archives and processes. It currently uses
systemd-networkd for wired DHCP. Use `ip`, `ping` and `curl` to check
network access. NetworkManager, Wi-Fi firmware and signed repository setup
are still pending.

## Test in a VM

Attach the finished image as the boot CD in an x86_64 QEMU VM with OVMF.
No virtual hard disk is required. With QEMU and OVMF installed, set
`OVMF_CODE` and `OVMF_VARS` to the firmware and matching variable template
provided by your distro. Test the same image produced by `make iso`:

```bash
(cd out/iso && sha256sum -c silen-linux-x86_64.iso.sha256)
vm_vars="$(mktemp out/work/ovmf-vars-XXXXXXXX)"
cp "$OVMF_VARS" "$vm_vars"
qemu-system-x86_64 -machine q35 -m 2048 -smp 2 \
  -drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE" \
  -drive "if=pflash,format=raw,file=$vm_vars" \
  -cdrom out/iso/silen-linux-x86_64.iso -boot d -nic user,model=virtio-net-pci
rm -f -- "$vm_vars"
```

The live console account is `silen`, with password `silen`. The root
account is locked. Use `sudo` for administrator commands. The password
and sudo access are only for the live image.

Run `python3 iso/test-live.py "$OVMF_CODE" "$OVMF_VARS"` for the serial
boot and login test. Add `--usb` to boot the same image as an emulated
USB drive. Boot logs go under `out/logs/`.

The serial test checks systemd, login, writes to the overlay, the terminal
apps, archive tools, SPK listing, DNS, reboot and shutdown. Add `--hello-package PATH`
with a self-contained GNU Hello SPK archive to also test DHCP, ping, HTTPS,
and local package installation and removal. The test serves the archive
through the VM host loopback interface.
