# QforMiFi v1.1.1

[English guide](https://github.com/PVQQ/QforMiFi/blob/v1.1.1/README.md) · [中文手册](https://github.com/PVQQ/QforMiFi/blob/v1.1.1/README.zh-CN.md)

Fresh installs on all six models default to `IPV6='auto'`. The hotspot checks direct and Shadowsocks IPv6 connectivity over TCP and UDP. If either check fails, IPv6 stays blocked while IPv4 routing continues. The service retries automatically. [How the Cloudflare DNS probe works](https://github.com/PVQQ/QforMiFi/blob/v1.1.1/README.md#automatic-ipv6)

六款机型新装默认使用 `IPV6='auto'`，通过 TCP 和 UDP 检测直连与 Shadowsocks 节点的 IPv6 连通性。任一路径检测失败就阻止 IPv6 转发，IPv4 继续分流。重试通过后自动恢复。[Cloudflare DNS 探测说明](https://github.com/PVQQ/QforMiFi/blob/v1.1.1/README.zh-CN.md#ipv6-自动检测)

**Upgrades keep `block` or `proxy`.** To enable automatic checks, set `IPV6='auto'` in `/data/qfort9/settings.conf`, then run the commands below on the hotspot.

**升级保留原有的 `block` 或 `proxy`。** 如需开启自动检测，在 `/data/qfort9/settings.conf` 中改为 `IPV6='auto'`，再在热点上运行以下命令。

```sh
/data/qfort9/qformifi check &&
/data/qfort9/qformifi restart &&
/data/qfort9/qformifi status
```

An authorized root shell is required. Tests use simulated networks and QEMU. Hardware and firmware still need validation.

需要已有授权的 root Shell。测试使用模拟网络和 QEMU，具体机型及固件仍需实机验证。

On a computer connected to the hotspot, replace `t10` with your model and check before installing. 在连接热点的电脑上，将 `t10` 换成自己的机型，先检查再安装。

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.1.1/install.sh
export MIFI_MODEL=t10
sh install.sh --check && sh install.sh
```

Use `QforMiFi.tar.gz` and `SHA256SUMS` for offline installation. The identical `QforT9.tar.gz` preserves the original updater. Settings and lists stay in `/data/qfort9`.

离线安装请下载 `QforMiFi.tar.gz` 和 `SHA256SUMS`。同内容的 `QforT9.tar.gz` 供旧版更新器使用。配置与名单仍在 `/data/qfort9`。
