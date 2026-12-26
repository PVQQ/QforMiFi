# QforMiFi v1.1.0

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.1.0/README.md) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.1.0/README.zh-CN.md)

QforT9 is now QforMiFi. Adds profiles for Franklin T10 and A10, Alcatel LINKZONE 2, T-Mobile Hotspot TMOHS1 and AT&T Turbo Hotspot 2 alongside the original T9. Tested on simulated networks. Individual firmware builds still need hardware tests. An authorized root shell is required.

QforT9 已改名为 QforMiFi。保留 T9，新增 T10、A10、LINKZONE 2、TMOHS1 和 Turbo Hotspot 2。测试使用模拟网络，具体固件仍需真机验证。需要已有授权的 root Shell。

On a computer connected to the hotspot, replace `t10` with your model and check before installing. 在连接热点的电脑上，将 `t10` 换成自己的机型，先检查再安装。

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.1.0/install.sh
export MIFI_MODEL=t10
sh install.sh --check && sh install.sh
```

Use `QforMiFi.tar.gz` and `SHA256SUMS` for offline installation. The identical `QforT9.tar.gz` preserves the original updater. Settings and lists stay in `/data/qfort9`.

离线安装请下载 `QforMiFi.tar.gz` 和 `SHA256SUMS`。同内容的 `QforT9.tar.gz` 供旧版更新器使用。配置与名单仍在 `/data/qfort9`。
