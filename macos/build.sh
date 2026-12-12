#!/bin/sh
# Membangun "build/Chat Toko.app" untuk Mac Intel dan Apple Silicon.
set -eu
cd "$(dirname "$0")/.."
APP="build/Chat Toko.app"
rm -rf "$APP" build/ikon.iconset
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" build/ikon.iconset

for arsitektur in x86_64 arm64; do
    swiftc -O -parse-as-library -target "$arsitektur-apple-macosx14.0" -o "build/ChatToko-$arsitektur" \
        macos/Inti.swift macos/Web.swift macos/ChatToko.swift
done
lipo -create -output "$APP/Contents/MacOS/ChatToko" build/ChatToko-x86_64 build/ChatToko-arm64

cp macos/Info.plist "$APP/Contents/"
cp core/shopee.js "$APP/Contents/Resources/"
for ukuran in 16 32 128 256; do
    sips -s format png -z $ukuran $ukuran windows/ChatToko.ico --out "build/ikon.iconset/icon_${ukuran}x${ukuran}.png" >/dev/null
    sips -s format png -z $((ukuran * 2)) $((ukuran * 2)) windows/ChatToko.ico --out "build/ikon.iconset/icon_${ukuran}x${ukuran}@2x.png" >/dev/null
done
iconutil -c icns build/ikon.iconset -o "$APP/Contents/Resources/ChatToko.icns"

codesign --force --sign - "$APP"
echo "Selesai: $APP"
