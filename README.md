# QforT9

[中文手册](README.zh-CN.md) · [Stable release](https://github.com/PVQQ/QforT9/releases/latest)

QforT9 routes traffic from devices on a rooted Franklin T9 (R717) hotspot. By default, Spotify uses your Shadowsocks server. Other IPv4 traffic goes direct and IPv6 forwarding is blocked. The T9 itself keeps its normal connection.

[First login, passwords and firmware recovery](docs/hotspots.md) · [Other LTE hotspots](docs/hotspots.md#lte)

## Before you install

- Connect to the hotspot and confirm that you have root SSH access. The default address is `192.168.0.1`. QforT9 does not root the device.
- Enable TCP and UDP on a plain Shadowsocks server and copy its `ss://` link. Use `chacha20-ietf-poly1305` if you are setting up a new server.
- The target is ARMv7 with BusyBox, dnsmasq, iptables/ip6tables, TPROXY and policy routing. Leave routing table 233, mark `0x1000000`, priority 100 and ports 60053, 60054 and 60080 available. QforT9 manages table 233 exclusively while running.
- Run `df -h /data /run /` and `free` on the T9. Allow at least 5 MiB free on /data for a fresh install. The compressed executable alone is 4.35 MiB. Keep room on / for startup files and in RAM for /run, including the extracted program and an update backup. Use the computer installer if RAM is tight.

**Test coverage.** CI uses a simulated hotspot with an 8,300 KiB data partition and an x86-64 proxy. It also compares the bundled ARM executable with the pinned upstream build. No specific T9 firmware revision, minimum RAM or sustained throughput has been verified on hardware.

## Install

On a Mac or Linux computer connected to the hotspot, run

```sh
curl -fsSL https://github.com/PVQQ/QforT9/releases/latest/download/install.sh | sh
```

Paste your link at the prompt, then enter the T9 SSH password. For a different address, replace the final `sh` with `T9_HOST=192.168.1.1 sh`. On Windows, open an SSH session to the T9 and run this on the hotspot if its wget supports HTTPS and redirects.

```sh
wget -qO- https://github.com/PVQQ/QforT9/releases/latest/download/install.sh | sh
```

The downloaded installer selects its own numbered release and verifies the archive with SHA256 before extraction. Downloads need `sha256sum` or `shasum`. After you see `installed`, reconnect your devices. Run `/data/qfort9/qfort9 status` on the T9. Check that the service and sslocal are running and the firewall is set. Test a listed site as well. Startup checks cannot verify your server password.

## Routing

Edit `/data/qfort9/settings.conf` on the T9. Keep the single quotes. This file is read by a root shell, so keep it private and only use settings you trust. Back up this file and the two lists before upgrades.

| Setting | Effect |
|---|---|
| `DEFAULT='direct'` | Only entries in `proxy.txt` use the server. |
| `DEFAULT='proxy'` | Traffic uses the server except for `direct.txt` and local exceptions. |
| `IPV6='block'` | Reject forwarded IPv6. This is the default. |
| `IPV6='proxy'` | Apply the same routing rules to IPv6. The server needs IPv6 connectivity. |
| `DNS='1.1.1.1'` | Resolver for proxied domains, reached through the server. |
| `LAN='bridge0'` | Hotspot network interface. |

Put one domain, IP address or CIDR per line in `proxy.txt` or `direct.txt`. Domain rules cover subdomains. Keep `mobile.hotspot` in the direct list. For example, to add a domain and an address range to the default proxy list, append

```text
example.org
203.0.113.0/24
```

Run `/data/qfort9/qfort9 check`, then `/data/qfort9/qfort9 restart`. Reconnect clients to clear old connections. Avoid overlapping entries. Sites sharing a CDN address may follow the same rule.

The installer reads SERVER, PORT, METHOD and PASSWORD from the link. It accepts `aes-128-gcm`, `aes-256-gcm`, `chacha20-ietf-poly1305` (also `chacha20-poly1305`), `2022-blake3-aes-128-gcm`, `2022-blake3-aes-256-gcm` and `2022-blake3-chacha20-poly1305`. Use a valid key for the selected method. Plugins and extra transports are unsupported.

## Commands on the T9

Prefix each command with `/data/qfort9/qfort9`.

| Command | Result |
|---|---|
| `version` / `status` | Print the version or inspect the service, memory, firewall and recent messages. |
| `check` | Check settings, lists, tools, routing and kernel support. |
| `log` | Show available boot and runtime logs. |
| `restart` | Apply changes. |
| `stop` / `start` | Go direct until the next start or reboot, or resume routing now. |
| `update` | Download and verify the latest stable package, keeping the server and lists. |
| `uninstall` | Stop routing and disable startup. Files and credentials remain on disk. |
| `purge` | Type `DELETE` to remove the whole /data/qfort9 directory, including settings and custom files. |

To change servers, repeat the computer install and paste a new link. Press Enter on an empty line to keep the current one. A successful install enables startup. A failed upgrade attempts to restore the previous files, service and startup state. If startup registration alone fails, the new version stays running. Free space on / and repeat the install before rebooting.

## Offline installation and rollback

Download all three assets from the [chosen release](https://github.com/PVQQ/QforT9/releases). In a clean directory on Linux, run the following commands for v1.0.0. For another version, change the directory name. On macOS use `shasum -a 256 -c SHA256SUMS` in the first line.

```sh
sha256sum -c SHA256SUMS &&
tar -xzf QforT9.tar.gz &&
sh QforT9-v1.0.0/install.sh
```

Use the same steps to return to an earlier release. Restore compatible settings if needed. Only use trusted packages. Checksums from the release detect download errors but do not independently authenticate the publisher.

## Troubleshooting

- **Some sites go direct.** Clients need to use the hotspot DNS for domain rules. Private DNS or browser DNS over HTTPS leaves only IP rules and DEFAULT. After sslocal restarts, a cached domain can go direct for about a minute. Reconnect to refresh it.
- **No connection.** Try `status`, `log` and `check`. If the server fails, proxied sites fail. If sslocal fails, even direct TCP and UDP can stall until the supervisor restarts it, normally within five seconds. The local admin page and SSH remain available. Run `stop` for direct access.
- **Table 233 in use.** Inspect `ip rule`, `ip -6 rule` and both routing tables. Resolve the conflict with the other service before installing. Do not flush a shared table.
- **Download or checksum error.** Retry from a computer or use the verified offline package. Never skip verification to fix a download error.
- **Direct traffic during recovery.** Traffic can go direct during boot, a firmware firewall reset or update rollback. It can stay direct if startup fails. QforT9 handles client TCP and UDP only. Private IPv4 ranges, ping and protocols such as IPsec bypass the proxy. Even direct public TCP and UDP pass through sslocal, so CPU speed limits throughput.

## Build and tests

On Linux, `sh build.sh` recreates the ARM package from the pinned release. `sh package.sh` assembles release assets under `build/release`. Run `tests/unit.sh` without root. Run `tests/network.sh` only in a disposable VM following its header. It changes root login settings, startup files and networking.

For a release, update the version in the service, installer and release notes together. Push a matching version tag at the tested main commit, or run Release from main. The workflow requires successful push tests.

## License

[MIT](LICENSE). Includes [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 and Spotify domains from [domain-list-community](https://github.com/v2fly/domain-list-community). Both upstream licenses are included in `qfort9/`.
