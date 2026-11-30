# Silen Linux installer fixes

## Connectivity root cause

`dl.fedoraproject.org` serves an anti-bot HTML challenge for Qt's default network
user agent. The old probe received HTTP 200, so `QNetworkReply::error()` was
`NoError`; the body was a gzipped "Making sure you're not a bot!" page, not
`repomd.xml`, so the XML check silently failed and the installer stayed offline.
`curl` and requests with a normal user agent received the real repository
metadata.

The old code also cleared the online state before every check, disabled Continue
during each recheck, ignored HTTP status codes and did not expose the underlying
network error.

## Connectivity changes

- Send the explicit `Silen-Installer/0.1` user agent for repository requests.
- Check the Fedora 45 `repomd.xml` over HTTPS with redirect handling, transfer
  timeouts, a watchdog abort and HTTP 2xx validation.
- Probe `https://fedoraproject.org/static/hotspot.txt` only when the repository
  check fails, to separate repository failure from a missing internet link.
- Detect local connectivity from running non-loopback interfaces, so Wi-Fi and
  Ethernet both work.
- Listen for NetworkManager-backed `QNetworkInformation` reachability changes
  and refresh automatically after a connection appears.
- Recheck every ten seconds while the Internet page is visible, plus the
  existing background timer. Manual Refresh now repeats the real checks.
- Preserve the last state while a recheck is running, avoiding Continue flicker.
- Report four explicit states: no network, local network without internet,
  internet without the installation repository, and fully online.
- Show a concrete error detail for DNS, TLS, timeout, HTTP and unexpected-content
  failures. Do not ignore TLS certificate errors.
- Explain failed install starts instead of silently returning to the completion
  page.

## Branding corrections

- Sidebar footer: `Silen Linux 45 · x86_64`.
- Welcome text presents Silen Linux and keeps the Fedora 45 base as attribution.
- Summary: `InstantWM Wayland · Silen online installation`.
- Backend progress: `Installing Silen Linux with Anaconda`.
- Package metadata and desktop entry describe the Silen Linux installer.
- Fedora repository URLs, package names, GPG key path, Anaconda profile and EFI
  `/EFI/fedora` checks were preserved because the installation infrastructure
  uses them.

## Other installer issues fixed

- Backend package downloads now use the same explicit installer user agent.
- Backend request validation now rejects non-object payloads and missing or
  non-string fields with a readable error.
- Added explicit runtime requirements for `pykickstart` and `ca-certificates`.
- Disk list delegates use the view width to avoid drawing past the list.
- Added desktop metadata (comment, non-terminal application, display name and
  application version).

## Files modified

- `installer/src/Controller.h`
- `installer/src/Controller.cpp`
- `installer/src/main.cpp`
- `installer/qml/Main.qml`
- `installer/backend/install.py`
- `installer/silen-installer.desktop`
- `installer/README.md`
- `packages/silen-installer.spec`
- `opencode_summary.md`

The connectivity state properties are `online`, `checking`,
`connectivityState`, `connectivityMessage` and `connectivityDetail`.

## Compilation results

`cmake -S installer -B /tmp/opencode/silen-installer-build
-DSILEN_UI_TESTS=ON` and `cmake --build` completed successfully with Qt 6.11.2
and GCC 16.2.1. No warnings were emitted by the installer sources.

## Lightweight test results

- Offscreen QML preview rendered all six tested pages and passed navigation,
  account validation and installation-gate assertions.
- `python3 -m unittest discover -s installer/tests`: 4 tests passed.
- Online connectivity test reached the repository state and manual Refresh
  repeated the request successfully.
- Isolated network namespace with only loopback reported `NoNetwork`.
- Isolated namespace with a local dummy interface reported `LocalNetwork`.
- Backend fetched one pinned Fedora RPM over HTTPS, verifies its SHA256 and did
  not touch a storage device.

No ISO was built, QEMU was not started and no installation was performed.

## Remaining known issues

- Physical installation is still deliberately blocked by the validation-guest
  and disposable-VM checks. The full Anaconda installation path has not been
  validated.
- The Internet probe uses a Fedora-hosted endpoint and external
  anti-bot/firewall behavior can change. Repository reachability remains the
  required condition for Continue.
- The live image must be rebuilt with the updated installer package for these
  fixes to appear. The current Qt runtime needs its OpenSSL TLS backend and CA
  bundle as declared in the package dependencies.

## Next ISO validation

- Connect through nmtui and confirm the Internet page changes to online without
  pressing Refresh.
- Test both Wi-Fi and Ethernet, then disconnect and reconnect while the page is
  open.
- Confirm Continue is enabled only when the Fedora 45 repository is reachable
  and that the error text matches the actual failure.
- Confirm all installer pages show Silen branding while Fedora attribution
  remains in repository and package contexts.
- Keep physical installation testing gated until the disposable validation VM
  path has completed successfully.
