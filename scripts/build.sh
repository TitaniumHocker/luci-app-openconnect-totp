#!/bin/sh
set -eu
repo=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "${1:?Pass the unpacked OpenWrt SDK directory}"
name=luci-app-openconnect-totp
test -x ./scripts/feeds
if [ ! -e "package/$name" ]; then
	ln -s "$repo" "package/$name"
fi
[ "$(readlink -f "package/$name")" = "$repo" ] || {
	echo "The SDK already contains another package/$name" >&2
	exit 1
}
./scripts/feeds update base packages luci
./scripts/feeds install luci-proto-openconnect openconnect rpcd jsonfilter coreutils-timeout
make defconfig
# Build the native catalog compiler; target dependencies come from the router feeds.
make package/feeds/luci/luci-base/host/compile NO_DEPS=1
make "package/$name/clean" NO_DEPS=1
make "package/$name/compile" NO_DEPS=1 CONFIG_LUCI_CSSTIDY= CONFIG_PACKAGE_luci-i18n-openconnect-totp-ru=m V=s
mkdir -p "$repo/dist"
version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/Makefile")
release=$(sed -n 's/^PKG_RELEASE:=//p' "$repo/Makefile")
main="$name-$version-r$release.apk"
ru="luci-i18n-openconnect-totp-ru-$version-r$release.apk"
cp bin/packages/*/base/"$main" bin/packages/*/base/"$ru" "$repo/dist/"
cd "$repo/dist"
sha256sum "$main" "$ru" > SHA256SUMS
