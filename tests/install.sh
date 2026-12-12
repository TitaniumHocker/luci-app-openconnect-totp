#!/bin/sh
# Exercise the installer without root, a router, or network access.
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export FIXTURE="$tmp"
mkdir "$tmp/bin"
main=luci-app-openconnect-totp-1.2.0-r1.apk
ru=luci-i18n-openconnect-totp-ru-1.2.0-r1.apk
printf 'main' > "$tmp/$main"
printf 'ru' > "$tmp/$ru"
(cd "$tmp" && sha256sum "$main" "$ru" > SHA256SUMS)
cat > "$tmp/bin/id" <<'STUB'
#!/bin/sh
echo 0
STUB
cat > "$tmp/bin/curl" <<'STUB'
#!/bin/sh
case "$2" in
	https://github.com/TitaniumHocker/luci-app-openconnect-totp/releases/latest/download/SHA256SUMS|https://github.com/TitaniumHocker/luci-app-openconnect-totp/releases/download/v1.2.0/*.apk)
		cp "$FIXTURE/${2##*/}" "$4";;
	*) exit 1;;
esac
STUB
cat > "$tmp/bin/uci" <<'STUB'
#!/bin/sh
case "$3" in
	luci.main.lang) echo "$LANG_SETTING";;
	luci.languages.ru) test "${REGISTERED:-}" = ru;;
	*) exit 1;;
esac
STUB
cat > "$tmp/bin/apk" <<'STUB'
#!/bin/sh
case "$1" in
	info) test "$3" = "${INSTALLED:-}";;
	update) exit 0;;
	add) echo "$*" > "$FIXTURE/installed";;
	*) exit 1;;
esac
STUB
chmod +x "$tmp"/bin/*
export PATH="$tmp/bin:$PATH"

check() {
	LANG_SETTING="$1" sh ./install.sh >/dev/null
	test "$(cat "$tmp/installed")" = "add --allow-untrusted $2"
}
check en "$main"
check ru-RU "$main $ru"
check auto "$main"
REGISTERED=ru check auto "$main $ru"
INSTALLED=luci-i18n-base-ru check auto "$main $ru"
INSTALLED=luci-i18n-openconnect-totp-ru check en "$main $ru"
rm "$tmp/installed"
printf 'damaged' > "$tmp/$ru"
if LANG_SETTING=ru sh ./install.sh >/dev/null 2>&1; then exit 1; fi
test ! -e "$tmp/installed"
