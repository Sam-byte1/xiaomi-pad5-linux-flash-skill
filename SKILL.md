---
name: xiaomi-pad5-linux-flash
description: 把小米平板5(代号nabu)刷成原生Ubuntu Linux。当用户要给小米平板5(nabu)装Linux、双系统、或遇到"刷机卡在小米logo/HyperRecovery/fastboot刷大文件失败/TWRP sideload失败"这类问题时使用。刷机有风险，执行写分区操作前需向用户说明并确认。本skill基于一次完整实机刷机debug过程整理，包含官方文档没写的已知坑和对应绕过方法。
---

# 小米平板5(nabu) 刷 Ubuntu Linux

> ⚠️ **刷机有风险**：操作不当可能导致设备变砖或数据丢失。
>
> 执行本 skill 时：开始前先向用户说明风险，并确认已备份数据、型号为小米平板 5（`nabu`）；每个会改写分区的步骤（`sgdisk`、`dd`、`fastboot flash`、`twrp install`、修改 vbmeta）执行前再确认一次；遇到文档里没写过的异常先停下，向用户说明情况，不要自行尝试其他写分区操作。

## 适用前提

- 平板 bootloader 已解锁（`fastboot getvar unlocked` 应为 yes，或 Android 里 `ro.boot.flash.locked=0`）
- 一台装了 Android Platform Tools（adb/fastboot）的电脑，macOS/Linux均可
- 确认你能接受**单系统替换安卓**（本流程默认走单系统；如果要双系统/三系统，上游 [TheMojoMan/xiaomi-nabu](https://github.com/TheMojoMan/xiaomi-nabu) README 有单独说明，逻辑类似，分区步骤需调整）
- **会丢失安卓所有数据**，确认不需要保留再继续

## 上游项目

主力用 [TheMojoMan/xiaomi-nabu](https://github.com/TheMojoMan/xiaomi-nabu)（release: `ubuntu-26.04-v1.0.0`）这一个项目的素材即可，它是其他同类项目的原始上游。不要用 Kumar-Jy/xiaomi-nabu-ubuntu 的 nightly.link 安装包链接——那个经常限速到几十KB/s甚至直接404（GitHub Actions artifact通过nightly.link代理访问不稳定），而TheMojoMan仓库的是正经GitHub Release资产，速度快几十倍。

需要的5个文件（都在 release 页面）：
- `V4-MODDED-TWRP-LINUX.img`
- `efi.tar`
- `setup_ubuntu.sh` — **⚠️ 这个脚本有bug，下面会说，不要直接跑**
- `ubuntu-26.04-xiaomi-nabu.img.xz`（解压后约6GB，是精简版非压缩的根文件系统；注意不是最终占满分区大小的image，分区会比它大很多）
- `installer_bootmanager_NOSB.zip`

## 已知坑 1：官方 setup_ubuntu.sh 分区脚本是坏的

下载下来反编译/直接读源码会发现，`partition_menu()` 里创建 `linux` 和 `data` 分区、格式化 `data` 分区这几行命令**字面上被注释掉了**（`#run_cmd sgdisk ...`），只有创建 `esp` 分区那行是活的。照官方交互菜单走到底，会在"安装引导文件"那步直接报错 `ERROR: Partition 'esp' or 'linux' not found!`。

**解决：不要跑这个脚本，直接手动在 TWRP 里执行等价的 sgdisk 命令**（见下方脚本 `scripts/partition.sh`）。

## 已知坑 2：macOS fastboot 刷 >4GiB 文件会炸

```
fastboot flash linux ubuntu-26.04-xiaomi-nabu.img
fastboot: error: Failed reading from linux
```
这个报错字面意思容易让人以为是分区问题，其实是 macOS 版 fastboot 客户端处理 >4GiB 非sparse镜像时的已知bug（100MB能刷，4.3GB刷不了，加 `-S` 参数强制分块也没用）。

**解决：改用 TWRP 里的 `adb shell dd` 直接流式写入分区块设备**，完全绕开 fastboot 协议：
```bash
adb shell "dd of=/dev/block/by-name/linux bs=64k" < ubuntu-26.04-xiaomi-nabu.img
```
⚠️ 这里 `bs` 必须给小值（64k），TWRP 自带的 toybox dd 从**管道**读取时用大block(1M/4M)会报 `dd: stdin: read error: Bad address`，64k没问题，实测约35-40MB/s，6GB镜像约3分钟。

写完务必用 md5 校验一遍（本地和设备各取同样字节数比较），确认传输没有损坏。

## 已知坑 3：ADB sideload 协议在这个 TWRP 上经常失败

```
adb reboot sideload  # 能正常进入sideload模式
adb sideload installer_bootmanager_NOSB.zip
adb: failed to read command: Undefined error: 0   # 数据传输阶段瞬间失败
```
试过换新/旧版本adb客户端结果一样，是这个TWRP build本身sideload服务的问题，不是本地环境问题。

**解决：把zip推到设备本地，用TWRP自带的 `twrp install` 命令行直接安装**，不走sideload协议：
```bash
adb push installer_bootmanager_NOSB.zip /tmp/
adb shell "twrp install /tmp/installer_bootmanager_NOSB.zip"
```
这样能看到完整、可信的安装日志（DBKP给boot分区打补丁、备份原boot镜像等），比sideload可靠得多。

## 已知坑 4：装完卡在小米logo不动——两种可能原因，按顺序排查

### 4a. 先排除 AVB/vbmeta 验证拦截
```bash
# 在TWRP里把vbmeta_a / vbmeta_system_a / vbmeta_vendor 都读出来
# 本地或直接在设备上把每个文件 offset 0x7B 那个字节改成 0x03 (同时置位 HASHTREE_DISABLED + VERIFICATION_DISABLED)
# 然后用 fastboot --disable-verity --disable-verification flash <partition> <file> 刷回去
# 注意: fastboot对"vbmeta"这个具体分区名会自动帮你改flags字段(日志会提示"Rewriting vbmeta struct")
#       但对 vbmeta_system / vbmeta_vendor 这两个名字不会自动改，必须自己手动改字节再刷
```

### 4b. 如果关了vbmeta还是卡在同一个logo：大概率是 DBKP 内核注入方案跟你的 HyperOS/MIUI 固件版本不兼容
`installer_bootmanager_NOSB.zip` 这个方案是往**现有安卓内核里注入shellcode**跳转到UEFI，依赖原内核配合握手，兼容性不是100%保证。如果踩到这个坑，**不要死磕DBKP**，直接换更简单可靠的方案——用 [Kumar-Jy/xiaomi-nabu-ubuntu](https://github.com/Kumar-Jy/xiaomi-nabu-ubuntu) release里的 `alohauefi.img`（一份纯UEFI固件，伪装成标准boot.img格式），**直接整个替换掉boot分区**，不依赖原内核配合：
```bash
fastboot flash boot_a alohauefi.img
fastboot flash boot_b alohauefi.img
fastboot reboot
```
这个方案实测稳定可靠，进去就是 rEFInd 引导菜单（会列出安卓 + ESP分区里能找到的所有内核.efi文件）。

## 进 rEFInd 之后

- 如果你的设备是**三星UFS芯片**（可以在TWRP里 `parted -s /dev/block/sda print` 看 Model 那行确认，比如 `Model: SAMSUNG KLUDG4UHDC-B0E1`），rEFInd菜单里选带 **"UFS-slowdown"** 字样的那个内核，官方README提到三星UFS在某些内核上有黑屏/不稳定问题，这个变种专门做了适配
- 没有UFS-slowdown变种可选就选默认/最新的那个，报错频繁再切另一个

## 装完之后几个容易忽略的点

1. **data分区默认没挂载**：`/etc/fstab` 里 `data` 那行默认是注释掉的，需要手动启用：
   ```bash
   sudo sed -i 's|#PARTLABEL=data /media/data|PARTLABEL=data /media/data|' /etc/fstab
   sudo mkdir -p /media/data && sudo mount -a && sudo chown $USER:$USER /media/data
   ```
2. **硬件视频硬解(Iris)需要开机时加载才生效**：装完`/etc/modprobe.d/qcom-iris.conf`后，系统运行中`modprobe`不会真正初始化硬件（`/dev/video*`不会出现），必须**重启**才能生效。
3. **电源键在"平板"设备上会强制走挂起(suspend)**，GNOME有硬编码逻辑："Tablets always suspend, ignoring all the other action options"，`power-button-action`这个gsetting对平板无效。而**挂起后的唤醒不稳定**（触摸屏驱动能正常resume，但面板背光有时唤不醒），建议装完先把自动息屏关掉避免意外触发：
   ```bash
   gsettings set org.gnome.desktop.session idle-delay 0
   gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-ac-type 'nothing'
   gsettings set org.gnome.settings-daemon.plugins.power sleep-inactive-battery-type 'nothing'
   ```
4. **默认键盘布局可能是德语(QWERTZ)**不是英语，这取决于你用的具体rootfs镜像作者的个人习惯，装完先去 Settings → Keyboard 检查一下。

## 脚本

`scripts/partition.sh`：把坑1的手动分区命令封装成脚本，在TWRP里通过adb shell执行，需要手动确认分区大小参数。
`scripts/flash-rootfs.sh`：封装坑2的dd流式写入+校验。
`scripts/flash-uefi-fallback.sh`：封装坑4b的UEFI替换方案（卡logo时的后备方案）。

这几个脚本不是"全自动一键"——进fastboot/TWRP需要物理按键操作，卡在哪一步需要人工判断读屏幕——但把所有已知会踩的坑都绕开了，照着跑一次大概率不会再死循环卡机。
