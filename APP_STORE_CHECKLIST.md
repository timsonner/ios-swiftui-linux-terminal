# App Store checklist

Bundle ID: `com.timsonner.LinuxTerminal`

Display name: Linux Terminal

Category: Developer Tools

Version: 1.0 (1)

Minimum system: iOS 27.0 and iPadOS 27.0

## Export compliance

`ITSAppUsesNonExemptEncryption` is false. The app does not add its own encryption. Networking uses the system Network framework.

## Privacy label

Data Not Collected.

`PrivacyInfo.xcprivacy` sets tracking to false, lists no collected data types, and declares:

- UserDefaults, reason CA92.1 (terminal font size)
- File timestamp APIs, reason C617.1 (the Files mount reports modification times)

Local network purpose string: "Linux Terminal connects to servers you choose from the Linux shell, including devices on your local network."

## Review notes

Guideline 2.5.2: the unkernel engine, Alpine root image, and xterm.js files are compiled into the app bundle. The app does not download executable engine code at runtime. After networking is on, the guest may install Alpine packages with `apk`, which is the same model as iSH.

Guideline 4.7: not applicable. This is a terminal for a bundled Linux guest, not a mini-app store or executable code platform that loads third-party native apps.

The shared folder is the app Documents/Linux directory. File sharing and opening documents in place are enabled so the Files app can show it. The guest sees that folder at `/mnt/linux`.

## Device test list

These checks are for an iPhone on iOS 27, installed with `xtool dev` over USB. They are not run in this pull request. Mark each one on device:

1. The app launches and the Alpine prompt appears.
2. Accessory keys Esc, Tab, Ctrl-C, and the arrows work in the shell and in vi or less.
3. `apk add curl` works through Network.framework. `ping` shows a clear failure because this version has no ICMP ping helper.
4. `echo hi > ~/a`, then background the app and relaunch. `cat ~/a` shows hi, if IndexedDB on the `linuxterm` scheme persists.
5. The Files app shows the Linux Terminal folder. `touch /mnt/linux/x` in the guest creates a file that appears in Files.
6. VoiceOver reads each accessory key label.
