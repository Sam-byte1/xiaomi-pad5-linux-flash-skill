#!/usr/bin/env bash
# 在 TWRP (fastboot boot V4-MODDED-TWRP-LINUX.img 之后) 里执行的分区脚本
# 用法: 先 `adb devices` 确认设备处于 recovery 状态，再运行本脚本
# 绕开官方 setup_ubuntu.sh 里被注释掉的 linux/data 分区创建命令(见 SKILL.md 坑1)
#
# 默认把删除userdata后的剩余空间分成: ESP 1GB + linux 40GB + data(剩余全部)
# 根据你的平板存储容量(128G/256G)自行调整 LINUX_SIZE

set -euo pipefail

# ⚠️ 刷机有风险：本脚本会直接改写设备分区，操作失误或环境不符可能导致设备永久变砖、数据全部丢失。
#    作者本人的小米平板5在后续刷机中已经变砖。请先读完 README 顶部的风险说明。
if [ "${CONFIRM_RISK:-}" != "yes" ]; then
  echo "⚠️  刷机有风险：本脚本会直接改写设备分区，可能导致设备永久变砖、数据全部丢失。"
  echo "    仅适用于小米平板5 (nabu)。作者本人的设备在后续刷机中已经变砖。"
  read -r -p "    确认已备份数据、接受变砖风险并继续？请输入 YES：" _ans
  [ "$_ans" = "YES" ] || { echo "已取消。"; exit 1; }
fi

LINUX_SIZE="${1:-40G}"   # 第一个参数可覆盖linux分区大小，默认40G
DISK=/dev/block/sda

echo "==> 扩展分区表容量"
adb shell "sgdisk --resize-table=64 $DISK"

echo "==> 查找并删除 userdata 分区(单系统，彻底替换安卓)"
USERDATA_NUM=$(adb shell "parted -s $DISK print" | grep -i userdata | awk '{print $1}' | tr -d '\r')
if [ -z "$USERDATA_NUM" ]; then
  echo "未找到userdata分区，可能已经处理过，跳过删除"
else
  adb shell "sgdisk --delete=$USERDATA_NUM $DISK"
fi

echo "==> 创建 ESP (1024MB)"
adb shell "sgdisk --new=0:0:+1024M --change-name=0:esp --typecode=0:ef00 $DISK"

echo "==> 创建 LINUX ($LINUX_SIZE)"
adb shell "sgdisk --new=0:0:+${LINUX_SIZE} --change-name=0:linux $DISK"

echo "==> 创建 DATA (剩余全部空间)"
adb shell "sgdisk --new=0:0:0 --change-name=0:data $DISK"

echo "==> 重启TWRP以刷新内核分区表(sgdisk写入后内核缓存是旧的，必须重启一次recovery才会生成新的by-name节点)"
echo "    请手动: adb reboot bootloader && fastboot boot V4-MODDED-TWRP-LINUX.img"
echo "    重启后确认: adb shell 'ls /dev/block/by-name/' 应该能看到 esp / linux / data 三个新节点"
