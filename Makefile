include $(TOPDIR)/rules.mk

LUCI_NAME:=luci-app-openconnect-totp
LUCI_TITLE:=Manual OpenConnect TOTP login
LUCI_DEPENDS:=+luci-base +luci-proto-openconnect +openconnect +rpcd +jsonfilter +coreutils-timeout
LUCI_URL:=https://github.com/TitaniumHocker/luci-app-openconnect-totp

PKG_VERSION:=1.2.1
PKG_RELEASE:=1
PKG_PO_VERSION:=$(PKG_VERSION)-r$(PKG_RELEASE)
PKG_LICENSE:=MIT

include $(TOPDIR)/feeds/luci/luci.mk

# call BuildPackage - OpenWrt buildroot signature
