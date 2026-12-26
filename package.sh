#!/bin/sh
# Build the same archive for a given tree, independent of local mtimes.
set -eu
cd "$(dirname "$0")"
version=$(sh qfort9/qfort9 version)
grep -Fxq "url=https://github.com/PVQQ/QforMiFi/releases/download/$version" install.sh
gzip -t qfort9/sslocal.gz
gzip -t qfort9/probe6.gz
gzip -t qfort9/xray.gz
gzip -t qfort9/LICENSES.xray.gz
test -s qfort9/LICENSE.Xray
grep -Fxq "IPV6='auto'" qfort9/settings.conf
grep -Fxq "SERVER=''" qfort9/settings.conf
grep -Fxq "PASSWORD=''" qfort9/settings.conf
out=build/release
mkdir -p "$out"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 \
    --transform "s|^|QforMiFi-$version/|" -cf build/QforMiFi.tar \
    install.sh LICENSE README.md README.zh-CN.md RELEASE.md \
    xray/*.go tools/build-xray.sh tools/xray-licenses.py qfort9/xray.gz qfort9/LICENSE.Xray qfort9/LICENSES.xray.gz \
    docs/hotspots.md docs/hotspots.zh-CN.md docs/access.md docs/access.zh-CN.md tools/hotspot-check.sh tools/build-probe6.sh tools/probe6.c \
    qfort9/LICENSE.musl qfort9/probe6.gz qfort9/LICENSE.domain-list-community qfort9/LICENSE.shadowsocks-rust \
    qfort9/README.txt qfort9/direct.txt qfort9/proxy.txt qfort9/qfort9 \
    qfort9/device.sh qfort9/qformifi qfort9/settings.conf qfort9/sslocal.gz
gzip -9cn build/QforMiFi.tar >"$out/QforMiFi.tar.gz"
rm build/QforMiFi.tar
cp install.sh "$out/"
cd "$out"
# The original T9 updater requests this filename and an exact manifest entry.
cp QforMiFi.tar.gz QforT9.tar.gz
sha256sum QforMiFi.tar.gz QforT9.tar.gz install.sh >SHA256SUMS
sha256sum -c SHA256SUMS
tar -tzf QforMiFi.tar.gz
