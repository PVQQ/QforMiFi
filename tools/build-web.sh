#!/bin/sh
# Small static ARMv7 HTTPS manager. Build the native test executable from the same sources.
set -eu
cd "$(dirname "$0")/.."
work=$PWD/build/web-${1:-arm}
mkdir -p "$work"
tgz=mbedtls-3.6.8.tar.bz2
sum=bc54b818e87f49c0b3281dd85d24adaede0e63b4e822e3fbd49c005a38b9595b
src=$work/mbedtls-3.6.8
if [ "${1:-arm}" = native ]; then
    cc=gcc ar=ar flags='' out=build/mifiweb
else
    [ -x build/probe-build/out/bin/musl-gcc ] || sh tools/build-probe6.sh
    export REALGCC=arm-linux-gnueabihf-gcc
    cc=$PWD/build/probe-build/out/bin/musl-gcc ar=arm-linux-gnueabihf-ar
    flags='-static -s -mthumb' out=build/mifiweb-arm
fi
if [ ! -e "build/$tgz" ]; then
    curl --retry 3 -fsSL "https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.8/$tgz" -o "build/$tgz"
fi
echo "$sum  build/$tgz" | sha256sum -c -
if [ ! -d "$src" ]; then tar -xjf "build/$tgz" -C "$work"; fi
cmp "$src/LICENSE" qformifi/LICENSE.mbedtls
if ! cmp -s device/config.h "$src/include/mbedtls/mbedtls_config.h"; then
    cp device/config.h "$src/include/mbedtls/mbedtls_config.h"
    make -s -C "$src/library" clean
fi
opt="-Os -ffunction-sections -fdata-sections -fno-ident $flags"
make -s -j2 -C "$src/library" CC="$cc" AR="$ar" CFLAGS="$opt" libmbedtls.a libmbedx509.a libmbedcrypto.a >"$work/compile.log"
python3 - "$work/assets.h" <<'PY'
import base64
import hashlib
import sys
from pathlib import Path

# One response even on firmware that drops parallel browser connections.
web = Path('web')
def read(name):
    return (web / name).read_text(encoding='utf-8')

def digest(source):
    value = hashlib.sha256(source.encode()).digest()
    return "'sha256-" + base64.b64encode(value).decode() + "'"

html = read('index.html').replace('<html lang=', '<html data-hotspot lang=')
css, adapter, app = map(read, ('style.css', 'device.js', 'app.js'))
assert '</style' not in css.lower() and '</script' not in (adapter + app).lower()
html = html.replace('<link rel="stylesheet" href="/style.css">', '<style>' + css + '</style>')
for name in ('device.js', 'app.js'):
    html = html.replace('<script defer src="/' + name + '"></script>', '')
html = html.replace('</body>', '<script>' + adapter + '</script><script>' + app + '</script></body>')
assert html.count('<script>') == 2 and html.count('<style>') == 1 and 'data-hotspot' in html
data = html.encode()
with open(sys.argv[1], 'w') as out:
    out.write('#define SCRIPT_HASHES "' + digest(adapter) + ' ' + digest(app) + '"\n')
    out.write('#define STYLE_HASH "' + digest(css) + '"\n')
    out.write('static const unsigned char index_html[] = {\n')
    for i in range(0,len(data),32):
        out.write(','.join(map(str,data[i:i+32]))+',\n')
    out.write('};\n')
PY
# shellcheck disable=SC2086
"$cc" $opt -std=gnu11 -Wall -Wextra -Werror -I"$src/include" -I"$work" device/*.c \
    -Wl,--gc-sections,--build-id=none -L"$src/library" -lmbedtls -lmbedx509 -lmbedcrypto -o "$out"
wc -c "$out"
if [ "${1:-arm}" = arm ]; then
    gzip -9cn "$out" >qformifi/mifiweb.gz
    wc -c qformifi/mifiweb.gz
fi
