# QforMiFi v1.2.0

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.md) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.zh-CN.md)

**Shadowsocks and lightweight Xray** are available for all six hotspot profiles. Paste an `ss://` link for Shadowsocks or a `vless://` link for VLESS + REALITY + Vision over raw TCP. Only the chosen client is installed in `/data`. Both use the same lists and automatic IPv6 checks. [Supported links and switching](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.md#server-links)

**六款机型均可选择 Shadowsocks 或精简 Xray。** 粘贴 `ss://` 链接安装 Shadowsocks，粘贴 `vless://` 链接安装基于原生 TCP 的 VLESS + REALITY + Vision。`/data` 只保留选中的客户端。两者共用分流名单和 IPv6 自动检测。[链接要求与切换步骤](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.zh-CN.md#节点链接)

Allow 5 MiB free on `/data` for Shadowsocks or 7 MiB for Xray. The ARMv7 Xray client is about 6.34 MiB compressed and 16.75 MiB unpacked. Leave additional RAM for operation and upgrades.

在 `/data` 上，Shadowsocks 建议预留 5 MiB，Xray 建议预留 7 MiB。ARMv7 版 Xray 压缩后约 6.34 MiB，解压后约 16.75 MiB。请另外为运行和升级留出足够内存。

On a computer connected to the hotspot, use an empty directory and replace `t10` with your model. Use `ss` instead of `xray` to check Shadowsocks. The link you paste at installation selects the engine.

在连上热点的电脑上进入空目录，将 `t10` 换成自己的机型。预检 Shadowsocks 时把 `xray` 改为 `ss`。实际安装的引擎由粘贴的链接决定。

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0/install.sh
export MIFI_MODEL=t10
MIFI_ENGINE=xray sh install.sh --check && sh install.sh
```

**Upgrading** keeps your current server, lists and IPv6 setting. T9 v1.0.0 users can still run `/data/qfort9/qfort9 update`. On v1.1.x, run `/data/qfort9/qformifi update`. Switch back to Shadowsocks with v1.2.0 before downgrading to v1.1.x or earlier. See [offline installation and rollback](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.md#offline-installation-and-rollback).

**升级**保留当前节点、名单和 IPv6 设置。T9 v1.0.0 可继续使用 `/data/qfort9/qfort9 update`，v1.1.x 可用 `/data/qfort9/qformifi update`。回退至 v1.1.x 或更早版本前，请先用 v1.2.0 切回 Shadowsocks。详见[离线安装与回退](https://github.com/PVQQ/QforMiFi/blob/v1.2.0/README.zh-CN.md#离线安装与回退)。

Use `QforMiFi.tar.gz` and `SHA256SUMS` offline. `QforT9.tar.gz` is identical for the legacy updater. An authorized root shell is required. Tests use simulated networks and QEMU. Hardware and firmware still need validation.

离线安装请下载 `QforMiFi.tar.gz` 和 `SHA256SUMS`。同内容的 `QforT9.tar.gz` 供旧更新器使用。安装需要已有授权的 root Shell。测试使用模拟网络和 QEMU，具体机型及固件仍需实机验证。
