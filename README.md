# QforMiFi

[中文手册](README.zh-CN.md) · [Stable release](https://github.com/PVQQ/QforMiFi/releases/latest)

QforMiFi routes traffic for devices connected to a Linux LTE hotspot. By default Spotify uses the proxy and other IPv4 traffic goes direct. New installations check IPv6 automatically and apply the same lists when both paths work. The hotspot keeps its own connection.

**Start with your access level.** With authorized root SSH or a local root shell, [check and install](#install). With web access only, see [sign-in and carrier unlocks](docs/access.md) or use a [downstream router](docs/hotspots.md#lte). A carrier unlock does not enable SSH.

## Models and protocols

Select a model for Wi-Fi, first web sign-in, software versions, reset and carrier unlock instructions. See also the [T9 firmware timeline](docs/hotspots.md#r717). **✓ means the profile passed simulated network tests. All six still need hardware validation.** For RT410, use the original carrier to distinguish T10 from A10.

| Hotspot and label | `MIFI_MODEL` | Shadowsocks | VLESS + REALITY + Vision | IPv6 |
|---|---|---|---|---|
| [Franklin T9](docs/access.md#t9) · R717 | `t9` | ✓ | ✓ | Auto |
| [Franklin T10 (T-Mobile)](docs/access.md#t10) · RT410 | `t10` | ✓ | ✓ | Auto |
| [Franklin A10 (AT&T)](docs/access.md#a10) · RT410 | `a10` | ✓ | ✓ | Auto |
| [Alcatel LINKZONE 2](docs/access.md#linkzone2) · MW43TM | `linkzone2` | ✓ | ✓ | Auto |
| [T-Mobile Hotspot](docs/access.md#tmohs1) · TMOHS1 | `tmohs1` | ✓ | ✓ | Auto |
| [AT&T Turbo Hotspot 2](docs/access.md#turbo2) · CT2MHS01 | `turbo2` | ✓ | ✓ | Auto |

- **Choose a server.** An `ss://` link installs Shadowsocks. Allow 5 MiB on `/data`. A `vless://` link installs lightweight Xray. Allow 7 MiB on `/data`. Xray supports REALITY + Vision over raw TCP only. Both clients forward TCP and UDP. Only one is installed at a time. See [server links](#server-links).
- **Test coverage.** Both clients were tested for installation, DNS, TCP, UDP and automatic IPv6 routing on all six profiles. The T9 profile also covered inner TLS with Vision, switching clients and rollback after a failed switch. QEMU tested the ARMv7 binaries separately on an emulated Cortex-A7. Firmware compatibility, minimum available RAM and sustained throughput still need hardware tests.
- **Upgrading.** QforT9 v1.0.0 supported only the T9. Multi-model support began with v1.1.0. All models use `/data/qfort9/qformifi` to keep upgrades compatible. [Legacy names](docs/hotspots.md#legacy) · [Versions and recovery](docs/hotspots.md#identify-the-version)

## Before you install

- From a computer, preflight and installation both require root SSH on the hotspot. If you only know the web password, [check your access](docs/access.md#shell).
- Get a private `ss://` or `vless://` link from your server. Check the [supported settings](#server-links) and enable TCP and UDP forwarding. Never post the link, configuration or raw logs.
- The target is ARMv7 with BusyBox, dnsmasq, iptables/ip6tables, TPROXY and policy routing. All modes require IPv6 REJECT and readable `ip -6 rule` output. Leave routing table 233, mark `0x1000000`, priority 100 and ports 60053, 60054, 60055 and 60080 available. QforMiFi manages table 233 exclusively while running.
- Run `df -h /data /run /` and `free` on the hotspot. Both `/data` and `/run` must be writable and allow execution. The compressed clients take about 4.35 MiB and 6.34 MiB respectively. Xray alone expands to 16.75 MiB in `/run`. The installer checks space for the actual files. Leave room on `/` for startup files and in RAM for the extracted program and temporary backups in `/run`. Install from a computer if RAM is tight.

## Install

**Download a release asset.** For online installation, download [install.sh](https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0/install.sh) in an empty directory on a Mac or Linux computer. For offline installation, download [QforMiFi.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0/QforMiFi.tar.gz) and [SHA256SUMS](https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0/SHA256SUMS). [Verify and extract](#offline-installation-and-rollback), enter the extracted directory and skip the download command below. GitHub’s **Source code** and **Code → Download ZIP** archives lack the built Xray files.

Join the main Wi-Fi and check the web interface and direct LTE connection. Replace `t10` with your [model value](#models-and-protocols), for example `linkzone2` for LINKZONE 2.

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.2.0/install.sh
export MIFI_MODEL=t10
```

Run **one** preflight for the engine you plan to use. Without `MIFI_ENGINE`, preflight uses your installed profile or Shadowsocks on a new device.

```sh
MIFI_ENGINE=ss sh install.sh --check
# or
MIFI_ENGINE=xray sh install.sh --check
```

After `preflight passed`, confirm the model, LAN and startup mode. In the same terminal, run the installer, paste the link and press Enter. Input is normally hidden. First installs require a link. On an existing install, pressing Enter alone keeps the current server. The link selects the installed client. `MIFI_ENGINE` only selects a preflight without a link.

```sh
sh install.sh
```

- Preflight checks space, the executable, an IPv4 UDP port 53 listener on the LAN and temporary firewall rules. It tests policy routing if the service is stopped. It needs no server credentials and checks neither DNS responses nor server connectivity. For inventory alone, use the [read-only report](docs/hotspots.md#check-the-hotspot-before-installing).
- To check your own link without putting it in shell history or process listings, store it as a single line in a private file and run `sh install.sh --check --stdin < node.txt`. Install with `sh install.sh --stdin < node.txt`. Keep the file private and remove it when done.
- The installer can identify explicit model markers. If it only sees RT410, choose T10 or A10 by original carrier. For a generic chipset, check the label and select your model. Conflicts with detected or saved models stop installation.
- The SSH default is `192.168.0.1`. Selecting A10 uses `mobile.hotspot` and Turbo Hotspot 2 uses `hotspot.webui`. For a different address, set `export MIFI_HOST=192.168.1.1` with your actual address before preflight. The legacy `T9_HOST` also works.
- The SSH address or a single private interface selects the LAN. If ambiguous, identify the main Wi-Fi gateway interface and set e.g. `export MIFI_LAN=br0`. Updates retain the interface unless explicitly overridden.
- Startup defaults to SysV. For a read-only init directory or missing `update-rc.d`, set `export MIFI_BOOT=manual` before preflight. Manual mode starts the service now and removes any previous startup entry. Run `/data/qfort9/qformifi start` after reboot. Updates retain the preference. Choose `sysv` to switch back.
- In a local root shell, place the full package in a temporary directory with enough room. Enter the package directory, set the model, then run `MIFI_ENGINE=xray sh install.sh --local --check` (or use `ss`) followed by `sh install.sh --local`. This path needs no SSH server.

Reconnect clients. On the hotspot run `/data/qfort9/qformifi status`. Check that the service and selected client (`sslocal` or `xray`) are running and the firewall is set. Test both a listed site and an unlisted one.

## Server links

**Shadowsocks** accepts plain `ss://` links. A new server can use `chacha20-ietf-poly1305`. The other supported methods are `aes-128-gcm`, `aes-256-gcm`, `2022-blake3-aes-128-gcm`, `2022-blake3-aes-256-gcm` and `2022-blake3-chacha20-poly1305`. The installer recognizes the alias `chacha20-poly1305`. Use a key valid for the method.

**Xray** accepts a single `vless://` endpoint over raw TCP with REALITY and Vision. The following is a template. Replace every placeholder with the value from your provider. Use brackets around an IPv6 server address.

```text
vless://UUID@SERVER:443?type=tcp&encryption=none&security=reality&flow=xtls-rprx-vision&sni=NAME&fp=chrome&pbk=PUBLIC_KEY&sid=SHORT_ID
```

- Use the standard UUID, `security=reality`, `flow=xtls-rprx-vision`, server name (`sni`) and 43-character unpadded Base64url public key (`pbk`). Never use the server private key. `sid` is an even number of hexadecimal digits up to 16. Leave it empty only if the server accepts an empty ID.
- `type` accepts `tcp` or `raw`. `encryption` and `headerType` accept `none`. These fields can be omitted. The client supports UDP including port 443 while the link uses the standard Vision flow.
- `fp` defaults to `chrome`. Other choices are `firefox`, `safari` and `random`. Omit `spx` or use `/`. The installer rejects unsupported VLESS options. The lightweight client has no extra transports, plugins or general-purpose Xray JSON import.

**Switching engines.** Keep a private copy of your old link. Run the matching preflight, repeat `sh install.sh` and paste the new link. Switching preserves your routing lists, default route policy and IPv6 setting. The installer replaces the compressed engine and its licenses. It removes the REALITY fields when switching back to Shadowsocks. Changing `METHOD` alone cannot install another engine.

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

Both clients use `SERVER` and `PORT`. For Shadowsocks, `METHOD` and `PASSWORD` hold the cipher and key. For Xray, `METHOD='vless'` selects the client and `PASSWORD` holds the UUID. The installer also sets `SNI`, `PUBLIC_KEY`, `SHORT_ID` and `FINGERPRINT`.

Use the hotspot DNS for domain rules. With Xray, dnsmasq forwards requests to the local TCP/UDP listener on `127.0.0.1:60054`. The client sends a UDP query to the hotspot resolver for direct names or through the proxy to `DNS` for proxied names. If UDP replies are truncated, it retries over TCP through the same path to the same resolver. It remembers routing decisions for A and AAAA answers briefly in RAM. A failed proxied lookup is never retried through the carrier.

### Automatic IPv6

**Upgrades keep your existing mode.** To opt in after upgrading, set `IPV6='auto'` in `/data/qfort9/settings.conf` and run these commands on the hotspot.

```sh
/data/qfort9/qformifi check &&
/data/qfort9/qformifi restart &&
/data/qfort9/qformifi status
```

- `IPv6 auto -> block` is the starting state. IPv4 routing continues. IPv6 needs kernel support for TPROXY and policy routing, a public IPv6 address on the LAN and an IPv6 default route. If the IPv6 listener was unavailable at startup, restart QforMiFi once the firmware is ready.
- `IPv6 auto -> proxy` means the checks passed. Both direct and proxied traffic follow your lists and `DEFAULT`. A firewall rule blocks IPv6 packets that would bypass the proxy via `FORWARD`. Failed checks return IPv6 to `block`. Successful retries restore routing automatically.

When prerequisites are met, about once a minute the hotspot asks Cloudflare at `[2606:4700:4700::1111]:53` for the A record of `one.one.one.one` over TCP and UDP. It checks the direct path first, then a temporary tunnel using the selected engine on `127.0.0.1:60055` through your configured server. The probe sends no client domain names. A network that blocks these queries can keep IPv6 in `block` even if other IPv6 sites work. Choose a fixed mode to disable probing.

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

To upgrade from QforT9 v1.0.0 on the T9, run `/data/qfort9/qfort9 update`. From v1.1.x, use `/data/qfort9/qformifi update`. Both keep Shadowsocks and the existing settings. To move to Xray, [switch engines](#server-links) with the new installer. SysV installs enable startup by default. A failed upgrade attempts to restore the previous files, service and startup state. If startup registration alone fails, the new version stays running. Free space on / and repeat the install before rebooting.

## Offline installation and rollback

Choose a [release](https://github.com/PVQQ/QforMiFi/releases) for your device. For v1.2.0, download `QforMiFi.tar.gz` and `SHA256SUMS` to a clean directory. On macOS replace `sha256sum` with `shasum -a 256`.

```sh
awk '$2 == "QforMiFi.tar.gz"' SHA256SUMS | sha256sum -c - &&
tar -xzf QforMiFi.tar.gz &&
cd QforMiFi-v1.2.0
```

Select the model, run preflight and install as above. **Before downgrading from Xray to v1.1.x or earlier, switch to a working Shadowsocks link using v1.2.0.** For v1.1.0 or earlier, also change `auto` to `IPV6='block'` in `settings.conf`. Download the target version’s archive and checksum, verify them, and use that archive’s installer. Only the T9 can use v1.0.0. New releases include an identical `QforT9.tar.gz` for legacy updaters. A checksum catches damaged downloads but cannot independently authenticate the publisher.

## Troubleshooting

- **Some sites go direct.** Clients need to use the hotspot DNS for domain rules. Private DNS or browser DNS over HTTPS leaves only IP rules and DEFAULT. After the client restarts, a cached domain can go direct for about a minute. Reconnect to refresh it.
- **No connection.** Try `status`, `log` and `check`. If the server fails, proxied sites fail. If the selected client fails, even direct TCP and UDP can stall until the supervisor restarts it, normally within five seconds. The local admin page and SSH remain available. Run `stop` for direct access.
- **Table 233 in use.** Inspect `ip rule`, `ip -6 rule` and both routing tables. Resolve the conflict with the other service before installing. Do not flush a shared table.
- **Download or checksum error.** Retry from a computer or use the verified offline package. Never skip verification to fix a download error.
- **Direct traffic during recovery.** Traffic can go direct during boot, a firmware firewall reset or update rollback. It can stay direct if startup fails. QforMiFi handles client TCP and UDP only. Private IPv4 ranges, ping and protocols such as IPsec bypass the proxy. Even direct public TCP and UDP pass through the selected client, so CPU speed limits throughput.

## Build and tests

From the repository root on Linux, `sh build.sh` rebuilds the compressed ARM Shadowsocks client from the pinned upstream release. To rebuild the IPv6 probe from `tools/probe6.c`, run `sh tools/build-probe6.sh` on Ubuntu 24.04 with `gcc-arm-linux-gnueabihf`, `make`, `curl`, `sha256sum`, `tar` and `gzip`. It verifies musl 1.2.6, builds it statically and writes `build/probe6.gz`. No compiler is needed on the hotspot.

The source checkout needs an Xray build before packaging. On Linux with Go 1.27.4, Git, gzip and Python 3, run

```sh
sh tools/build-xray.sh
sh package.sh
```

The build script fetches the pinned [Xray-core v26.12.22 source](https://github.com/XTLS/Xray-core/tree/cb0b20ee851d7fd68a903756b0c6ae3cd6486349), tests this project's client in `xray/` and builds ARMv7 and x86-64 binaries. The release archive in `build/release` contains both compressed ARM clients. Use the release archive for offline installs.

Run `tests/unit.sh` without root. Run `tests/network.sh` and `tests/xray-network.sh` in separate disposable VMs only, following their headers. The tests change network and startup settings. The Shadowsocks suite also changes the root login.

For a release, update the version in the service, installer and release notes together. Push a matching version tag at the tested main commit, or run Release from main. The workflow requires successful push tests.

## License

[MIT](LICENSE). Includes [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 and Spotify domains from [domain-list-community](https://github.com/v2fly/domain-list-community). The IPv6 probe links against musl. Xray-core is licensed under [MPL 2.0](https://github.com/XTLS/Xray-core/blob/cb0b20ee851d7fd68a903756b0c6ae3cd6486349/LICENSE). The release includes `qfort9/LICENSE.Xray` and `qfort9/LICENSES.xray.gz` alongside the other upstream licenses.
