#!/bin/sh
# Rebuild the ARMv7 probe from source on Ubuntu 24.04 (gcc-arm-linux-gnueabihf).
set -eu
cd "$(dirname "$0")/.."
mkdir -p build
work=$PWD/build/probe-build
mkdir -p "$work"
file=musl-1.2.6.tar.gz
sha=d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a
cc=arm-linux-gnueabihf-gcc
(
    cd "$work"
    if [ ! -f "$file" ]; then
        curl --retry 3 -fsSL "https://musl.libc.org/releases/$file" -o "$file"
    fi
    echo "$sha  $file" | sha256sum -c -
    tar xzf "$file"
    cd musl-1.2.6
    CC=$cc CROSS_COMPILE=arm-linux-gnueabihf- ./configure --disable-shared \
        --target=arm-linux-musleabihf --enable-wrapper=gcc --prefix="$work/out" >/dev/null
    make -s -j2 install >/dev/null
    cp COPYRIGHT "$work/LICENSE.musl"
)
REALGCC=$cc "$work/out/bin/musl-gcc" -std=c99 -static -Os -s -Wall -Wextra -Werror \
    -Wl,--gc-sections,--build-id=none -fno-ident -o build/probe6 tools/probe6.c
gzip -9cn build/probe6 >build/probe6.gz
