# Silen Installer

Build the frontend on Fedora 45 with gcc-c++, CMake, qt6-qtbase-devel and qt6-qtdeclarative-devel. The runtime also uses qt6-qtwayland and the QML Basic Controls shipped in qt6-qtdeclarative.

```sh
cmake -S installer -B builder/cache/qt-preview -DCMAKE_CXX_COMPILER=/usr/bin/g++
cmake --build builder/cache/qt-preview
builder/cache/qt-preview/silen-installer
```

Run the preview as your desktop user. The window opens on Welcome. A checkout does not install or authorize the privileged backend. The Internet page checks the Fedora 45 repository's repomd.xml over HTTPS with an explicit installer user agent, then distinguishes no link, local-only access, an unreachable repository and a fully online system. NetworkManager reachability and a ten-second page timer trigger fresh checks. Open Network Setup launches foot with nmtui. Destination discovery requires the packaged read-only inventory helper.

QML handles navigation, styling and form state. The C++ controller validates the account, talks to Qt Network, reads the JSON disk inventory asynchronously and streams output from pkexec. Passwords travel to the helper through a pipe. The helper hashes the password through OpenSSL's standard input and gives Anaconda a mode-0600 Kickstart file in a private temporary directory on tmpfs. The destination defaults come from an explicit manifest rather than the running overlay.

The development backend permits writes only in the designated OVMF fixture. It verifies the live boot, target serial, minimum capacity, device topology, mount status, signatures and confirmation. Other systems can explore the interface. The backend downloads the pinned Fedora RPMs, checks each digest and verifies signatures against an isolated key database before starting Anaconda. The three local instantOS packages come from the live medium. Anaconda owns partitioning, filesystems, bootloader installation and the base-system transaction.

Run the storage and account rejection tests with `PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s installer/tests`. To render the interface offscreen and exercise form validation, run the following from the project root.

```sh
cmake -S installer -B builder/cache/qt-preview -DSILEN_UI_TESTS=ON -DCMAKE_CXX_COMPILER=/usr/bin/g++
cmake --build builder/cache/qt-preview
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software builder/cache/qt-preview/installer-ui-test builder/output/installer-preview branding/plymouth/splash.png
```
