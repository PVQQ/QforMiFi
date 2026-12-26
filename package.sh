#!/bin/sh
# Build the same archive for a given tree, independent of local mtimes.
set -eu
cd "$(dirname "$0")"
version=$(sh qfort9/qfort9 version)
grep -Fxq "url=https://github.com/PVQQ/QforT9/releases/download/$version" install.sh
gzip -t qfort9/sslocal.gz
grep -Fxq "SERVER=''" qfort9/settings.conf
grep -Fxq "PASSWORD=''" qfort9/settings.conf
out=build/release
mkdir -p "$out"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 \
    --transform "s|^|QforT9-$version/|" -cf build/QforT9.tar \
    install.sh LICENSE README.md README.zh-CN.md RELEASE.md \
    docs/hotspots.md docs/hotspots.zh-CN.md tools/hotspot-check.sh \
    qfort9/LICENSE.domain-list-community qfort9/LICENSE.shadowsocks-rust \
    qfort9/README.txt qfort9/direct.txt qfort9/proxy.txt qfort9/qfort9 \
    qfort9/settings.conf qfort9/sslocal.gz
gzip -9cn build/QforT9.tar >"$out/QforT9.tar.gz"
rm build/QforT9.tar
cp install.sh "$out/"
cd "$out"
sha256sum QforT9.tar.gz install.sh >SHA256SUMS
sha256sum -c SHA256SUMS
tar -tzf QforT9.tar.gz
