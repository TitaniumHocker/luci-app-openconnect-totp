#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
rpc=root/usr/libexec/rpcd/openconnect-totp
listener=root/usr/libexec/openconnect-totp/listen
for script in "$rpc" "$listener" scripts/build.sh install.sh tests/install.sh; do sh -n "$script"; done
node --check htdocs/luci-static/resources/view/openconnect-totp.js
"$rpc" list | python3 -c '
import glob, json, sys
methods = json.load(sys.stdin)
menu, = glob.glob("root/usr/share/luci/menu.d/*.json")
acl, = glob.glob("root/usr/share/rpcd/acl.d/*.json")
group, = next(iter(json.load(open(menu)).values()))["depends"]["acl"]
rules = json.load(open(acl))[group]
assert set(methods) == {m for access in rules.values() if isinstance(access, dict)
                         for m in access["ubus"]["openconnect-totp"]}
'
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
# Redirect only the runtime directory so this check runs without root.
sed "s|^base=.*|base=$tmp/run|" "$listener" > "$tmp/listen"
# Run the RPC plugin against a configured fixture and the real waiting FIFO.
mkdir "$tmp/bin"
cat > "$tmp/bin/uci" <<'STUB'
#!/bin/sh
if [ "$1" = -t ]; then
	printf '%s\n' "$3 $4" >> "$TEST_TRACE"
	exit 0
fi
case "$2:$3" in
	changes:network) printf '%s' "${TEST_PENDING:-}";;
	get:network.work.proto) echo openconnect;;
	get:network.work.token_mode) echo script;;
	get:network.work.token_script) echo "${TEST_HANDLER:-/usr/libexec/openconnect-totp/listen work}";;
	*) exit 1;;
esac
STUB
cat > "$tmp/bin/jsonfilter" <<'STUB'
#!/usr/bin/env python3
import json, sys
print(json.load(sys.stdin)[sys.argv[2][2:]])
STUB
cat > "$tmp/bin/ubus" <<'STUB'
#!/bin/sh
if [ "$3" = notify_proto ]; then
	case "$4" in
		'{"action":4,"interface":"work"}'|'{"action":4,"interface":"other"}') ;;
		*) exit 1;;
	esac
fi
echo "$2 $3" >> "$TEST_TRACE"
[ "$3" != "${TEST_FAIL:-}" ]
STUB
chmod +x "$tmp/bin/ubus" "$tmp/bin/uci" "$tmp/bin/jsonfilter"
export PATH="$tmp/bin:$PATH"
sed "s|^base=.*|base=$tmp/run|" "$rpc" > "$tmp/rpc"
submit() {
	printf '{"iface":"work","request":"%s","code":"%s"}' "$1" "$2" |
		sh "$tmp/rpc" call submit
}
export TEST_TRACE="$tmp/trace"
connect() {
	printf '{"iface":"work"}' | sh "$tmp/rpc" call connect
}
[ "$(TEST_HANDLER=legacy connect)" = '{"ok":true}' ]
cat > "$tmp/expected" <<'TRACE'
set network.work.token_mode=script
set network.work.token_script=/usr/libexec/openconnect-totp/listen work
commit network
network reload
network.interface.work up
TRACE
diff "$tmp/expected" "$TEST_TRACE"
: > "$TEST_TRACE"
[ "$(TEST_FAIL=reload connect)" = '{"error":"reload"}' ]
[ "$(cat "$TEST_TRACE")" = 'network reload' ]
: > "$TEST_TRACE"
[ "$(TEST_PENDING=changes connect)" = '{"error":"pending"}' ]
[ ! -s "$TEST_TRACE" ]
[ "$(connect)" = '{"ok":true}' ]
tail -2 "$tmp/expected" | diff - "$TEST_TRACE"

# One explicit connect permits exactly one listener for this profile.
if timeout 2 sh "$tmp/listen" other; then exit 1; else [ "$?" -eq 1 ]; fi
sh "$tmp/listen" work > "$tmp/result" &
pid=$!
i=0
while ! test -p "$(echo "$tmp"/run/work.*/code)"; do
	i=$((i + 1))
	[ "$i" -lt 50 ] || exit 1
	sleep 0.1
done
set -- "$tmp"/run/work.*/code
request=$(basename "$(dirname "$1")")
[ "$(submit stale 001234)" = '{"error":"expired"}' ]
[ "$(submit "$request" invalid)" = '{"error":"code"}' ]
[ "$(submit "$request" 001234)" = '{"ok":true}' ]
wait "$pid"
[ "$(cat "$tmp/result")" = 001234 ]
[ -z "$(ls -A "$tmp/run")" ]
[ "$(submit "$request" 001234)" = '{"error":"expired"}' ]

if timeout 2 sh "$tmp/listen" work; then exit 1; else [ "$?" -eq 1 ]; fi
[ "$(TEST_FAIL=up connect)" = '{"error":"network"}' ]
[ ! -e "$tmp/run/work.manual" ]
[ "$(connect)" = '{"ok":true}' ]
printf '%s\n' -120 > "$tmp/run/work.manual"
if timeout 2 sh "$tmp/listen" work; then exit 1; else [ "$?" -eq 1 ]; fi
[ ! -e "$tmp/run/work.manual" ]
[ "$(connect)" = '{"ok":true}' ]
[ "$(printf '{"iface":"work"}' | sh "$tmp/rpc" call disconnect)" = '{"ok":true}' ]
[ ! -e "$tmp/run/work.manual" ]
tests/install.sh
