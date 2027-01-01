#!/bin/sh
# 构建 FilzaLCUnlock.dylib（需要 macOS + Xcode 的 iPhoneOS SDK）
set -e
cd "$(dirname "$0")"
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang -arch arm64 \
  -miphoneos-version-min=15.0 \
  -dynamiclib -framework Foundation \
  -o FilzaLCUnlock.dylib FilzaLCUnlock.m
echo "SDK: $SDK"
ls -l FilzaLCUnlock.dylib
shasum -a 256 FilzaLCUnlock.dylib
