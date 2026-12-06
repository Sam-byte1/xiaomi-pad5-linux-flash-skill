# 小米平板5(nabu) 刷 Ubuntu Linux —— 踩坑实录 + Claude Code Skill

> [!CAUTION]
> ## ⚠️ 刷机有风险，可能让设备永久变砖
>
> **作者本人的这台小米平板 5，在后续继续刷机的过程中已经刷成了砖。** 这篇分享记录的是一次成功的经过，不代表照着做就一定安全。
>
> 动手之前请先确认：
>
> - **你能接受这台平板彻底报废。** 刷坏后不一定能自己救回来。部分情况要进 EDL 深度刷机模式，而小米机型进 EDL 通常需要官方授权账号，只能送售后，可能要花钱，也可能修不好。
> - **平板里的所有数据都会被清空。** 先把要留的东西备份到别的设备上。
> - **解锁 Bootloader、刷第三方系统可能影响保修。**
> - **你看得懂每一条命令在做什么**，特别是 `sgdisk` 分区、`dd` 写块设备、`fastboot flash` 这几类会直接改写分区的操作。看不懂就不要执行，一条命令写错分区就可能直接变砖。
> - **型号必须完全一致**：只适用于小米平板 5（代号 `nabu`），不适用于平板 5 Pro 等其他型号。
>
> 本仓库按"现状"提供，不保证适用于你的设备、固件版本或操作环境。**因参考本仓库造成的任何设备损坏或数据丢失，需要由你自己承担。** 拿不准就别刷。

给小米平板5 / Xiaomi Pad 5（代号 `nabu`，骁龙860/SM8150）刷原生 Ubuntu Linux 的完整经验整理，来自一次真实的实机刷机过程（含中途各种卡死、排错、绕路）。

跟其他教程不一样的地方：这篇**不只是复述官方文档**，而是专门记录了官方文档没写、照着走会直接卡死的几个坑，以及对应的绕过方法：

1. 官方 `setup_ubuntu.sh` 分区脚本里创建 `linux`/`data` 分区的命令实际上被注释掉了（死代码），照官方流程走到底会报错
2. macOS 版 `fastboot` 刷 >4GiB 镜像有已知 bug（`Failed reading from X`），得改用 TWRP 内 `dd` 流式写入
3. ADB sideload 协议在这个 TWRP build 上经常莫名其妙失败，得改用 `twrp install` 本地安装
4. 装完卡在小米 logo 不动，排查思路：先排除 vbmeta 验证拦截，再排除 DBKP 内核注入方案跟固件版本不兼容（这种情况直接换纯 UEFI 固件替换方案更可靠）

## 这是什么

- `SKILL.md`：给 [Claude Code](https://claude.com/claude-code) 用的 skill 定义，装到 `~/.claude/skills/` 下之后，跟 Claude Code 说"帮我把这台小米平板5刷成Linux"就会自动按这套经过验证的流程走，遇到文档里提到的坑会直接用对应解法，不会被卡住
- `scripts/`：三个独立的 shell 脚本，把关键步骤封装好，不用 Claude Code 也能照着人工执行
- 本 README：面向人类阅读的版本，DeepSeek/ChatGPT 等其他 AI 工具也可以直接读这个仓库获取同样的经验

## 快速开始

详细步骤看 [`SKILL.md`](./SKILL.md)。大致流程：

```
下载5个文件(TWRP/efi.tar/rootfs镜像/bootloader patch zip)
  → fastboot boot 进 TWRP
  → scripts/partition.sh 手动分区(跳过有bug的官方脚本)
  → scripts/flash-rootfs.sh 写入根文件系统(跳过fastboot大文件bug)
  → adb push + twrp install 装 bootloader patch(跳过sideload协议bug)
  → 卡logo了就先查vbmeta，还不行就 scripts/flash-uefi-fallback.sh 换方案
  → 进 rEFInd，选对应内核
```

## 适用设备

- 小米平板5 (Xiaomi Pad 5, 国行/海外版 WiFi型号，代号 `nabu`，骁龙860)
- 不适用于小米平板5 Pro（不同代号/芯片）

## 致谢

本仓库的刷机素材/上游项目来自：
- [TheMojoMan/xiaomi-nabu](https://github.com/TheMojoMan/xiaomi-nabu) — 主力rootfs/安装素材
- [Kumar-Jy/xiaomi-nabu-ubuntu](https://github.com/Kumar-Jy/xiaomi-nabu-ubuntu) — UEFI后备方案素材(alohauefi.img)
- 以及两个项目credits里提到的所有上游内核/工具作者

本仓库只是整理踩坑经验和自动化脚本，不包含任何系统镜像本身，所有实际刷机文件请从上述上游项目下载。

## License

MIT
