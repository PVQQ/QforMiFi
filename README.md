# QforMiFi

[中文手册](README.zh-CN.md) · [Stable release](https://github.com/PVQQ/QforMiFi/releases/latest)

QforMiFi (formerly QforT9) routes traffic from clients on Linux LTE hotspots. By default Spotify uses your Shadowsocks server and other IPv4 traffic goes direct. New installations check IPv6 connectivity automatically and apply the same rules when both paths work. The hotspot itself keeps its normal connection.

[Wi-Fi, web passwords, resets and carrier unlocks](docs/access.md) · [Model selection, versions and recovery](docs/hotspots.md)

| Hotspot | Label | Installer setting |
|---|---|---|
| Franklin T9 | R717 | `MIFI_MODEL=t9` |
| Franklin T10 (T-Mobile) | RT410 | `MIFI_MODEL=t10` |
| Franklin A10 (AT&T) | RT410 | `MIFI_MODEL=a10` |
| Alcatel LINKZONE 2 | MW43TM | `MIFI_MODEL=linkzone2` |
| T-Mobile Hotspot | TMOHS1 | `MIFI_MODEL=tmohs1` |
| AT&T Turbo Hotspot 2 | CT2MHS01 | `MIFI_MODEL=turbo2` |

**Multi-model support starts with v1.1.0 and needs hardware validation.** Version 1.0.0 is for the T9 only. Upgrades retain `/data/qfort9`, settings, lists and the original init path. The legacy `/data/qfort9/qfort9` command still works.

## Before you install

- Confirm you have authorized root SSH or a local root shell on your device. A web login alone is insufficient. With web access only, try a [downstream router](docs/hotspots.md#lte).
- Enable TCP and UDP on a plain Shadowsocks server and copy its `ss://` link. Use `chacha20-ietf-poly1305` if you are setting up a new server.
- The target is ARMv7 with BusyBox, dnsmasq, iptables/ip6tables, TPROXY and policy routing. All modes require IPv6 REJECT and readable `ip -6 rule` output. Leave routing table 233, mark `0x1000000`, priority 100 and ports 60053, 60054, 60055 and 60080 available. QforMiFi manages table 233 exclusively while running.
- Run `df -h /data /run /` and `free` on the hotspot. Allow at least 5 MiB free on /data for a fresh install. The compressed executable alone is 4.35 MiB. Keep room on / for startup files and in RAM for /run, including the extracted program and an update backup. Use the computer installer if RAM is tight.

**Test coverage.** CI uses a simulated hotspot with an 8,300 KiB data partition and an x86-64 proxy. CI also runs the bundled ARM executable in TCP and UDP tunnel mode under QEMU (Cortex-A7) and compares it byte for byte with the pinned upstream build. No specific firmware revision, minimum RAM or sustained throughput has been verified on hardware.

## Install

Join the main Wi-Fi and check the web interface and direct LTE connection. Get the complete directory with the installer and ARM executable on a Mac or Linux computer. Replace `t10` with the value for your model. If you already extracted a [verified offline package](#offline-installation-and-rollback), run just the last two lines inside its directory.

```sh
git clone --depth 1 https://github.com/PVQQ/QforMiFi.git
cd QforMiFi
export MIFI_MODEL=t10
sh install.sh --check
```

Check the reported model, LAN and startup mode. After `preflight passed`, run the installer in the same terminal. Paste your `ss://` link and sign in to SSH when prompted.

```sh
sh install.sh
```

- Preflight runs the executable and briefly tests firewall rules and policy routing. It needs no server link. For inventory alone, use the [read-only report](docs/hotspots.md).
- The installer can identify explicit model markers. If it only sees RT410, choose T10 or A10 by original carrier. For a generic chipset, check the label and select your model. Conflicts with detected or saved models stop installation.
- The SSH default is `192.168.0.1`. Selecting A10 uses `mobile.hotspot` and Turbo Hotspot 2 uses `hotspot.webui`. For a different address, set `export MIFI_HOST=192.168.1.1` with your actual address before preflight. The legacy `T9_HOST` also works.
- The SSH address or a single private interface selects the LAN. If ambiguous, identify the main Wi-Fi gateway interface and set e.g. `export MIFI_LAN=br0`. Updates retain the interface unless explicitly overridden.
- Startup defaults to SysV. For a read-only init directory or missing `update-rc.d`, set `export MIFI_BOOT=manual` before preflight. Manual mode starts the service now and removes any previous startup entry. Run `/data/qfort9/qformifi start` after reboot. Updates retain the preference. Choose `sysv` to switch back.
- In a local root shell, place the full package in a temporary directory with enough room. Enter the package directory, set the model, then run `sh install.sh --local --check` followed by `sh install.sh --local`. This path needs no SSH server.

Reconnect clients. On the hotspot run `/data/qfort9/qformifi status`. Check that service and sslocal are running and the firewall is set. Test both a listed site and an unlisted one. Preflight cannot verify the server password.

## Routing

Edit `/data/qfort9/settings.conf` on the hotspot. Keep the single quotes. This file is read by a root shell, so keep it private and only use settings you trust. Back up this file and the two lists before upgrades.

| Setting | Effect |
|---|---|
| `DEFAULT='direct'` | Only entries in `proxy.txt` use the server. |
| `DEFAULT='proxy'` | Traffic uses the server except for `direct.txt` and local exceptions. |
| `IPV6='auto'` | Default for fresh installs on all six models. Route IPv6 after successful checks. Otherwise block it. |
| `IPV6='block'` | Always block forwarded IPv6. |
| `IPV6='proxy'` | Apply the IPv4 rules to IPv6 without automatic checks. Requires IPv6 support on the hotspot and server. |
| `DNS='1.1.1.1'` | Resolver for proxied domains, reached through the server. |
| `LAN='bridge0'` | Main Wi-Fi interface selected during installation. |

Put one domain, IP address or CIDR per line in `proxy.txt` or `direct.txt`. Domain rules cover subdomains. Keep `mobile.hotspot` and `hotspot.webui` in the direct list. For example, to add a domain and an address range to the default proxy list, append

```text
example.org
203.0.113.0/24
```

Run `/data/qfort9/qformifi check`, then `/data/qfort9/qformifi restart`. Reconnect clients to clear old connections. Avoid overlapping entries. Sites sharing a CDN address may follow the same rule.

The installer reads SERVER, PORT, METHOD and PASSWORD from the link. It accepts `aes-128-gcm`, `aes-256-gcm`, `chacha20-ietf-poly1305` (also `chacha20-poly1305`), `2022-blake3-aes-128-gcm`, `2022-blake3-aes-256-gcm` and `2022-blake3-chacha20-poly1305`. Use a valid key for the selected method. Plugins and extra transports are unsupported.

### Automatic IPv6

**Upgrades keep your existing mode.** To opt in after upgrading, set `IPV6='auto'` in `/data/qfort9/settings.conf` and run these commands on the hotspot.

```sh
/data/qfort9/qformifi check &&
/data/qfort9/qformifi restart &&
/data/qfort9/qformifi status
```

- `IPv6 auto -> block` is the starting state. IPv4 routing continues. IPv6 needs kernel support for TPROXY and policy routing, a public IPv6 address on the LAN and an IPv6 default route. If the IPv6 listener was unavailable at startup, restart QforMiFi once the firmware is ready.
- `IPv6 auto -> proxy` means the checks passed. Both direct and proxied traffic follow your lists and `DEFAULT`. A firewall rule blocks IPv6 packets that would bypass the proxy via `FORWARD`. Failed checks return IPv6 to `block`. Successful retries restore routing automatically.

When prerequisites are met, about once a minute the hotspot asks Cloudflare at `[2606:4700:4700::1111]:53` for the A record of `one.one.one.one` over TCP and UDP. It checks the direct path first, then a temporary Shadowsocks tunnel on `127.0.0.1:60055` through your configured server. The probe sends no client domain names. A network that blocks these queries can keep IPv6 in `block` even if other IPv6 sites work. Choose a fixed mode to disable probing.

Clients still use the hotspot's IPv4 DNS service for A and AAAA records. The firewall rejects ordinary client DNS over IPv6 on port 53.

## Commands on the hotspot

Prefix each command with `/data/qfort9/qformifi`.

| Command | Result |
|---|---|
| `version` / `status` | Print the version or inspect the service, memory, firewall and recent messages. |
| `check` | Check settings, lists, tools, routing and kernel support. |
| `log` | Show available boot and runtime logs. |
| `restart` | Apply changes. |
| `stop` / `start` | Go direct until the next start or reboot, or resume routing now. |
| `update` | Download and verify the latest stable release. Keep the model, settings and lists. |
| `uninstall` | Stop routing and disable startup. Files and credentials remain on disk. |
| `purge` | Type `DELETE` to remove the whole /data/qfort9 directory, including settings and custom files. |

To change servers, repeat the computer install and paste a new link. Press Enter on an empty line to keep the current one. SysV installs enable startup by default. A failed upgrade attempts to restore the previous files, service and startup state. If startup registration alone fails, the new version stays running. Free space on / and repeat the install before rebooting.

## Offline installation and rollback

Choose a [release](https://github.com/PVQQ/QforMiFi/releases) for your device. For v1.1.1, download `QforMiFi.tar.gz` and `SHA256SUMS` to a clean directory. On macOS replace `sha256sum` with `shasum -a 256`.

```sh
awk '$2 == "QforMiFi.tar.gz"' SHA256SUMS | sha256sum -c - &&
tar -xzf QforMiFi.tar.gz &&
cd QforMiFi-v1.1.1
```

Select the model, run preflight and install as above. Before rolling back to v1.1.0 or earlier, change `auto` to `IPV6='block'` in `settings.conf`. Older installers keep the file but cannot read `auto`. Follow the previous version’s guide and restore compatible backups if necessary. New releases include an identical `QforT9.tar.gz` for legacy updaters. A checksum catches damaged downloads but cannot independently authenticate the publisher.

## Troubleshooting

- **Some sites go direct.** Clients need to use the hotspot DNS for domain rules. Private DNS or browser DNS over HTTPS leaves only IP rules and DEFAULT. After sslocal restarts, a cached domain can go direct for about a minute. Reconnect to refresh it.
- **No connection.** Try `status`, `log` and `check`. If the server fails, proxied sites fail. If sslocal fails, even direct TCP and UDP can stall until the supervisor restarts it, normally within five seconds. The local admin page and SSH remain available. Run `stop` for direct access.
- **Table 233 in use.** Inspect `ip rule`, `ip -6 rule` and both routing tables. Resolve the conflict with the other service before installing. Do not flush a shared table.
- **Download or checksum error.** Retry from a computer or use the verified offline package. Never skip verification to fix a download error.
- **Direct traffic during recovery.** Traffic can go direct during boot, a firmware firewall reset or update rollback. It can stay direct if startup fails. QforMiFi handles client TCP and UDP only. Private IPv4 ranges, ping and protocols such as IPsec bypass the proxy. Even direct public TCP and UDP pass through sslocal, so CPU speed limits throughput.

## Build and tests

From the repository root on Linux, `sh build.sh` rebuilds the compressed ARM client from the pinned upstream release. To rebuild the IPv6 probe from `tools/probe6.c`, run `sh tools/build-probe6.sh` on Ubuntu 24.04 with `gcc-arm-linux-gnueabihf`, `make`, `curl`, `sha256sum`, `tar` and `gzip`. It verifies musl 1.2.6, builds it statically and writes `build/probe6.gz`. No compiler is needed on the hotspot.

`sh package.sh` assembles release assets under `build/release`. Run `tests/unit.sh` without root. Run `tests/network.sh` only in a disposable VM following its header. It changes root login settings, startup files and networking.

For a release, update the version in the service, installer and release notes together. Push a matching version tag at the tested main commit, or run Release from main. The workflow requires successful push tests.

## License

[MIT](LICENSE). Includes [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 and Spotify domains from [domain-list-community](https://github.com/v2fly/domain-list-community). The IPv6 probe links against musl. See `qfort9/` for upstream licenses.
