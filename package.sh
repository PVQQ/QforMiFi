#!/bin/sh
# Build the same archive for a given tree, independent of local mtimes.
set -eu
cd "$(dirname "$0")"
version=$(sh qformifi/qformifi version)
grep -Fxq "url=https://github.com/PVQQ/QforMiFi/releases/download/$version" install.sh
gzip -t qformifi/sslocal.gz
gzip -t qformifi/probe6.gz
gzip -t qformifi/mifiweb.gz
gzip -t qformifi/xray.gz
gzip -t qformifi/LICENSES.xray.gz
test -s qformifi/LICENSE.Xray
grep -Fxq "IPV6='auto'" qformifi/settings.conf
grep -Fxq "SERVER=''" qformifi/settings.conf
grep -Fxq "PASSWORD=''" qformifi/settings.conf
out=build/release
mkdir -p "$out"
pack() {
    name=$1
    shift
    tar "$@" --sort=name --owner=0 --group=0 --numeric-owner --mtime=@0 \
    --transform "s|^|QforMiFi-$version/|" -cf build/QforMiFi.tar \
    device/*.h device/*.c tools/build-web.sh web/device.js manage.py web/index.html web/app.js web/style.css tools/hardware.py hardware/README.md hardware/README.zh-CN.md hardware/devices.json \
    install.sh LICENSE README.md README.zh-CN.md RELEASE.md \
    xray/*.go tools/build-xray.sh tools/xray-licenses.py qformifi/xray.gz qformifi/LICENSE.Xray qformifi/LICENSES.xray.gz \
    docs/hotspots.md docs/hotspots.zh-CN.md docs/access.md docs/access.zh-CN.md tools/hotspot-check.sh tools/build-probe6.sh tools/probe6.c \
    qformifi/LICENSE.musl qformifi/probe6.gz qformifi/LICENSE.domain-list-community qformifi/LICENSE.shadowsocks-rust \
    qformifi/README.txt qformifi/direct.txt qformifi/proxy.txt qformifi/qformifi \
    qformifi/web.sh qformifi/web-api.sh qformifi/insights.sh qformifi/nodes.sh qformifi/snapshot.sh qformifi/gfw.sh qformifi/mifiweb.gz qformifi/LICENSE.mbedtls \
    qformifi/device.sh qformifi/panel.sh qformifi/settings.conf qformifi/sslocal.gz
    gzip -9cn build/QforMiFi.tar >"$out/$name.tar.gz"
}
pack QforMiFi
pack QforMiFi-ss --exclude=qformifi/xray.gz --exclude=qformifi/LICENSE.Xray --exclude=qformifi/LICENSES.xray.gz
pack QforMiFi-xray --exclude=qformifi/sslocal.gz --exclude=qformifi/LICENSE.shadowsocks-rust
rm build/QforMiFi.tar
cp install.sh "$out/"
cd "$out"
sha256sum QforMiFi.tar.gz QforMiFi-ss.tar.gz QforMiFi-xray.tar.gz install.sh >SHA256SUMS
sha256sum -c SHA256SUMS
tar -tzf QforMiFi.tar.gz
