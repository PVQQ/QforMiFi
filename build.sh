#!/bin/sh
# Download the official ARMv7 build of sslocal, verify it, and pack t9proxy.tar.
# Needs curl, tar with xz, gzip and sha256sum.
set -eu
ver=v1.25.0
file=shadowsocks-$ver.armv7-unknown-linux-musleabihf.tar.xz
sha=12cd87a248c6d19ea2a0a4a8d7189ca9198a960fd1eeed027826e06ba2bb81d8
cd "$(dirname "$0")"
mkdir -p build
[ -f "build/$file" ] || curl -fL -o "build/$file" "https://github.com/shadowsocks/shadowsocks-rust/releases/download/$ver/$file"
echo "$sha  build/$file" | sha256sum -c -
tar -xJf "build/$file" -C build sslocal
gzip -9cn build/sslocal >t9proxy/sslocal.gz
tar --owner=0 --group=0 --numeric-owner --format=ustar -cf t9proxy.tar t9proxy
echo "Built t9proxy.tar"
