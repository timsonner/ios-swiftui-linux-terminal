# Linux Terminal

A SwiftUI terminal for iPhone and iPad that boots Alpine Linux 3.24 (aarch64) inside the app.

The guest runs on the bundled [unkernel](https://github.com/pithings/unkernel) engine (0.3.0-261211-8c60aa6) in a native SwiftUI `WebView`, drawn with xterm.js. TCP and DNS go through Network.framework. The guest home directory lives on a data disk in IndexedDB. A folder the Files app can see is mounted in the guest at `/mnt/linux`.

Requires iOS 27 or iPadOS 27. unkernel needs WebAssembly JSPI, which ships in that system. Lockdown Mode and any build without JSPI stop on the support screen instead of booting.

## What you can do

- Use the Alpine shell as user `user` (uid 1000). Home is `/home/user`. `/root` is not writable.
- Type with the hardware keyboard, or with the Escape, Tab, Control, arrows, and symbol bar. Control latches for the next typed character.
- Paste with the Paste key. The key uses SwiftUI `PasteButton`.
- Reach the shared folder at `/mnt/linux`. The same files are in the app's Documents/Linux folder, which the Files app can open. Attribute reads can lag by about 1 second because of the guest mount cache.
- Install packages with `apk` once the network is up. Those packages are fetched by the guest, not by the app binary.
- Keep guest files across relaunches when IndexedDB on the page origin says the data disk is persistent. If it is not, the app shows "Changes will not be kept after closing" and still boots.

UDP is not forwarded. UDP other than the guest DHCP and DNS path gets ICMP port unreachable, so clients fall back to TCP. There is no ping helper, so `ping` fails with an administrative prohibition instead of hanging. TLS uses the address the guest picked. The guest sets SNI.

## Build on Omarchy with xtool

This repo is a Swift package plus `xtool.yml`.

```sh
xtool dev
```

`xtool dev` builds the iOS app and installs it over USB. The product name is `LinuxTerminal`. The bundle id is `com.timsonner.LinuxTerminal`.

The deployment target is iOS 27.0. The app target uses SwiftUI and WebKit only. It does not use UIKit views, `UIViewRepresentable`, or `WKWebView` directly. The page is a `WebPage` loaded through the `linuxterm` URL scheme.

## Tests on Linux

The portable core (`LinuxTerminalCore`) builds and tests on Linux. The app target is compiled only on Apple platforms, so an xtool build is still required before a device run.

```sh
swift build --target LinuxTerminalCore
swift test
bash scripts/verify-vendor.sh
bash scripts/check-swift-hygiene.sh
python3 -c "from PIL import Image; im=Image.open('Resources/AppIcon.png'); print(im.size, im.mode)"
```

`verify-vendor.sh` checks `Vendor/SHA256SUMS` against the bundled engine, xterm files, and license texts. `scripts/fetch-vendor.sh` re-downloads the pinned unkernel release, Alpine image, and xterm packages and copies them into place. It is an upgrade tool, not a build step.

## How the guest starts

1. The app loads `linuxterm://app/index.html` from files copied into the bundle.
2. `boot.js` imports unkernel, runs `checkSupport()`, and stops if JSPI or WebAssembly is missing.
3. It compiles `unkernel.wasm` and serves `alpine.erofs` from memory as a read-only block device. The distro is not loaded by URL, because that path needs HTTP range responses and this app does not depend on them.
4. It opens the IndexedDB data disk from the template stored in the kernel image. `resetDataDisk()` runs first when Settings asks to reset Linux data.
5. It creates the kernel with 512 MiB of memory, falling back to 384 then 256, a Network.framework TCP backend, and the Files mount.

512 MiB is a starting value. Change it only after a device report.

Leaving the app calls `vm.sync()` from the scene phase change. SwiftUI has no background task API here, so that sync is best effort. IndexedDB on a custom scheme origin is also unconfirmed until the device check in `APP_STORE_CHECKLIST.md`.

## Layout

- `Sources/LinuxTerminalCore` is the Linux-testable bridge, path, and key code.
- `Sources/LinuxTerminal` is the SwiftUI app, the WebKit page, Network.framework, and the shared folder.
- `Sources/LinuxTerminal/Resources/Engine` is the bundled engine and the page script.
- `Vendor/licenses` and the app Licenses screen carry the GPL and MIT texts.

## Licenses

See `THIRD-PARTY.md`. The kernel and kwemu inside `unkernel.wasm` are GPL-2.0-or-later. That file includes the source offer for tag `v0.3.0-261211-8c60aa6`. xterm.js and addon-fit are MIT. Alpine packages keep their own licenses.
