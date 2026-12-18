# Third-party notices

Linux Terminal bundles the following software. Nothing in the guest engine is downloaded at runtime.

## unkernel 0.3.0-261211-8c60aa6

Source tag: https://github.com/pithings/unkernel/tree/v0.3.0-261211-8c60aa6

Commit: 8c60aa603a3e57e385b2abc7217702faf9a6cf81

The bundled files are `dist/web.mjs`, `dist/_chunks/core.mjs`, and `dist/unkernel.wasm`.

- The Linux kernel (Linux 7.3) and kwemu inside `unkernel.wasm` are GPL-2.0-or-later.
- BusyBox 1.37.0 inside the image is GPL-2.0.
- The unkernel SDK and page code are MIT.
- The package metadata field is "MIT AND GPL-2.0-only". The upstream THIRD-PARTY.md is the more specific statement and is what this app follows: kernel and kwemu are GPL-2.0-or-later.

### Source offer

The complete corresponding source for the kernel and kwemu in the bundled `unkernel.wasm` is the Git tag `v0.3.0-261211-8c60aa6` at https://github.com/pithings/unkernel (commit 8c60aa603a3e57e385b2abc7217702faf9a6cf81), including the Alpine image build scripts in that tree.

If you cannot get that source from the link above, write to the app author and ask for it. For three years after this version is distributed, the author will provide the complete corresponding source for that kernel and kwemu, on request, for a charge no more than the cost of physically performing source distribution, as GPL-2.0 section 3 allows.

License texts shipped with the app:

- `unkernel-LICENSE` (GPL-2.0)
- `unkernel-LICENSE-MIT`
- `unkernel-THIRD-PARTY.md`

## Alpine Linux 3.24.4

File: `distros/alpine.erofs` (release asset, label kwroot, aarch64). SHA-256 `562fe5903b78ff621cb06ba89c16a07a62eb951fbbad3a2873975a09541c28bc`.

The image is built by the unkernel scripts at the tag above. Packages inside the image keep their own licenses. The guest may later install more packages with `apk`. Those packages are not part of this app binary.

## xterm.js 6.0.0

Package: `@xterm/xterm`. License: MIT. Files: `xterm/xterm.mjs`, `xterm/xterm.css`, `xterm-LICENSE`.

## xterm addon-fit 0.11.0

Package: `@xterm/addon-fit`. License: MIT. Files: `xterm/addon-fit.mjs`, `addon-fit-LICENSE`.
