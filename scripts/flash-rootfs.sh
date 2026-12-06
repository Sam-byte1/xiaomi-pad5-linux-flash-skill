#!/usr/bin/env bash
# 把解压后的 ubuntu-26.04-xiaomi-nabu.img 写入 linux 分区
# 绕开 macOS fastboot 刷 >4GiB 文件的 bug(见 SKILL.md 坑2)，改用 TWRP 内 adb shell dd 流式写入
#
# 用法: ./flash-rootfs.sh /path/to/ubuntu-26.04-xiaomi-nabu.img
# 前提: 设备已经在 TWRP 里，且已跑过 partition.sh 并重启过一次刷新了分区表

set -euo pipefail

# ⚠️ 刷机有风险：本脚本会改写设备分区，操作不当可能导致设备变砖或数据丢失。
if [ "${CONFIRM_RISK:-}" != "yes" ]; then
  echo "⚠️  刷机有风险：本脚本会改写设备分区，操作不当可能导致设备变砖或数据丢失。"
  read -r -p "    已备份数据并确认继续？请输入 YES：" _ans
  [ "$_ans" = "YES" ] || { echo "已取消。"; exit 1; }
fi

IMG="${1:?用法: $0 /path/to/ubuntu-26.04-xiaomi-nabu.img}"

if [ ! -f "$IMG" ]; then
  echo "文件不存在: $IMG"
  exit 1
fi

echo "==> 确认 linux 分区节点存在"
adb shell "ls -la /dev/block/by-name/linux" || {
  echo "找不到 /dev/block/by-name/linux，请先跑 partition.sh 并重启一次 TWRP"
  exit 1
}

echo "==> 本地计算 md5(用于稍后校验)"
if command -v md5 >/dev/null 2>&1; then
  LOCAL_MD5=$(md5 -q "$IMG")
else
  LOCAL_MD5=$(md5sum "$IMG" | awk '{print $1}')
fi
echo "本地 md5: $LOCAL_MD5"

LOCAL_SIZE=$(wc -c < "$IMG" | tr -d ' ')
BLOCK_COUNT=$((LOCAL_SIZE / 65536))

echo "==> 流式写入 linux 分区(bs=64k，这个block size是经过验证能用的，别改大，toybox dd从管道读大block会报 Bad address)"
adb shell "dd of=/dev/block/by-name/linux bs=64k" < "$IMG"

echo "==> 校验写入结果(读取相同字节数算md5比对)"
REMOTE_MD5=$(adb shell "dd if=/dev/block/by-name/linux bs=64k count=$BLOCK_COUNT 2>/dev/null | md5sum" | awk '{print $1}')
echo "设备 md5: $REMOTE_MD5"

if [ "$LOCAL_MD5" = "$REMOTE_MD5" ]; then
  echo "✅ 校验通过，写入完整无误"
else
  echo "❌ md5不一致！写入可能损坏，建议重新刷一遍，不要继续往下走"
  exit 1
fi
