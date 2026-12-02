# Installation validation, 2 December 2026

## Confirmed account failure

Two fresh installation attempts used the normal graphical wizard and polkit authentication with disposable 32 GiB QCOW2 disks and UEFI firmware. The first reproduced the reported administrator password failure. The second completed installation after the account-label fix.

The first guest journal recorded chpasswd exit 1 with stderr
`chpasswd: cannot lock /etc/passwd; try again later.`
SELinux denied passwd_t write access to /etc/.pwd.lock, labelled default_t.
The account databases themselves already had their expected labels.
Relabelling the lock exposed another denial when replacing the shadow- backup, labelled etc_t.
Relabelling the existing account backups allowed the same password write to return 0 with empty stderr while SELinux remained enforcing.

The account hook now restores policy labels on the four account databases and their existing backups and persistent lock before delegating password setup to Anaconda. Optional files are checked for existence. Relabelling errors remain fatal.

Exact guest packages were anaconda-core 45.30-1.fc45, shadow-utils 4.20.0-2.fc45, pam 1.7.2-4.fc45, selinux-policy-targeted 45.23-1.fc45 and libxcrypt 4.5.2-4.fc45.

## Other verified fixes

The backend output reader now observes Anaconda process exit even if a descendant retains the output pipe. A regression test keeps an inherited writer open and verifies prompt fatal-error reporting, including an unterminated final error line.

The collapsed QML log view suspends text layout while preserving the bounded transcript. A 1,000-message UI test exceeded 90 seconds before the change and completed in 226 ms afterward. The UI regression suite exercises completion, failure and compact layouts. The visual design is preserved.

## End-to-end evidence

The successful installation used builder/output/20261202T154727Z-32322/Silen-Linux-1.0-x86_64.iso, SHA-256
`1c3ec65a726726f3480674890369fcf9a85ece9153a0d533cc76d28555f5fe78`.
The backend logged “Installation verified successfully” at approximately 17:53 CET.

Boots with the ISO detached authenticated the configured administrator password at the serial login. Checks passed for password-authenticated sudo, locked root, wheel membership, home ownership, SELinux enforcing, SDDM, NetworkManager, resolved, DNS and HTTPS, essential utilities, en_US.UTF-8, UTC, Silen branding, the installation verification marker, and UEFI/GRUB files and firmware entries.

The first installed boot recorded successful SDDM PAM authentication and started InstantWM. Subsequent graphical tests failed to obtain the InstantWM control socket. Virgl framebuffer capture was unavailable, and later boots recorded a greeter without a graphical login attempt. Graphical login automation and rendered desktop operation remain incompletely verified. Further retries were stopped after collecting the SDDM journal and session evidence.

The final ISO in builder/output/20261202T165858Z-44140 additionally contains the collapsed-log UI fix. The account backend is identical to the successful installation. This final UI revision passed host Qt tests. A full installation was not repeated for that UI-only change.

## Resource controls and slowdown

All VMs used 4 GiB guest RAM, two virtual CPUs, one VM at a time, a dedicated systemd scope with MemoryMax=7G, MemoryHigh=6G and MemorySwapMax=0. The monitor sampled RSS, cgroup current/peak memory and host MemAvailable every two seconds, with a 1.5 GiB low-memory shutdown threshold.

Peak measured RSS was 5.23 GiB and cgroup peak was 6.00 GiB. Minimum sampled host MemAvailable was 2.11 GiB. Total RAM minus minimum MemAvailable was 13.43 GiB, a host pressure proxy including other applications and unreclaimable memory. VM swap was prohibited. No cgroup OOM kill occurred. MemoryHigh throttling occurred, with approximately 0.195 seconds cumulative memory stall at the investigated slowdown.

Builds ran separately capped at MemoryMax=7G, MemoryHigh=5G and MemorySwapMax=0 with 25-minute timeouts. Complete build peaks were not retained.

KVM was unavailable because the host kernel reported “VMX (outside TXT) disabled by BIOS”. The exposed CPU flags lacked vmx and /dev/kvm was absent. QEMU used TCG and approximately 197% host CPU. Active RPM trigger scripts, gtk-update-icon-cache, dracut, Plymouth population and fc-match were observed. Disk I/O and process CPU times advanced during the apparent 607/607 pause. Anaconda and Silen post-install scripts each regenerate initramfs.

## Diagnostics and limits

Sanitized failure evidence is under builder/output/account-e2e/diagnostics.
Successful-install diagnostics are in builder/output/account-e2e-fixed/diagnostics.tgz.
Activity probes, account status probes, memory samples, installation and installed-boot transcripts are retained in those evidence directories. Credentials and password hashes are excluded from this report.

The stale GUI progress capture preceded the collapsed-log fix. Real completion-screen return to desktop and the Reboot now/later buttons have not been verified end to end with that final UI revision. Qt regression checks cover their interface states.

Physical Wi-Fi, hardware graphics, physical disk/firmware combinations and Secure Boot remain untested.

All test QEMU processes were stopped. Disposable disk images, firmware variable copies, credential fixtures and frame streams were removed after preserving useful logs and captures. The pre-existing branding/plymouth/splash.png modification is outside this commit.
