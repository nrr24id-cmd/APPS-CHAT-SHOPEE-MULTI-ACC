#!/bin/sh
# Mengompilasi dan menjalankan uji.
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
swiftc -parse-as-library -o build/uji macos/uji.swift $(ls macos/Inti.swift macos/Web.swift 2>/dev/null)
./build/uji
