#!/bin/sh
set -eu

export PATH="$HOME/.cargo/bin:$PATH"
case "$PLATFORM_NAME" in
    iphoneos) target=aarch64-apple-ios ;;
    iphonesimulator) target=aarch64-apple-ios-sim ;;
    *) echo "error: Unsupported platform $PLATFORM_NAME" >&2; exit 1 ;;
esac

cd "$SRCROOT"
export WORDCRAFT_SWIFT_OUT="$DERIVED_FILE_DIR/WordCraftRust"
export CARGO_TARGET_DIR="$TARGET_TEMP_DIR/cargo"
case "$CONFIGURATION" in
    Release) profile=release ;;
    *) profile=debug ;;
esac

if [ "$profile" = release ]; then
    cargo build --locked --target "$target" -p wordcraft-ipad --release
else
    cargo build --locked --target "$target" -p wordcraft-ipad
fi

cp "$CARGO_TARGET_DIR/$target/$profile/libwordcraft_ipad.a" "$WORDCRAFT_SWIFT_OUT/"
