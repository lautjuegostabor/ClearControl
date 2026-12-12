#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/.grimoire-signing-build"
UP="$DEST/upstream"
PIN=56165783f31d3e441ae9f76df42c3cc55e239777
mkdir -p "$DEST"
rm -rf "$UP"
git init -q "$UP"
git -C "$UP" fetch --quiet --depth 1 https://github.com/barismd/BariStore.git "$PIN"
git -C "$UP" checkout -q --detach FETCH_HEAD
test "$(git -C "$UP" rev-parse HEAD)" = "$PIN"
python3 "$ROOT/Signing/patch_renewal_vendor.py" "$UP"
# Build a static library, not the Open Minis executable or UI. Only the listed
# modules are reachable. Preserve original MIT attribution.
cp "$ROOT/Signing/lib.rs" "$UP/src/lib.rs"
cp "$ROOT/Signing/setup.rs" "$UP/src/setup.rs"
printf '\n' >> "$UP/src/apple/gsa.rs"
cat "$ROOT/Signing/login_once.rs" >> "$UP/src/apple/gsa.rs"
printf '\n[lib]\nname = "grimoire_signing"\npath = "src/lib.rs"\ncrate-type = ["staticlib"]\n' >> "$UP/Cargo.toml"
printf 'pub mod rppairing;\npub mod services;\npub mod session;\npub mod tcp;\npub mod tls_psk;\npub mod xpc;\n' > "$UP/src/device/mod.rs"
printf 'pub mod record;\npub mod tlv8;\npub mod opack;\npub mod host;\n' > "$UP/src/pairing/mod.rs"
mkdir -p "$ROOT/Signing/Native" "$ROOT/App/Resources"
cp "$UP/LICENSE" "$ROOT/App/Resources/BariStore-LICENSE.txt"
cp "$UP/THIRD_PARTY_NOTICES.md" "$ROOT/App/Resources/BariStore-THIRD-PARTY-NOTICES.txt"
export SDKROOT="$(xcrun --sdk iphoneos --show-sdk-path)"
export IPHONEOS_DEPLOYMENT_TARGET=27.0
cd "$UP"
cargo build --locked --release --lib --target aarch64-apple-ios
cp target/aarch64-apple-ios/release/libgrimoire.signing.a "$ROOT/Signing/Native/libgrimoire.signing.a"
test -s "$ROOT/Signing/Native/libgrimoire.signing.a"
