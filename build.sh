#!/bin/bash
# ImmortalWrt master + NSS (kuncy7) cho Xunison Exigo Hub D50 5G. Chạy: ./build.sh [prepare]
set -euo pipefail
IMM=b84931d5b1951dbbf320bb0f5d0c0e8dfbba4948
NSS=49e4a706509decd617173cc34920e881792ba66e
BASE=7e28f7a2c5530e10c07f03e284bf1a8a9569de14
[ -e src ] && { echo "Xoá thư mục src rồi chạy lại"; exit 1; }
git clone -q --filter=blob:none --no-checkout https://github.com/kuncy7/openwrt-nss-edma.git src
cd src
git remote add imm https://github.com/immortalwrt/immortalwrt.git
git remote add up https://github.com/openwrt/openwrt.git
git fetch -q --filter=blob:none up main
git fetch -q --filter=blob:none imm master
git cat-file -e $NSS 2>/dev/null || git fetch -q origin $NSS

rc=0; git merge-tree --write-tree --name-only --no-messages --merge-base=$BASE $IMM $NSS > ../merge.txt || rc=$?
[ $rc -le 1 ] || exit $rc
# chỉ chấp nhận xung đột ở file phụ
bad=$(tail -n +2 ../merge.txt | grep -vE '^(\.github/|README\.md$|toolchain/gcc/Config\.version$)' || true)
[ -z "$bad" ] || { echo "Xung đột cần sửa tay:"; echo "$bad"; exit 1; }
git checkout -q --detach $IMM
git read-tree --reset -u "$(head -1 ../merge.txt)"
git checkout -q $IMM -- README.md toolchain/gcc/Config.version
rm -rf .github
rm package/kernel/mac80211/patches/ath11k/984-ath11k-workaround-for-memory-leak.patch

sed -i "s|;ipq50xx-rebase$|^d52b55b982b8e1b61e7764aeb77faaf594ae4857|" feeds.conf.default
git clone --depth 1 https://github.com/LS3434/Quectel-mhi-NSS-drivers-for-6.18-kernel.git package/quectel
echo "src-git ddimension https://github.com/ddimension/openwrt-repo.git" >> feeds.conf.default
git clone --depth 1 https://github.com/obsy/modemdata.git package/modemdata
git clone --depth 1 https://github.com/4IceG/luci-app-modemdata.git package/luci-modemdata
git clone --depth 1 https://github.com/4IceG/luci-app-sms-tool-js.git package/smsjs
# Đèn 4G/5G: lấy script của 4IceG, đổi sang cổng AT PCIe
git clone -q --depth 1 https://github.com/4IceG/luci-app-exigo-hub-d50-5g-nss.git ../exigo
X=../exigo/luci-app-exigo-hub-d50-5g-nss/root
mkdir -p files/etc/init.d files/etc/uci-defaults files/usr/share/xunison
cp $X/etc/init.d/modem_led files/etc/init.d/
cp $X/usr/share/xunison/led_4G5G.sh files/usr/share/xunison/
sed -i 's|^DEVICE=.*|DEVICE="/dev/mhi_DUN"|' files/usr/share/xunison/led_4G5G.sh
cat > files/etc/uci-defaults/99-d50-led <<'LED'
uci -q get system.led_internet >/dev/null && uci set system.led_internet.dev='rmnet_mhi0.1' && uci commit system
/etc/init.d/modem_led enable
exit 0
LED
chmod +x files/etc/init.d/modem_led files/usr/share/xunison/led_4G5G.sh
./scripts/feeds update -a
./scripts/feeds install -a
git show $NSS:.github/ci/ipq50xx/common.config | grep -vE 'MULTI_PROFILE|PER_DEVICE_ROOTFS|BUILD_(USER|DOMAIN)' > .config
cat >> .config <<'CFG'
CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_xunison_exigo-hub-d50-5g=y
CONFIG_NSS_MEM_PROFILE_MEDIUM=y
CONFIG_NSS_FIRMWARE_VERSION_12_5=y
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_luci-app-nss=y
CONFIG_PACKAGE_kmod-pcie_mhi_nss=y
CONFIG_PACKAGE_kmod-rmnet-nss=y
CONFIG_PACKAGE_wwand=y
CONFIG_PACKAGE_luci-app-wwand=y
CONFIG_PACKAGE_wwand-qmi=y
CONFIG_PACKAGE_wwand-datapath-rmnet_nss_mhi=y
CONFIG_PACKAGE_luci-proto-wwand=y
CONFIG_PACKAGE_sms-tool=y
CONFIG_PACKAGE_kmod-usb-serial-option=y
CONFIG_PACKAGE_kmod-mhi-net=y
# CONFIG_PACKAGE_kmod-mhi-pci-generic is not set
# CONFIG_PACKAGE_kmod-mhi-wwan-ctrl is not set
# CONFIG_PACKAGE_kmod-mhi-wwan-mbim is not set
CONFIG_PACKAGE_modemdata=y
CONFIG_PACKAGE_luci-app-modemdata=y
CONFIG_PACKAGE_luci-app-sms-tool-js=y
CONFIG_PACKAGE_htop=y
CONFIG_PACKAGE_luci-app-filemanager=y
CONFIG_PACKAGE_luci-app-commands=y
CONFIG_PACKAGE_adguardhome=y
CONFIG_PACKAGE_luci-app-adguardhome=y
CONFIG_PACKAGE_zerotier=y
CONFIG_PACKAGE_luci-app-zerotier=y
CONFIG_PACKAGE_luci-app-ttyd=y
CONFIG_PACKAGE_nlbwmon=y
CONFIG_PACKAGE_luci-app-nlbwmon=y
CFG
cp .config ../wanted.config
make defconfig
missing=$(grep '=y$' ../wanted.config | grep -vxFf .config || true)
[ -z "$missing" ] || { echo "defconfig bỏ mất:"; echo "$missing"; exit 1; }
[ "${1:-}" = prepare ] && exit 0
make download -j8
make -j"$(nproc)" || make -j1 V=s
