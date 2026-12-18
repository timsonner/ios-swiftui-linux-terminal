#!/bin/sh
set -eu
cd "$(dirname "$0")/.."

unkernel_version="0.3.0-261211-8c60aa6"
xterm_version="6.0.0"
fit_version="0.11.0"
root="$(pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

echo "Downloading unkernel ${unkernel_version}"
curl -fsSL "https://registry.npmjs.org/unkernel/-/unkernel-${unkernel_version}.tgz" -o "$work/unkernel.tgz"
tar -xzf "$work/unkernel.tgz" -C "$work"

echo "Downloading Alpine image"
curl -fsSL "https://github.com/pithings/unkernel/releases/download/v${unkernel_version}/alpine.erofs" -o "$work/alpine.erofs"

echo "Downloading xterm ${xterm_version} and addon-fit ${fit_version}"
curl -fsSL "https://registry.npmjs.org/@xterm/xterm/-/xterm-${xterm_version}.tgz" -o "$work/xterm.tgz"
curl -fsSL "https://registry.npmjs.org/@xterm/addon-fit/-/addon-fit-${fit_version}.tgz" -o "$work/fit.tgz"
mkdir -p "$work/xterm" "$work/fit"
tar -xzf "$work/xterm.tgz" -C "$work/xterm"
tar -xzf "$work/fit.tgz" -C "$work/fit"

engine="$root/Sources/LinuxTerminal/Resources/Engine"
licenses="$root/Sources/LinuxTerminal/Resources/Licenses"
vendor="$root/Vendor/licenses"
mkdir -p "$engine/dist/_chunks" "$engine/distros" "$engine/xterm" "$licenses" "$vendor"

cp "$work/package/dist/web.mjs" "$engine/dist/web.mjs"
cp "$work/package/dist/_chunks/core.mjs" "$engine/dist/_chunks/core.mjs"
cp "$work/package/dist/unkernel.wasm" "$engine/dist/unkernel.wasm"
cp "$work/alpine.erofs" "$engine/distros/alpine.erofs"
cp "$work/xterm/package/lib/xterm.mjs" "$engine/xterm/xterm.mjs"
cp "$work/xterm/package/css/xterm.css" "$engine/xterm/xterm.css"
cp "$work/fit/package/lib/addon-fit.mjs" "$engine/xterm/addon-fit.mjs"

cp "$work/package/LICENSE" "$vendor/unkernel-LICENSE"
cp "$work/package/LICENSE-MIT" "$vendor/unkernel-LICENSE-MIT"
cp "$work/package/THIRD-PARTY.md" "$vendor/unkernel-THIRD-PARTY.md"
cp "$work/xterm/package/LICENSE" "$vendor/xterm-LICENSE"
cp "$work/fit/package/LICENSE" "$vendor/addon-fit-LICENSE"
cp "$vendor/unkernel-LICENSE" "$licenses/unkernel-LICENSE"
cp "$vendor/unkernel-LICENSE-MIT" "$licenses/unkernel-LICENSE-MIT"
cp "$vendor/unkernel-THIRD-PARTY.md" "$licenses/unkernel-THIRD-PARTY.md"
cp "$vendor/xterm-LICENSE" "$licenses/xterm-LICENSE"
cp "$vendor/addon-fit-LICENSE" "$licenses/addon-fit-LICENSE"

sha256sum -c Vendor/SHA256SUMS
echo "Vendor files match Vendor/SHA256SUMS"
