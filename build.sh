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
CONFIG_PACKAGE_modemdata=y
CONFIG_PACKAGE_luci-app-modemdata=y
CONFIG_PACKAGE_luci-app-sms-tool-js=y
CONFIG_PACKAGE_htop=y
CONFIG_PACKAGE_luci-app-filemanager=y
CONFIG_PACKAGE_luci-app-commands=y
CFG
cp .config ../wanted.config
make defconfig
missing=$(grep '=y$' ../wanted.config | grep -vxFf .config || true)
[ -z "$missing" ] || { echo "defconfig bỏ mất:"; echo "$missing"; exit 1; }
[ "${1:-}" = prepare ] && exit 0
make download -j8
make -j"$(nproc)" || make -j1 V=s
