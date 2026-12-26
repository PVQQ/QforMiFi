#!/bin/sh
# Build inside the pinned, unmodified upstream module. Its go.mod and go.sum
# supply the exact dependency versions. No git metadata enters the binaries.
set -eu
cd "$(dirname "$0")/.."
root=$PWD
commit=cb0b20ee851d7fd68a903756b0c6ae3cd6486349
mkdir -p build
src=$(mktemp -d "$root/build/xray-src.XXXXXX")
trap 'rm -rf "${src:?}"' EXIT
git -C "$src" init -q
git -C "$src" fetch -q --depth=1 https://github.com/XTLS/Xray-core.git "$commit"
git -C "$src" checkout -q --detach FETCH_HEAD
test "$(git -C "$src" rev-parse HEAD)" = "$commit"
mkdir "$src/qformifi"
cp xray/*.go "$src/qformifi/"
cd "$src"
export CGO_ENABLED=0 GOOS=linux GOTOOLCHAIN=local
go version
go test -mod=readonly -count=1 ./qformifi
for arch in arm amd64; do
    GOARCH=$arch GOARM=7 go build -mod=readonly -buildvcs=false -trimpath -ldflags='-s -w -buildid=' \
        -o "$root/build/xray-$arch" ./qformifi
done
gzip -9cn "$root/build/xray-arm" >"$root/qformifi/xray.gz"
wc -c "$root/build/xray-arm" "$root/qformifi/xray.gz"
sha256sum "$root/qformifi/xray.gz"
cp LICENSE "$root/qformifi/LICENSE.Xray"
GOARCH=arm GOARM=7 python3 "$root/tools/xray-licenses.py" "$root/qformifi/LICENSES.xray.gz"
