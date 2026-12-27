# QforMiFi

[中文手册](README.zh-CN.md) · [Stable release](https://github.com/PVQQ/QforMiFi/releases/latest)

QforMiFi routes traffic for devices connected to a Linux LTE hotspot. By default Spotify uses the proxy and other IPv4 traffic goes direct. New installations check IPv6 automatically and apply the same lists when both paths work. The hotspot keeps its own connection.

**Start with your access level.** With authorized root SSH or a local root shell, [check and install](#install). With web access only, see [sign-in and carrier unlocks](docs/access.md) or use a [downstream router](docs/hotspots.md#lte). A carrier unlock does not enable SSH.

**Already installed?** Join the main Wi-Fi and open the [dashboard](#manage-from-your-phone) printed by the installer. You can manage the hotspot without a computer or internet access.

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
- **Hardware results.** [Look up a firmware or record a test](hardware/README.md). The database starts empty. `python3 tools/hardware.py summary` reads it locally. See [versions and recovery](docs/hotspots.md#identify-the-version).

## Before you install

- From a computer, preflight and installation both require root SSH on the hotspot. If you only know the web password, [check your access](docs/access.md#shell).
- Get a private `ss://` or `vless://` link from your server. Check the [supported settings](#server-links) and enable TCP and UDP forwarding. Never post the link, configuration or raw logs.
- The target is ARMv7 with BusyBox, dnsmasq, iptables/ip6tables, TPROXY and policy routing. All modes require IPv6 REJECT and readable `ip -6 rule` output. Leave routing table 233, mark `0x1000000`, priority 100 and ports 60053, 60054, 60055 and 60080 available. QforMiFi manages table 233 exclusively while running.
- Run `df -h /data /run /` and `free` on the hotspot. Both `/data` and `/run` must be writable and allow execution. The compressed clients take about 4.35 MiB and 6.34 MiB respectively. Xray alone expands to 16.75 MiB in `/run`. The installer checks space for the actual files. Leave room on `/` for startup files and in RAM for the extracted program and temporary backups in `/run`. Install from a computer if RAM is tight.

## Install

**Download a release asset.** For online installation, download [install.sh](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh) in an empty directory on a Mac or Linux computer. For offline installation, download [QforMiFi.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi.tar.gz) and [SHA256SUMS](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/SHA256SUMS). [Verify and extract](#offline-installation-and-rollback), enter the extracted directory and skip the download command below. GitHub’s **Source code** and **Code → Download ZIP** archives lack the compiled Web service and Xray.

**First installation** · Join the main Wi-Fi and check direct LTE access. All six models use `/data/qformifi` and `/run/qformifi`. To upgrade from v1.3.0 or v1.4.0, run `/data/qformifi/qformifi update` in a trusted hotspot shell. Your settings and existing Web password stay in place. New Web logins start with `admin`. For earlier layouts, use the original uninstaller first.

### Guided setup

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh
sh install.sh --wizard
```

Check the SSH host and verify its key. The wizard reads the model and resources, asks about startup, then identifies the engine from your private link. It shows a summary before running preflight and installing. You may be asked for SSH authentication twice. The language follows your terminal. Set `MIFI_LANG=en` or `MIFI_LANG=zh` to override it. On the hotspot use `sh install.sh --local --wizard`. Save the address, password and certificate fingerprint, then [sign in from your phone](#manage-from-your-phone).

The recommendations count free space plus the space recoverable from an installed client archive. The free-space reading itself shows only currently available space. These are planning estimates. Only preflight checks the files for your configuration.

| Client | Available RAM | Free /data | Free /run |
|---|---:|---:|---:|
| Shadowsocks | 24 MiB | 5 MiB | 16 MiB |
| Lightweight Xray | 48 MiB | 7 MiB | 26 MiB |

The estimate uses `MemAvailable` where possible and approximates it on older kernels. When `/run` is in RAM, extracted files also use memory. Avoid a local installation if resources are tight.

### Manual setup

Skip this section if the wizard succeeded. Replace `t10` with your [model value](#models-and-protocols).

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh
export MIFI_MODEL=t10
```

Run **one** preflight for the engine you plan to use. Without `MIFI_ENGINE`, preflight uses your installed profile or Shadowsocks on a new device.

```sh
MIFI_ENGINE=ss sh install.sh --check
# or
MIFI_ENGINE=xray sh install.sh --check
```

After `preflight passed`, confirm the model, LAN and startup mode. In the same terminal, run the installer, paste the link and press Enter. The terminal shows the pasted link. Use `--stdin` with a private file to avoid terminal echo. First installs require a link. On an existing install, pressing Enter alone keeps the current server. The link selects the installed client. `MIFI_ENGINE` only selects a preflight without a link.

```sh
sh install.sh
```

- Preflight checks space, the executable, an IPv4 UDP port 53 listener on the LAN and temporary firewall rules. It tests policy routing if the service is stopped. It needs no server credentials and checks neither DNS responses nor server connectivity. For inventory alone, use the [read-only report](docs/hotspots.md#check-the-hotspot-before-installing).
- To check your own link without putting it in shell history or process listings, store it as a single line in a private file and run `sh install.sh --check --stdin < node.txt`. Install with `sh install.sh --stdin < node.txt`. Keep the file private and remove it when done.
- The installer can identify explicit model markers. If it only sees RT410, choose T10 or A10 by original carrier. For a generic chipset, check the label and select your model. Conflicts with detected or saved models stop installation.
- The SSH default is `192.168.0.1`. Selecting A10 uses `mobile.hotspot` and Turbo Hotspot 2 uses `hotspot.webui`. For a different address, set `export MIFI_HOST=192.168.1.1` with your actual address before preflight.
- The SSH address or a single private interface selects the LAN. If ambiguous, identify the main Wi-Fi gateway interface and set e.g. `export MIFI_LAN=br0`. Updates retain the interface unless explicitly overridden.
- Startup defaults to SysV. For a read-only init directory or missing `update-rc.d`, set `export MIFI_BOOT=manual` before preflight. Manual mode starts the service now and removes any previous startup entry. After reboot run `/data/qformifi/qformifi web on` and `/data/qformifi/qformifi start` separately. Updates retain the preference. Choose `sysv` to switch back.
- In a local root shell, place the full package in a temporary directory with enough room. Enter the package directory, set the model, then run `MIFI_ENGINE=xray sh install.sh --local --check` (or use `ss`) followed by `sh install.sh --local`. This path needs no SSH server.

Reconnect clients. On the hotspot run `/data/qformifi/qformifi status`. Check that the service and selected client (`sslocal` or `xray`) are running and the firewall is set. Test both a listed site and an unlisted one.

## Manage from your phone

**From v1.4.1 or later** · Sign in at your usual HTTP or HTTPS address. Choose **Update** on Overview and confirm. The dashboard version appears beside **Hotspot management** at the top after sign-in. After installation, wait 20–30 seconds, reload the browser page and sign in with the same password to check the version. Your Web protocol, nodes and routing rules are preserved.

If an older updater cannot download the release, check the clock and network. For missing roots, connect a Mac or Linux computer to the hotspot’s main Wi-Fi and run the following once in an empty directory. Enter the hotspot’s root SSH password when prompted. Future updates can use the dashboard.

```sh
curl -fsSLo install.sh https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/install.sh &&
  sh install.sh --keep
```

**From v1.4.0** · Run `/data/qformifi/qformifi update` on the hotspot if it trusts the GitHub download certificate. Otherwise use a verified [offline archive](#offline-installation-and-rollback) for your installed client. Copy it to the hotspot, extract it in a fresh directory, then run `sh install.sh --local --keep` from the extracted folder. This preserves your server and rules without asking for the link. A hotspot without curl can use wget. If certificate verification fails, use a trusted computer to download and verify the archive.

**HTTP on a trusted LAN** · To use HTTP, run `/data/qformifi/qformifi web http` on the hotspot. Open the printed address, typically `http://192.168.0.1:8080/`. Ports 8080–8089 are tried in order. The choice persists across reboots. HTTP sends passwords, sessions and node links in clear text, so keep guests off this network. Use `/data/qformifi/qformifi web https` to return to the default encrypted mode. Switching restarts the manager only and requires another sign-in.

**Default HTTPS setup**

1. **Keep the installation output private.** Save the HTTPS address and certificate SHA-256 fingerprint. On first installation or after `web reset`, the QforMiFi password is `admin`. Anyone who can reach the dashboard can sign in with this default until you change it. You can now disconnect the computer.
2. Connect the phone to the hotspot’s **main Wi-Fi**. Open the exact address shown, for example `https://192.168.0.1:8443/`. The hotspot uses the first available port from 8443 to 8452. The factory dashboard keeps its own address and password.
3. Each hotspot creates its own self-signed certificate. Before entering a password, compare its fingerprint with the installer output or `/data/qformifi/qformifi web status` over trusted SSH. If you cannot verify it, or it changes unexpectedly, stop and use the [SSH manager](#local-manager). A different LAN address generates a new certificate.
4. Sign in with the **QforMiFi Web password**. Before sharing Wi-Fi, choose a password in **Tools → Backup & security → Change password**. Use 1–128 UTF-8 bytes without control characters. Single digits, spaces and non-English text are allowed. You can bookmark the page or use **Add to Home Screen** in Safari or Chrome if available. Save only the address. The interface works in English and Chinese, follows the system theme and loads directly from the hotspot.

<p><img src="https://raw.githubusercontent.com/PVQQ/QforMiFi/87d7d3d33e5e6b623361b25268225cd55b17dc98/docs/screens/phone-en.png" width="26%" alt="Phone dashboard with server status, data usage and recent devices"> <img src="https://raw.githubusercontent.com/PVQQ/QforMiFi/87d7d3d33e5e6b623361b25268225cd55b17dc98/docs/screens/desktop-en.png" width="71%" alt="The same hotspot dashboard at desktop width"></p>

*Earlier Chrome previews with simulated data. The current Overview shows the saved server name and full address with port immediately.*

**Saved links.** Anyone who can sign in can read a server’s credentials. Change the default management password before sharing Wi-Fi. HTTP sends credentials in clear text. The editor fetches only the selected link and clears the fields when closed. The hotspot stores a normalized link and keeps the server name separately.

**Access and recovery.** Stopping the proxy restores direct traffic and leaves management online. If LTE drops, stay on Wi-Fi even if the phone reports no internet. The page binds to the selected private IPv4 LAN and accepts peers on its subnet. Guests sharing that bridge and subnet may also reach the sign-in screen. Isolate guests in the firmware or turn the manager off. Never forward its port to the internet. If all ports are busy or the firmware cannot run the service, the proxy can still run.

| Task | What to expect |
|---|---|
| Identify the active server | Overview shows the saved name and full IP address or hostname with port. If no saved entry matches the active settings, the address remains visible with **Not in server list**. |
| Check the connection | View client memory, firewall, IPv6 fallback reason, recent LAN clients and estimated traffic. Diagnostics check local services, DNS and the server TCP port when tools are available. Export a filtered event summary without raw logs. |
| Edit a saved server | In **Servers → Edit**, the full saved link and key are visible. Paste a link or edit the address, port, cipher and password, or the VLESS UUID and REALITY settings. Choose **Save server**, then **Use** to apply. **Add server** also accepts individual fields. |
| Change servers | Save up to 12 links. A quick switch does not save a new link. The same client can switch without downloading software. Switching protocols needs the other client, free space and internet access. A switch starts routing. |
| Enable failover | Select a saved server and add a different endpoint of the same protocol. With a mobile route and three consecutive failed TCP checks about a minute apart, QforMiFi tries a reachable standby. There is a five-minute cooldown. TCP timing cannot verify credentials, UDP or throughput. |
| Edit routing | Add or remove Spotify, YouTube, Netflix, Disney+, Google or ChatGPT domains, then review and save. All-proxy and all-direct modes preserve the saved lists as comments. Local traffic and IPv6 policy still apply. Use Stop to bypass the client. |
| Use the GFW blacklist | In **Routing → GFW blacklist**, choose **Download list**, then **Save rules**. Use **Update list** to refresh it manually. |
| Back up and restore | Store the encrypted `.qfm` file and its separate password safely. Use 12–128 UTF-8 bytes for the backup password. A restore replaces the active link, saved servers, failover preference, default route, IPv6 policy and both lists. DNS, Web login, traffic totals and startup settings stay local. Cross-protocol restores need a download. A stopped proxy stays stopped. |
| Update | Save or discard drafts first. The hotspot downloads the stable release and starts routing. Accepted tasks continue if Wi-Fi drops. Reopen the page and check status and version before retrying. A manager restart clears job history and requires another sign-in. |

- **Privacy.** Five failed logins pause authentication for one minute. Up to four sessions are supported. Sessions expire after 15 minutes without requests or eight hours in total. Sign out on shared phones. Changing the password invalidates sessions. If you lose it, run `/data/qformifi/qformifi web reset` from an authorized shell. This cannot recover a forgotten backup password.
- **Readings.** Usage counts both directions on the detected cellular interface from the first sample, using the hotspot’s calendar day and month. Totals are saved about hourly and at day changes. Reboots can lose recent traffic. Use your carrier for billing. ARP and DHCP show recent devices, including some that may have left. Disabling the Web service also stops background sampling and failover.
- **If recovery fails**, keep the hotspot powered. Check `/run/qformifi/snapshot.*/old`, `/run/qformifi.*/old` and `/data/qformifi/.rules.*` over trusted SSH. These private copies may contain credentials. A reboot clears RAM backups.

## Local manager

**Desktop SSH fallback.** If the hotspot’s Web service is unavailable or turned off, this mode still supports status, service controls, routing, single-link switches and updates.

Use the [verified release archive](#offline-installation-and-rollback) matching the installed version. On a Mac or Linux computer with Python 3.9+ and OpenSSH, enter the extracted directory, connect to the main Wi-Fi and run

```sh
python3 manage.py --model t10
```

Replace `t10` with your model. To specify the SSH gateway instead, use `python3 manage.py --host 192.168.0.1`. Authenticate in the terminal. Open the private URL it prints in a browser on **this computer**. Keep the terminal open and the URL private. The manager listens only on `127.0.0.1`, reuses one root SSH session and loads no external assets. This fallback works independently of the embedded Web service.

- **Status** shows the model, client, firewall, IPv6 result and memory. Click Refresh for a new reading. The saved name and full address with port appear immediately. The status API omits saved credentials.
- **Routing rules** accepts up to 32 KiB per UTF-8 list. Saving checks the files and restarts a running service. A stopped service stays stopped. If another editor saved first, copy your draft elsewhere before discarding it and reloading. Larger lists can be edited over SSH.
- **Switch server** accepts a single private link and starts the selected client. **Update** downloads the latest stable release on the hotspot and starts it. After a version change, reopen the manager from the matching release. Save or discard edits before using these controls.
- Wait for changes to finish, then press Ctrl+C in the terminal to close the manager. The proxy continues running. After a disconnect, check status before retrying. If recovery fails, keep the device powered and check `/run/qformifi.*/old` or `/data/qformifi/.rules.*` privately over SSH. Backups may contain credentials.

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

Edit `/data/qformifi/settings.conf` on the hotspot. Keep the single quotes. This file is read by a root shell, so keep it private and only use settings you trust. Back up this file and the two lists before upgrades.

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

Run `/data/qformifi/qformifi check`, then `/data/qformifi/qformifi restart`. Reconnect clients to clear old connections. Avoid overlapping entries. Sites sharing a CDN address may follow the same rule.

Both clients use `SERVER` and `PORT`. For Shadowsocks, `METHOD` and `PASSWORD` hold the cipher and key. For Xray, `METHOD='vless'` selects the client and `PASSWORD` holds the UUID. The installer also sets `SNI`, `PUBLIC_KEY`, `SHORT_ID` and `FINGERPRINT`.

Use the hotspot DNS for domain rules. With Xray, dnsmasq forwards requests to the local TCP/UDP listener on `127.0.0.1:60054`. The client sends a UDP query to the hotspot resolver for direct names or through the proxy to `DNS` for proxied names. If UDP replies are truncated, it retries over TCP through the same path to the same resolver. It remembers routing decisions for A and AAAA answers briefly in RAM. A failed proxied lookup is never retried through the carrier.

### GFW blacklist

Shadowsocks and Xray proxy listed domains and their subdomains. Other traffic goes direct. Local exceptions and the IPv6 policy still apply. Select **Use lists** and save to restore your custom lists and previous default route.

Downloads are manual. QforMiFi uses a [fixed HTTPS source from Johnshall](https://johnshall.github.io/Shadowrocket-ADBlock-Rules-Forever/sr_top500_banlist.conf) and keeps only `DOMAIN-SUFFIX,…,Proxy` rules. It removes duplicates and redundant subdomains and skips IP ranges, keywords, external rule sets and other Shadowrocket settings. The page shows the resulting count and source build date in UTC.

Downloading keeps the current mode until you save. If the blacklist is already active, changed rules take effect immediately and may briefly interrupt connections. Failed updates roll back to the previous list. Backups omit the cache, so download the list on the destination hotspot before restoring a backup that uses this mode.

Use hotspot DNS. Private DNS or DNS over HTTPS can bypass matching, and sites sharing an IP may follow the same route. Shadowsocks adds a DNS relay on `127.0.0.1:60056` only in this mode. Xray uses its existing DNS listener.

### Automatic IPv6

**Upgrades keep your existing mode.** To opt in after upgrading, set `IPV6='auto'` in `/data/qformifi/settings.conf` and run these commands on the hotspot.

```sh
/data/qformifi/qformifi check &&
/data/qformifi/qformifi restart &&
/data/qformifi/qformifi status
```

- `IPv6 auto -> block` is the starting state. IPv4 routing continues. IPv6 needs kernel support for TPROXY and policy routing, a public IPv6 address on the LAN and an IPv6 default route. If the IPv6 listener was unavailable at startup, restart QforMiFi once the firmware is ready.
- `IPv6 auto -> proxy` means the checks passed. Both direct and proxied traffic follow your lists and `DEFAULT`. A firewall rule blocks IPv6 packets that would bypass the proxy via `FORWARD`. Failed checks return IPv6 to `block`. Successful retries restore routing automatically.

When prerequisites are met, about once a minute the hotspot asks Cloudflare at `[2606:4700:4700::1111]:53` for the A record of `one.one.one.one` over TCP and UDP. It checks the direct path first, then a temporary tunnel using the selected engine on `127.0.0.1:60055` through your configured server. The probe sends no client domain names. A network that blocks these queries can keep IPv6 in `block` even if other IPv6 sites work. Choose a fixed mode to disable probing.

Clients still use the hotspot's IPv4 DNS service for A and AAAA records. The firewall rejects ordinary client DNS over IPv6 on port 53.

## Commands on the hotspot

Prefix each command with `/data/qformifi/qformifi`.

| Command | Result |
|---|---|
| `version` / `status` | Print the version or inspect the service, memory, firewall and recent messages. |
| `check` | Check settings, lists, tools, routing and kernel support. |
| `web status` / `web reset` | Show the address and fingerprint, or reset the Web password to `admin` and start the manager. |
| `web http` / `web https` | Switch the LAN dashboard protocol. Only one listener runs at a time. |
| `web off` / `web on` | Disable or enable the manager independently. Upgrades and reboots keep the preference. |
| `nodes list` | Show names, IDs, protocols, selection and failover preference without saved links. |
| `log` | Show available boot and runtime logs. |
| `restart` | Apply changes. |
| `stop` / `start` | Go direct until the next start or reboot, or resume routing now. |
| `gfw-update` | Download or refresh the GFW blacklist without switching routing modes. |
| `update` | Download and verify the latest stable release. Keep the model, settings and lists. |
| `uninstall` | Stop routing and Web management and disable startup. Files and credentials remain on disk. |
| `purge` | Type `DELETE` to remove the whole /data/qformifi directory, including settings and custom files. |

A failed update attempts to restore the previous files, service and startup state. If only startup registration fails (exit 3), the new version stays running. Free space on `/` and repeat the installation before rebooting.

## Offline installation and rollback

If you only need one protocol, choose [QforMiFi-ss.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi-ss.tar.gz) or [QforMiFi-xray.tar.gz](https://github.com/PVQQ/QforMiFi/releases/download/v1.4.3/QforMiFi-xray.tar.gz). Replace the filename in both the verification and extraction commands. Each includes the Web manager. Online installations with a known protocol and updates from v1.4.0 prefer a single-client download. The wizard uses the full archive before the protocol is known.

Before reverting to v1.3.0, save a backup and run `/data/qformifi/qformifi web off` on the hotspot. The older release has no on-device manager and cannot restore a server library.

Choose a [release](https://github.com/PVQQ/QforMiFi/releases) for your device. For v1.4.3, download `QforMiFi.tar.gz` and `SHA256SUMS` to a clean directory. On macOS replace `sha256sum` with `shasum -a 256`.

```sh
awk '$2 == "QforMiFi.tar.gz"' SHA256SUMS | sha256sum -c - &&
tar -xzf QforMiFi.tar.gz &&
cd QforMiFi-v1.4.3
```

Run the wizard or manual steps above. To reinstall a known good build with the same layout, verify its own archive and use its installer. Keep private copies of the settings and lists. A checksum detects damaged downloads but cannot independently authenticate the publisher.

## Troubleshooting

- **Some sites go direct.** Clients need to use the hotspot DNS for domain rules. Private DNS or browser DNS over HTTPS leaves only IP rules and DEFAULT. After the client restarts, a cached domain can go direct for about a minute. Reconnect to refresh it.
- **No connection.** Try `status`, `log` and `check`. If the server fails, proxied sites fail. If the selected client fails, even direct TCP and UDP can stall until the supervisor restarts it, normally within five seconds. The local admin page and SSH remain available. Run `stop` for direct access.
- **Table 233 in use.** Inspect `ip rule`, `ip -6 rule` and both routing tables. Resolve the conflict with the other service before installing. Do not flush a shared table.
- **Download or checksum error.** Retry from a computer or use the verified offline package. Never skip verification to fix a download error.
- **Direct traffic during recovery.** Traffic can go direct during boot, a firmware firewall reset or update rollback. It can stay direct if startup fails. QforMiFi handles client TCP and UDP only. Private IPv4 ranges, ping and protocols such as IPsec bypass the proxy. Even direct public TCP and UDP pass through the selected client, so CPU speed limits throughput.

## Build and tests

From the repository root on Linux, `sh build.sh` rebuilds the compressed ARM Shadowsocks client from the pinned upstream release. To rebuild the IPv6 probe from `tools/probe6.c`, run `sh tools/build-probe6.sh` on Ubuntu 24.04 with `gcc-arm-linux-gnueabihf`, `make`, `curl`, `sha256sum`, `tar` and `gzip`. It verifies musl 1.2.6, builds it statically and writes `build/probe6.gz`. No compiler is needed on the hotspot.

Build the manager and Xray before packaging. Use the cross-compiler above plus Go 1.27.4, Git, bzip2 and Python 3. The manager build verifies Mbed TLS 3.6.8 and embeds the interface in the static ARMv7 binary.

```sh
sh tools/build-web.sh
sh tools/build-xray.sh
sh package.sh
```

The build script fetches the pinned [Xray-core v26.12.22 source](https://github.com/XTLS/Xray-core/tree/cb0b20ee851d7fd68a903756b0c6ae3cd6486349), tests this project's client in `xray/` and builds ARMv7 and x86-64 binaries. The release archive in `build/release` contains both compressed ARM clients. Use the release archive for offline installs.

With native GCC installed, run `sh tools/build-web.sh native` and `python3 tests/https.py --browser` to exercise real HTTP and HTTPS. Browser tests need Playwright and Chrome. Check the individual services with `sh tests/nodes.sh`, `sh tests/snapshot.sh`, `sh tests/insights.sh` and `sh tests/web-service.sh`.

After the native build, run `sh tests/gfw-update.sh`, `python3 tests/gfw-dns.py` and `python3 tests/gfw-tls.py` to check updates, rollback, DNS routing and certificate validation. For a local memory test on Linux, pass `--feed sr_top500_banlist.conf` to the TLS test. It replays the file over loopback and excludes client restarts.

Run `sh tests/unit.sh`, `sh tests/wizard.sh`, `sh tests/panel.sh`, `python3 tests/manager.py` and `python3 tests/hardware.py` without root. `python3 tests/browser.py` uses Playwright and Chrome with a simulated hotspot. Run `tests/network.sh` and `tests/xray-network.sh` only in separate disposable VMs. Both change networking and startup. The Shadowsocks suite also changes the root login and exercises the SSH manager.

For a release, update the version in the service, installer and release notes together. Push a matching version tag at the tested main commit, or run Release from main. A push to `main` that changes `RELEASE.md` can also request publication by using exactly `Release QforMiFi vX.Y.Z` as the entire final commit message, with the actual version substituted. Release waits for successful push tests on the same main commit.

## License

[MIT](LICENSE). Includes [shadowsocks-rust](https://github.com/shadowsocks/shadowsocks-rust) v1.25.0 and Spotify domains from [domain-list-community](https://github.com/v2fly/domain-list-community). The IPv6 probe and Web manager link against musl. The manager uses [Mbed TLS](qformifi/LICENSE.mbedtls). Xray-core is licensed under [MPL 2.0](https://github.com/XTLS/Xray-core/blob/cb0b20ee851d7fd68a903756b0c6ae3cd6486349/LICENSE). The release includes `qformifi/LICENSE.Xray` and `qformifi/LICENSES.xray.gz` alongside the other upstream licenses.
