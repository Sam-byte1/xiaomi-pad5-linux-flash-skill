#!/usr/bin/env bash
# 后备方案: 如果 DBKP 内核注入方案(installer_bootmanager_NOSB.zip)装完卡在小米logo不动，
# 且已经确认不是 vbmeta 验证拦截问题，换成更可靠的"纯UEFI固件整个替换boot分区"方案。
#
# 用的是 Kumar-Jy/xiaomi-nabu-ubuntu 项目release里的 alohauefi.img，
# 这个文件伪装成标准 Android boot.img 格式，但内容是UEFI固件，
# 不依赖原内核配合注入握手，兼容性比DBKP方案更好。
#
# 下载: https://github.com/Kumar-Jy/xiaomi-nabu-ubuntu/releases/download/ubuntu-nabu/alohauefi.img
#
# 用法: 设备处于 fastboot 模式下运行
#   ./flash-uefi-fallback.sh /path/to/alohauefi.img

set -euo pipefail

# ⚠️ 刷机有风险：本脚本会直接改写设备分区，操作失误或环境不符可能导致设备永久变砖、数据全部丢失。
#    作者本人的小米平板5在后续刷机中已经变砖。请先读完 README 顶部的风险说明。
if [ "${CONFIRM_RISK:-}" != "yes" ]; then
  echo "⚠️  刷机有风险：本脚本会直接改写设备分区，可能导致设备永久变砖、数据全部丢失。"
  echo "    仅适用于小米平板5 (nabu)。作者本人的设备在后续刷机中已经变砖。"
  read -r -p "    确认已备份数据、接受变砖风险并继续？请输入 YES：" _ans
  [ "$_ans" = "YES" ] || { echo "已取消。"; exit 1; }
fi

UEFI_IMG="${1:?用法: $0 /path/to/alohauefi.img}"

if [ ! -f "$UEFI_IMG" ]; then
  echo "文件不存在: $UEFI_IMG"
  exit 1
fi

echo "==> 确认设备处于fastboot模式"
fastboot devices

echo "==> 刷入 boot_a"
fastboot flash boot_a "$UEFI_IMG"

echo "==> 刷入 boot_b (两个槽位都刷，避免slot不一致导致又回到老路径)"
fastboot flash boot_b "$UEFI_IMG"

echo "==> 重启"
fastboot reboot

echo "完成。正常情况下会进入 rEFInd 引导菜单(列出Android + ESP分区里找到的内核.efi文件)。"
echo "如果设备是三星UFS芯片(TWRP里 parted print 的Model行能看到SAMSUNG字样)，"
echo "优先选rEFInd菜单里带 UFS-slowdown 字样的内核条目。"
