# OpenConnect TOTP for LuCI

Start a OpenConnect VPN from **Network → OpenConnect TOTP** and enter a one-time code from your authenticator. The app works with existing OpenWrt network interfaces, including multiple VPN profiles. The main package uses English. Russian is available as a separate LuCI language package.

## Install on OpenWrt 25.12

Run this as root on the router. It requires curl, APK, and access to GitHub and the package feeds for your OpenWrt release.

```sh
curl -fsSL https://github.com/TitaniumHocker/luci-app-openconnect-totp/releases/latest/download/install.sh | sh
```

The installer fetches the latest stable release manifest, downloads the selected APKs from that specific tag, checks their SHA-256 digests, and installs them together. Local release APKs use `--allow-untrusted`. The checksums come from the same GitHub release. Run the command again to upgrade.

If LuCI is set to Russian, the installer includes `luci-i18n-openconnect-totp-ru`. In automatic language mode it checks whether Russian is registered in LuCI or the Russian base package is installed. A shell installer cannot see the browser's preferred language. An existing app translation is upgraded along with the app. The installer preserves your language setting.

For manual installation, copy the APKs you want from the same release into an empty directory on the router. Run `apk update` and `apk add --allow-untrusted ./*.apk` there. You can also add the matching Russian APK later. Reload the LuCI page after installation. If OpenConnect itself was just installed, restart the network service or reboot at a convenient time so netifd loads the protocol. This briefly interrupts connectivity.

## Connect

1. Open **Network → Interfaces**. Use an existing working OpenConnect profile, or create one with the server, username and primary password. Leave the second password empty. For on-demand use, turn off startup at boot. Set the firewall zone and routes according to your network and apply the changes.
2. Open **Network → OpenConnect TOTP** and click **Connect**. The app sets the profile's token handler if needed, replacing any previous handler. When the code dialog opens, enter the current 6–8 digits. The router waits up to two minutes. If you close the dialog, click **Enter code** to reopen it while the request is valid.
3. **Connected** means netifd reports the interface is up. Use **Disconnect** to end the session. If the gateway rejects the code, check `logread -e openconnect` and start a fresh attempt.

Each click on **Connect** in **OpenConnect TOTP** permits one code request for that profile. After a dropped session or a code timeout, click **Connect** again. Starting the interface at boot or via plain `ifup` does not open a code request.

Use HTTPS for LuCI. The app passes the code over RPC and a private FIFO without writing it to UCI or logging it. The stock OpenConnect handler passes the password stream to its client through a temporary file in RAM. Before uninstalling, restore your previous token handler for each managed interface, or remove its `token_mode` and `token_script` options. Users migrating back to the original script can run its `install <iface>` command.

## Development

### Build and test

On Linux x86-64, unpack the OpenWrt SDK for the release you want to target. Install the SDK's host prerequisites, Git, Node.js and Python 3. From this checkout run:

```sh
./tests/check.sh
./scripts/build.sh /path/to/unpacked-openwrt-sdk
(cd dist && sha256sum -c SHA256SUMS)
```

The script links this checkout into the SDK, updates the base, packages and LuCI feeds, prepares the host translation compiler, and writes two architecture-independent APKs and their checksum manifest to `dist/`. APK resolves the router-specific OpenConnect dependencies at install time.

The LuCI view lives in `htdocs/luci-static/resources/view/`. The RPC handler and the token listener live under `root/usr/libexec/`. Keep English source strings inside LuCI's `_()` calls. Edit `po/ru/openconnect-totp.po` for Russian. To refresh the catalog after adding strings, run the following from the repository root with GNU gettext installed:

```sh
/path/to/sdk/feeds/luci/build/i18n-scan.pl htdocs root > /tmp/openconnect-totp.pot
msgmerge --update --backup=none po/ru/openconnect-totp.po /tmp/openconnect-totp.pot
```

Review fuzzy or untranslated entries before rebuilding. The SDK's `luci.mk` compiles the PO catalog to LMO and packages it separately.

### Try it in QEMU

These steps use the official OpenWrt 25.12.4 x86/64 **generic ext4 combined** image and `qemu-system-x86_64`. Download the image from the OpenWrt release directory, verify its SHA-256 against the release checksums, and decompress it. From the repository root, create a second disk carrying exactly the two APKs listed in the manifest:

```sh
(cd dist && awk '{ print $2 }' SHA256SUMS | tar -cf /tmp/openconnect-packages.tar -T -)
qemu-system-x86_64 -m 256 -display none -monitor none -serial stdio -snapshot \
  -drive file=/path/to/openwrt-25.12.4-x86-64-generic-ext4-combined.img,format=raw \
  -drive file=/tmp/openconnect-packages.tar,format=raw \
  -nic user,model=e1000,net=192.168.1.0/24,host=192.168.1.2,restrict=on,hostfwd=tcp:127.0.0.1:19836-192.168.1.1:80 \
  -nic user,model=e1000
```

The first adapter exposes the guest's LAN web interface on localhost. The second gives its WAN access to the package feeds. At the serial console, press Enter, set a disposable root password with `passwd`, and run:

```sh
cd /tmp
tar xf /dev/sdb
apk update
apk add --allow-untrusted ./luci-app-openconnect-totp-*.apk
/etc/init.d/network restart
uci set network.demo=interface
uci set network.demo.proto=openconnect
uci set network.demo.server=127.0.0.1
uci set network.demo.password=test
uci set network.demo.auto=0
uci commit network
ubus call network reload
```

Open [the local LuCI page](http://127.0.0.1:19836/cgi-bin/luci/admin/network/openconnect-totp), sign in, connect `demo`, and send a dummy code such as `001234`. This exercises the dialog, RPC and token handoff. A completed tunnel requires a real gateway. To test Russian, install the second APK, set LuCI's language and reload the page:

```sh
apk add --allow-untrusted /tmp/luci-i18n-openconnect-totp-ru-*.apk
uci set luci.main.lang=ru
uci commit luci
```

For another iteration, power off the guest, rebuild the packages, recreate the transfer disk and relaunch QEMU. Snapshot mode discards guest changes on exit.

## CI and releases

Pushes and pull requests run checks and an SDK build. **Actions → Build OpenWrt APK → Run workflow** also accepts an OpenWrt release number. For a public release, set `PKG_VERSION` in the Makefile and push a matching tag such as `v1.2.0`. The workflow publishes both APKs, `SHA256SUMS`, and `install.sh`. The one-line installer URL becomes available once a stable release containing those assets has been published.

[OpenWrt SDK guide](https://openwrt.org/docs/guide-developer/toolchain/using_the_sdk) · [Test image downloads](https://downloads.openwrt.org/releases/25.12.4/targets/x86/64/) · [OpenConnect protocol handler](https://github.com/openwrt/packages/blob/openwrt-25.12/net/openconnect/files/openconnect.sh) · [Original shell script](https://gist.github.com/TitaniumHocker/0f1709835dbd82feef5a76262232d79a)
