QforT9 v1.0.0 • Franklin T9 (R717) • ARMv7

[English guide](https://github.com/PVQQ/QforT9/blob/v1.0.0/README.md) · [中文手册](https://github.com/PVQQ/QforT9/blob/v1.0.0/README.zh-CN.md)

Root SSH access is required. By default, Spotify goes through Shadowsocks, other IPv4 traffic goes direct, and IPv6 forwarding is blocked. Includes domain and IP rules, DNS routing, service recovery, checked updates and rollback. Tested in a simulated network. Firmware compatibility and sustained throughput need hardware testing.

需要 root SSH。默认仅代理 Spotify，其他 IPv4 流量直连，阻止 IPv6 转发。支持域名和 IP 分流、DNS 分流、服务恢复、更新校验和失败回滚。测试使用模拟网络，固件兼容性和持续吞吐量仍需实机验证。

Run on a Mac or Linux computer connected to the hotspot. 在连接热点的 Mac 或 Linux 电脑运行以下命令。

```sh
curl -fsSL https://github.com/PVQQ/QforT9/releases/download/v1.0.0/install.sh | sh
```

For offline installation, use `QforT9.tar.gz` and verify it against `SHA256SUMS`. 离线安装请下载 `QforT9.tar.gz` 并按手册校验。
