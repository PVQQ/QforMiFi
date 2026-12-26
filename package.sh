#!/bin/sh
# Build the same archive for a given tree, independent of local mtimes.
set -eu
cd "$(dirname "$0")"
version=$(sh qformifi/qformifi version)
grep -Fxq "url=https://github.com/PVQQ/QforMiFi/releases/download/$version" install.sh
gzip -t qformifi/sslocal.gz
gzip -t qformifi/probe6.gz
gzip -t qformifi/xray.gz
gzip -t qformifi/LICENSES.xray.gz
test -s qformifi/LICENSE.Xray
grep -Fxq "IPV6='auto'" qformifi/settings.conf
grep -Fxq "SERVER=''" qformifi/settings.conf
grep -Fxq "PASSWORD=''" qformifi/settings.conf
out=build/release
mkdir -p "$out"
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 \
    --transform "s|^|QforMiFi-$version/|" -cf build/QforMiFi.tar \
    manage.py web/index.html web/app.js web/style.css tools/hardware.py hardware/README.md hardware/README.zh-CN.md hardware/devices.json \
    install.sh LICENSE README.md README.zh-CN.md RELEASE.md \
    xray/*.go tools/build-xray.sh tools/xray-licenses.py qformifi/xray.gz qformifi/LICENSE.Xray qformifi/LICENSES.xray.gz \
    docs/hotspots.md docs/hotspots.zh-CN.md docs/access.md docs/access.zh-CN.md tools/hotspot-check.sh tools/build-probe6.sh tools/probe6.c \
    qformifi/LICENSE.musl qformifi/probe6.gz qformifi/LICENSE.domain-list-community qformifi/LICENSE.shadowsocks-rust \
    qformifi/README.txt qformifi/direct.txt qformifi/proxy.txt qformifi/qformifi \
    qformifi/device.sh qformifi/panel.sh qformifi/settings.conf qformifi/sslocal.gz
gzip -9cn build/QforMiFi.tar >"$out/QforMiFi.tar.gz"
rm build/QforMiFi.tar
cp install.sh "$out/"
cd "$out"
sha256sum QforMiFi.tar.gz install.sh >SHA256SUMS
sha256sum -c SHA256SUMS
tar -tzf QforMiFi.tar.gz
