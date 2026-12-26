# QforMiFi device checks, versions and recovery

[Installation](../README.md) · [Wi-Fi, web passwords and reset](access.md) · [Other LTE routers](#lte) · [简体中文](hotspots.zh-CN.md)

## Choose a device

**All six QforMiFi v1.2.0 profiles are simulation targets.** Hardware and firmware still need testing. Check the label and original carrier. Several products use MDM9207, and RT410 alone cannot distinguish T10 from A10. Select a model value for sign-in, reset and carrier unlock instructions.

| Hotspot | Model | Original carrier | `MIFI_MODEL` |
|---|---|---|---|
| Franklin T9 | R717 | T-Mobile | [`t9`](access.md#t9) |
| [Franklin T10](https://missiontelecom.org/wp-content/uploads/2026/04/Franklin-T10-4G-LTE-Mobile-Hotspot-Spec-Sheet.pdf) | RT410 | T-Mobile | [`t10`](access.md#t10) |
| Franklin A10 | RT410 | AT&T | [`a10`](access.md#a10) |
| [Alcatel LINKZONE 2](https://us.alcatelmobile.com/alcatel-linkzone-2/) | MW43TM | T-Mobile | [`linkzone2`](access.md#linkzone2) |
| T-Mobile Hotspot | TMOHS1 | T-Mobile | [`tmohs1`](access.md#tmohs1) |
| AT&T Turbo Hotspot 2 | CT2MHS01 | AT&T | [`turbo2`](access.md#turbo2) |

For **T9** owners, [mobile.hotspot](http://mobile.hotspot) or [192.168.0.1](http://192.168.0.1) opens the local dashboard on the main Wi-Fi. **Settings → Wi-Fi → Basic** shows the main and optional guest network details. Change the web password under **Settings → Device → Web Interface**. Ask the carrier about SIM PIN, PUK or SPC prompts.

## Check the hotspot before installing

For a **[read-only report](../tools/hotspot-check.sh)**, run this from the repository or unpacked release on your computer. Replace `my-hotspot` with your authorized SSH destination.

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh
```

The script runs without root and reports architecture, storage, RAM, startup directory, missing tools and whether `bridge0`, `br0`, `br-lan`, `wlan0` and `ap0` exist. It reads no passwords, changes no rules and uploads nothing. Unavailable figures show as `unknown`. Even with `missing_tools=none`, the kernel may lack features.

The **installer test** requires authorized root access. Connect to the main Wi-Fi and open a verified v1.2.0 package. Replace the T10 example with your model and SSH address.

```sh
MIFI_MODEL=t10 MIFI_HOST=192.168.0.1 MIFI_ENGINE=xray sh install.sh --check
```

Choose `MIFI_ENGINE=xray` for VLESS + REALITY + Vision or `MIFI_ENGINE=ss` for Shadowsocks. On the hotspot itself, use `MIFI_MODEL=t10 MIFI_ENGINE=xray sh install.sh --local --check` for example. This checks available space, runs the selected program, checks for an IPv4 UDP port 53 listener on the LAN and tests TPROXY in temporary firewall chains. When the service is stopped it also tests policy routing. It skips installation and needs no server link. Test DNS resolution, LTE and server connectivity separately.

- Set `MIFI_LAN=br0` only if `br0` holds the main Wi-Fi gateway address. Avoid guest networks and the LTE uplink.
- Without writable SysV startup, set `MIFI_BOOT=manual`. Installation starts the service and disables previous QforMiFi autostart. Run `/data/qfort9/qformifi start` after each reboot.
- Check the reported model and LAN. Keep the same device and network options for installation. The [server link](../README.md#server-links) selects the installed client. Only one client is kept in `/data/qfort9`. If Xray needs more space than you have, stay with Shadowsocks.

## Check IPv6 after installation

All six models default to `IPV6='auto'` on a fresh v1.2.0 install. Both clients use the same IPv6 checks. Upgrading keeps your existing mode. Follow the [automatic IPv6 guide](../README.md#automatic-ipv6) to switch.

Run `/data/qfort9/qformifi status` on the hotspot. `IPv6 auto -> proxy` means both IPv6 paths passed. With `IPv6 auto -> block`, IPv4 stays available. If the mode stays at `block`, check the public IPv6 address on the main LAN, the carrier's IPv6 default route and kernel support. Both the hotspot and server must be able to reach Cloudflare over IPv6 on TCP and UDP port 53. Preflight alone only checks installation requirements.

## Identify the version

Check [the version page for your model](access.md). On a T9, record **Model**, **Hardware Revision**, **Software Version**, **Firmware Version** and **Web App Version** from **About**. A screenshot can expose your Wi-Fi password, phone number, IMEI, IMSI and ICCID.

| Value | Interpretation |
|---|---|
| `R717F21.FR.100`, `R717F21.FR.823` | Examples in T-Mobile's T9 manual. They do not establish the latest build. |
| `891` (also `0891`), `1311`, `2602` | Community shorthand for R717 software versions. Some users report losing service after a downgrade. No universal downgrade path is confirmed. |
| `R717F21.FR.2602`, `R717F21.FR.M2602`, `R717F21.FR.A2602` | Software, firmware and web app on a single T9, respectively. Keep all prefixes and letters. |
| `RT410F21.FR.1792`, `RT410F21.FR.M1792`, `RT410F21.FR.A1792` | Sample software, firmware and web app versions in the [T10 guide, p. 42](https://calyxinstitute.org/rails/active_storage/blobs/proxy/eyJfcmFpbHMiOnsiZGF0YSI6MzAxODAsInB1ciI6ImJsb2JfaWQifX0%3D--5c03911f8c081f507548f6864f4b615fd7b5cce0/franklin-t10-manual.pdf#page=42). Do not use the T10 example to choose A10 firmware. |
| `v1.2.0` | QforMiFi application version. Run `/data/qfort9/qformifi version`. The existing directory and `/data/qfort9/qfort9` command remain available. |
| `v1.0.0` | Original QforT9 for **R717 only**. Use `/data/qfort9/qfort9 version`. Its installer accepts the MDM9207 chip name as a hint for local execution. Never use that to identify a different model. |

### Examples from certification test units

These public test reports show how model, hardware and software fields can look. Test units can predate retail hardware. The examples establish neither current firmware nor a recommended flash target or QforMiFi compatibility.

| Model identifier | Hardware revision | Software version in the report |
|---|---|---|
| [RT410](https://fcc.report/FCC-ID/XHG-RT410/7650485.pdf#page=5) (shared by T10 and A10, no carrier distinction in the reported model) | `P2` | `RT41021.FR.2669` |
| [LINKZONE 2 · MW43TM](https://fcc.report/FCC-ID/2ACCJB117/4630742.pdf#page=1) | `03` | `MW43_ZZ_02.00_01` |
| [TMOHS1](https://fcc.report/FCC-ID/2APXW-TMOHS1/4988612.pdf#page=1) | `89527_1_11` | `TMOHS1_0.01.15` |
| [Turbo Hotspot 2 · CT2MHS01](https://fcc.report/FCC-ID/2APXW-CT2MHS01/4957453.pdf#page=1) | `89323_1_21` | `CT2MHS01_0.01.41` |

<a id="r717"></a>

### T9 firmware history and rollback risks

**T-Mobile Franklin T9 (R717) only.** These records describe individual devices at the time of publication. QforMiFi does not require a particular T9 firmware release or flash firmware during installation.

| Date and source | Observation | Practical limit |
|---|---|---|
| September 19, 2020, Chris B’s R717 research at Server Network Tech | The author recorded `R717F21.FR.891` on a Test Drive unit and discussed system access and unofficial carrier codes. | These are separate permissions. Early observations do not establish how later firmware or other models behave. |
| 2021 update to the same article | The author reported tighter access controls on `2602` and no known rollback path at that time. | Check your current build and authorized access before planning an install. |
| 2022, [Calyx community report](https://www.reddit.com/r/Calyx/comments/sqs5pp/) | Users reported loss of cellular service after a rollback, even after resetting. | Web access alone cannot confirm registration on the mobile network. |
| November 9, 2022, PhilTel, *Firmware Downgrade a Franklin T9 Hotspot* | The author documented a `2602` to `1311` rollback on one device. | This does not establish a recommended version or compatibility with other hardware revisions or carrier builds. |

If LTE and authorized shell access work, [check your existing system](#check-the-hotspot-before-installing). To change SIMs, [check the network lock](access.md#franklin). For a regression after updating QforMiFi, roll back the application first. None of these tasks requires a firmware downgrade as a first step.

**For the other five models**, use their own version and update menus. [T10](access.md#t10) and [A10](access.md#a10) share the RT410 label and their guides can show the same example. Never select firmware for [LINKZONE 2](access.md#linkzone2), [TMOHS1](access.md#tmohs1) or [Turbo Hotspot 2](access.md#turbo2) by an R717 revision number. The project has no hardware-verified list of rollback targets.

<a id="legacy"></a>

### Why does qfort9 still appear?

QforT9 was the original name. Run `/data/qfort9/qformifi status` to see the selected model and current status. All profiles share the following names. Keep the directories and internal scripts in place.

| Name | Reason |
|---|---|
| `/data/qfort9`, `/run/qfort9` | Upgrades and rollback look here for programs, settings and lists or runtime state. |
| `qformifi`, `qfort9`, `/etc/init.d/qfort9` | Use `qformifi` for everyday commands. It runs the original service script, retaining the legacy command, process detection and boot entry. |
| `T9_*` firewall chains | The service checks, repairs and removes these rules on every model. |
| `T9_HOST`, `QforT9.tar.gz` | Compatibility with the original variable and v1.0.0 updater. For new installs use `MIFI_HOST` and `QforMiFi.tar.gz`. |

## Recover service

Before changes, record the APN and back up the device if possible. Keep private copies of `settings.conf`, `proxy.txt` and `direct.txt` from `/data/qfort9/`.

| Symptom | What to do |
|---|---|
| No internet after installation | Run `/data/qfort9/qformifi stop`, reconnect to the main Wi-Fi and test direct LTE. Traffic now goes directly to the carrier. If LTE works, check the server, lists and logs before restarting. |
| An application update failed | Check `version` and `status` before retrying. If only boot registration failed, the new proxy can still be running. Review the startup mode before rebooting. |
| An older release worked better | Select a [release for your model](https://github.com/PVQQ/QforMiFi/releases) and follow [offline verification and installation](../README.md#offline-installation-and-rollback). Use its own archive, checksums and installer. If using Xray, first switch to a working Shadowsocks link with the v1.2.0 installer before downgrading to v1.1.x or earlier. Also change `auto` to `block` before returning to v1.1.0 or earlier. Only R717 can use v1.0.0. |
| T9 settings changed | In **Settings → Device → Backup and Restore**, use **Back Up Now** or **Choose File → Restore Now** with a compatible backup from this unit. Factory reset clears user settings and cannot select older firmware. |
| Direct LTE also fails | Check SIM status, plan and APN with the carrier before attempting system recovery. |

### T9 firmware recovery

T-Mobile documents uploads and online updates. It does not guarantee a rollback from `2602` to `1311` or `891`. Never exchange firmware across models or carriers.

1. Ask [Franklin](https://franklinaccess.com/support/) or the carrier to confirm the hardware revision, carrier build and target version. Proceed only with their matching recovery package and instructions.
2. Connect stable power and verify the file and checksum. Only if directed, use **Settings → Device → Software Update → Choose File → Upload Software**. Stop if the menu is absent or validation fails. A QforMiFi archive cannot be used as firmware.
3. Keep power connected through reboot. Recheck **About**, web access and direct LTE before checking SSH and QforMiFi. Restore only compatible backups.

**Check for New Software** can install an update. A T9 may also check at startup and apply it at shutdown or while on external power. QforMiFi's `update` command changes only the application.

<a id="lte"></a>

## Other LTE routers

| Router | Alternative |
|---|---|
| GL.iNet [Mudi / Mudi V2](https://docs.gl-inet.com/router/en/4/user_guide/gl-e750/) (GL-E750 / GL-E750V2), [Puli](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe300/) (GL-XE300) | Portable 4G options. Use [QLite](https://github.com/PVQQ/QLite) for MIPS after checking nftables support and free space. |
| GL.iNet [Spitz Plus](https://docs.gl-inet.com/router/en/4/user_guide/gl-x2000/) (GL-X2000), [Puli AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe3000/) (GL-XE3000), [Spitz AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-x3000/) (GL-X3000), [Mudi 7](https://docs.gl-inet.com/router/en/4/user_guide/gl-e5800/) (GL-E5800) | Listed by QLite for ARM64. Run its [installer check](https://github.com/PVQQ/QLite/blob/main/docs/install.md#检查兼容性) with `--check` first. |

**Only web access?** Keep the hotspot on its stock firmware. Put a QLite-compatible router in router mode, choose the hotspot under **Internet → Repeater** as the [WISP uplink](https://docs.gl-inet.com/router/en/4/interface_guide/internet_repeater/) and use different LAN subnets. Test ordinary access before configuring QLite. Its routing defaults differ from QforMiFi's. Only devices joining the downstream router use its rules.

For **compatibility reports**, include the selected client, model, hardware revision, carrier, full software version and read-only summary. List hardware checks completed for TCP/UDP, DNS, IPv6, LTE reconnect, reboot, uninstall and rollback. Keep screenshots, settings, backups, raw logs and both `ss://` and `vless://` links private.

## Sources

- [T-Mobile T9 user guide](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf) (printed pages 10–12, 28–30, 38 and 42) and [Franklin's manual page](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual).
- Community examples of [version fields](https://www.reddit.com/r/tmobile/comments/v81r8h/) and [lost service after rollback](https://www.reddit.com/r/Calyx/comments/sqs5pp/) for identification and risk context.
- [QLite v0.5.0 model list](https://github.com/PVQQ/QLite/blob/v0.5.0/README.md) and [installer checks](https://github.com/PVQQ/QLite/blob/v0.5.0/install.sh).
