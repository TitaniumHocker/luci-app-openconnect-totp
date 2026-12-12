#!/bin/sh
set -eu

install_release() {
	releases=https://github.com/TitaniumHocker/luci-app-openconnect-totp/releases
	main=luci-app-openconnect-totp
	ru=luci-i18n-openconnect-totp-ru
	[ "$(id -u)" = 0 ] || { echo 'Run this installer as root.' >&2; return 1; }
	for tool in apk curl uci sha256sum; do
		command -v "$tool" >/dev/null || { echo "Missing required command: $tool" >&2; return 1; }
	done

	umask 077
	tmp=$(mktemp -d)
	trap 'rm -rf "$tmp"' EXIT
	trap 'exit 1' HUP INT TERM
	cd "$tmp"
	curl -fsSL "$releases/latest/download/SHA256SUMS" -o SHA256SUMS
	# Accept exactly one main APK and only a numeric release filename.
	filename=$(awk -v prefix="$main" '$2 ~ ("^" prefix "-[0-9]+\\.[0-9]+\\.[0-9]+-r[0-9]+\\.apk$") { print $2 }' SHA256SUMS)
	[ "$(printf '%s\n' "$filename" | wc -l)" -eq 1 ] && [ -n "$filename" ] || {
		echo 'Expected one application APK in the release manifest.' >&2; return 1
	}
	version=${filename#"$main"-}
	tag=v${version%-r*}
	set -- "$filename"

	lang=$(uci -q get luci.main.lang || true)
	case "$lang" in
		ru|ru-*|ru_*) set -- "$@" "$ru-$version";;
		auto|'')
			if uci -q get luci.languages.ru >/dev/null || apk info -e luci-i18n-base-ru >/dev/null; then
				set -- "$@" "$ru-$version"
			fi;;
	esac
	# Keep an already installed catalog in step with the application on upgrades.
	if [ "$#" = 1 ] && apk info -e "$ru" >/dev/null; then set -- "$@" "$ru-$version"; fi

	for asset do
		digest=$(awk -v name="$asset" '$2 == name {print $1}' SHA256SUMS)
		[ "${#digest}" = 64 ] || { echo "Invalid checksum for $asset" >&2; return 1; }
		case "$digest" in *[!0-9a-f]*) echo "Invalid checksum for $asset" >&2; return 1;; esac
		curl -fsSL "$releases/download/$tag/$asset" -o "$asset"
		printf '%s  %s\n' "$digest" "$asset" | sha256sum -c -
	done

	apk update
	apk add --allow-untrusted "$@"
}

# Execute only once the entire script has arrived when piped into sh.
install_release "$@"
