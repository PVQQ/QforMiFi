# Franklin T9 setup, recovery and other hotspots

[Installation guide](../README.md) · [中文](hotspots.zh-CN.md) · [Other LTE models](#lte)

Check the model label near the battery or join the hotspot and open **About** at [mobile.hotspot](http://mobile.hotspot). The steps below cover the T-Mobile **Franklin T9 (R717)**. The T10 is an RT410. Follow the prompts on your unit if a previous owner, carrier or custom firmware changed the defaults.

## First login

| What you need | Where to find it |
|---|---|
| Main Wi-Fi name and password | Wake the display. Press the power button briefly to cycle through **Wi-Fi Name** and **Password**. The password can vary by device. If hidden, look under **Settings → Wi-Fi → Basic** in an existing admin session. |
| Guest Wi-Fi password | When multiple SSIDs are enabled, look for **Guest Wi-Fi** on that page. Connect to the main Wi-Fi for administration. |
| Web password | The T-Mobile R717 manual lists lowercase `admin` as the factory value. Connect to the hotspot and open [mobile.hotspot](http://mobile.hotspot) or the default gateway [192.168.0.1](http://192.168.0.1). Change it under **Settings → Device → Web Interface** after first login. |
| SIM PIN or PUK | Contact your SIM provider. Three wrong PIN entries require a PUK. Ask the carrier if a reset requests an SPC. |
| SSH password requested by QforT9 | Use the `root` SSH credentials you configured or received for this device. The user manual gives no universal SSH password. Stop before installation if you only have web access. |
| Shadowsocks password | This comes from your own server's `ss://` link and is separate from the hotspot login. |

**Forgot the web password?** Check whether someone changed it. To reset your own unit, leave it powered on with the battery in place. Remove the back cover, hold Reset beside the battery slot for about three seconds, release, wait for restart and read the Wi-Fi details again. This can clear custom settings. The button can be disabled. Contact the administrator first for managed devices.

## Read the version fields

Copy Model, Hardware Revision, Software Version, Firmware Version and Web App Version from **About**. A full screenshot can reveal your Wi-Fi password, phone number, IMEI, IMSI and ICCID.

| Example | What it means |
|---|---|
| `R717F21.FR.100` and `R717F21.FR.823` | Examples from different screens in the T-Mobile guide. Neither establishes the latest available build. |
| `891` (also `0891`), `1311` and `2602` | R717 software suffixes in community reports. Some owners lost cellular service after a downgrade. We have no per-build QforT9 results or universal downgrade path. |
| `R717F21.FR.2602` / `R717F21.FR.M2602` / `R717F21.FR.A2602` | One unit can show these values for software, firmware and web app respectively. Keep the letters and full prefixes when reporting. |
| `v1.0.0` | QforT9's own release number. Run `/data/qfort9/qfort9 version` on the hotspot. |

## Downgrade, restore or update

| What went wrong | First step |
|---|---|
| No internet after installing QforT9 | Run `/data/qfort9/qfort9 stop` on the hotspot, reconnect to its main Wi-Fi and test LTE directly. If service returns, check the server, lists and logs. |
| A QforT9 upgrade caused a regression | Choose the last working [release](https://github.com/PVQQ/QforT9/releases), download its three assets, [verify the files and run the bundled installer](../README.md#offline-installation-and-rollback). v1.0.0 is the first release and has no earlier stable package. |
| A hotspot setting changed | Under **Settings → Device → Backup and Restore**, use **Back Up Now** to save settings or **Choose File → Restore Now** to load a compatible backup from this unit. **Restore Factory Defaults** clears user settings without selecting a firmware version. |
| Problems after a system update | Check SIM status, plan and APN first. If direct LTE also fails, troubleshoot the cellular connection before attempting recovery. |

### Firmware rollback with vendor or carrier approval

Community posts discuss going from `2602` to `1311` or `891`. T-Mobile documents local uploads and online updates without promising these downgrades. The numbers do not describe a required flashing sequence.

1. Match **About** to the product label. Ask [Franklin support](https://www.franklinwireless.com/support/) or your carrier whether the hardware revision and carrier build can run the target version. Stop unless they confirm the path and supply a matching recovery package.
2. Save a device backup to a computer. Separately back up `settings.conf`, `proxy.txt` and `direct.txt` from `/data/qfort9/` and note the APN. Protect the backups because they contain credentials.
3. Connect stable power. If support directs you to use the web uploader, verify the supplied file and checksum. Open **Settings → Device → Software Update → Choose File**, select the firmware, review it and click **Upload Software**. Never upload the QforT9 `.tar.gz` as firmware. Stop and contact support if the menu is absent or validation fails.
4. Leave power connected through reboot. Reconnect, verify the actual versions under **About**, test web administration and direct LTE, then check existing SSH access and QforT9. Only restore settings confirmed compatible with the system now running.

**Check for New Software** may install a newer build. The hotspot can also check for updates at startup and apply them at shutdown or while left on external power. QforT9's `update` command only changes the application.

<a id="lte"></a>

## Other LTE models

| Device | Current path |
|---|---|
| Franklin T9 (R717) | QforT9's target. Requires existing root SSH access. Results depend on firmware. |
| GL.iNet [Mudi / Mudi V2](https://docs.gl-inet.com/router/en/4/user_guide/gl-e750/) (GL-E750 / GL-E750V2), [Puli](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe300/) (GL-XE300) | Portable 4G options. Use [QLite](https://github.com/PVQQ/QLite) for MIPS after checking nftables support and free space. |
| GL.iNet [Spitz Plus](https://docs.gl-inet.com/router/en/4/user_guide/gl-x2000/) (GL-X2000), [Puli AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-xe3000/) (GL-XE3000), [Spitz AX](https://docs.gl-inet.com/router/en/4/user_guide/gl-x3000/) (GL-X3000), [Mudi 7](https://docs.gl-inet.com/router/en/4/user_guide/gl-e5800/) (GL-E5800) | Listed by QLite for ARM64. Run its [installer check](https://github.com/PVQQ/QLite/blob/main/docs/install.md#检查兼容性) with `--check` first. |
| [Franklin T10](https://missiontelecom.org/wp-content/uploads/2026/04/Franklin-T10-4G-LTE-Mobile-Hotspot-Spec-Sheet.pdf) (RT410), [Alcatel LINKZONE 2](https://us.alcatelmobile.com/alcatel-linkzone-2/) | Priority candidates for evaluation. Use as upstream hotspots today. Neither has been validated for direct QforT9 installation. |

**Check the model separately.** The T10 and LINKZONE 2 also use the MDM9207 family. The v1.0.0 installer uses `MDM9207` as a hint that it is running on a hotspot. That cannot confirm the model. Do not run the T9 installer on these candidates or exchange firmware between models.

**No SSH on the hotspot?** Keep its stock firmware. Leave a QLite-compatible router in router mode and select the hotspot Wi-Fi under **Internet → Repeater** as the [WISP uplink](https://docs.gl-inet.com/router/en/4/interface_guide/internet_repeater/). Give the two LANs different subnets. Test ordinary access first, then configure QLite on the downstream router. Only clients joining that router use its rules. Review QLite's routing defaults because they differ from QforT9's.

### Evaluate another model

If you already have authorized shell access, review the [read-only check](../tools/hotspot-check.sh). From the root of a copy of this repository, send it to the hotspot over your existing SSH connection. Replace `my-hotspot` with the SSH host you configured.

```sh
ssh my-hotspot 'sh -s' < tools/hotspot-check.sh
```

The script reports the kernel architecture family, presence of `bridge0` and the startup directory, space and RAM figures, and missing commands. It installs nothing, changes no rules, reads no passwords and uploads no results. `missing_tools=none` only confirms command availability. It can run without root and reports unavailable figures as `unknown`.

For a compatibility report, share the model, hardware revision, carrier, full software version and the short results above. Native support still requires testing the ARM program, TCP/UDP, DNS, IPv6, TPROXY, policy routing, LTE reconnects, reboot, uninstall and rollback. Keep full About screens, settings, backups, raw logs and `ss://` links private.

## Sources

- [T-Mobile T9 user guide](https://www.t-mobile.com/support/public-files/images/t-mobile/franklin-t9-t-mobile-hotspot/manual/Franklin%20T9%20Mobile%20Hotspot%20User%20Guide.pdf) (printed pages 10–12, 28–30, 38 and 42) and [Franklin's manual page](https://helpdesk.franklinaccess.com/support/solutions/articles/68000025758-t9-mobile-hotspot-user-manual).
- Community examples of [version fields](https://www.reddit.com/r/tmobile/comments/v81r8h/) and [lost service after rollback](https://www.reddit.com/r/Calyx/comments/sqs5pp/) for identification and risk context.
- [QLite v0.5.0 model list](https://github.com/PVQQ/QLite/blob/v0.5.0/README.md) and [installer checks](https://github.com/PVQQ/QLite/blob/v0.5.0/install.sh).
