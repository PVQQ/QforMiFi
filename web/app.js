'use strict'

const $ = id => document.getElementById(id)
const models = {
  t9: ['Franklin T9', 'R717'],
  t10: ['Franklin T10', 'RT410'],
  a10: ['Franklin A10', 'RT410'],
  linkzone2: ['Alcatel LINKZONE 2', 'MW43TM'],
  tmohs1: ['T-Mobile Hotspot', 'TMOHS1'],
  turbo2: ['AT&T Turbo Hotspot 2', 'CT2MHS01']
}
const words = {
  local: ['Local SSH session', '本地 SSH 管理'],
  refresh: ['Refresh', '刷新'],
  language: ['中文', 'English'],
  running: ['Running', '运行中'],
  degraded: ['Check service', '服务异常'],
  stopped: ['Stopped', '已停止'],
  start: ['Start', '启动'],
  stop: ['Stop', '停止'],
  restart: ['Restart', '重启'],
  update: ['Update', '在线更新'],
  server: ['Server', '当前节点'],
  switch: ['Switch server', '切换节点'],
  unsaved: ['Not in server list','未保存到节点列表'],
  noName: ['Name unavailable','名称暂不可用'],
  memory: ['Client memory', '客户端内存占用'],
  available: ['Free RAM', '可用内存'],
  storage: ['Free space on /data', '/data 可用空间'],
  client: ['Client', '代理客户端'],
  firewall: ['Firewall rules', '防火墙规则'],
  active: ['Active', '已生效'],
  inactive: ['Inactive', '未生效'],
  routed: ['Routing enabled', '按规则分流'],
  blocked: ['Blocked', '已阻止'],
  startup: ['Startup preference', '启动偏好'],
  manual: ['Manual', '手动启动'],
  sysv: ['Automatic', '开机自启'],
  routing: ['Routing rules', '分流规则'],
  default: ['Default route', '默认策略'],
  direct: ['Direct', '直连'],
  proxy: ['Proxy', '代理'],
  directTip: ['Only entries on the proxy list use the server.', '仅代理名单中的流量走节点。'],
  proxyTip: ['Use the server except for local traffic and the direct list.', '除本地流量和直连名单外，其他流量走节点。'],
  auto: ['Automatic', '自动检测'],
  block: ['Block', '阻止'],
  force: ['Apply IPv4 rules', '沿用 IPv4 规则'],
  autoTip: ['Apply the same rules if IPv6 checks pass. Otherwise block IPv6.', '检测通过后沿用 IPv4 规则，未通过则阻止 IPv6。'],
  blockTip: ['Block IPv6 for devices connected to this hotspot.', '阻止连接到热点的设备通过 IPv6 上网。'],
  forceTip: ['Skip checks. Both the hotspot and server must support IPv6.', '跳过检测。热点和节点都必须支持 IPv6。'],
  directList: ['Direct list', '直连名单'],
  proxyList: ['Proxy list', '代理名单'],
  format: ['One domain, IP or CIDR per line. Domains include subdomains. Use # for comments. Limit each list to 32 KiB.', '每行填写一个域名、IP 或 CIDR。域名包含子域名，注释用 # 开头。每份名单上限 32 KiB。'],
  keep: ['Keep mobile.hotspot and hotspot.webui on the direct list.', '请在直连名单中保留 mobile.hotspot 和 hotspot.webui。'],
  dirty: ['Unsaved changes', '有未保存的更改'],
  lock: ['Save or discard your edits to use service controls.', '请先保存或放弃修改，再操作服务。'],
  discard: ['Discard', '放弃修改'],
  save: ['Save rules', '保存规则'],
  cancel: ['Cancel', '取消'],
  startAsk: ['Start QforMiFi using the saved server and routing rules?', '使用已保存的节点和规则启动 QforMiFi？'],
  stopAsk: ['Connected devices will use the hotspot directly, without proxy routing.', '已连接的设备将直连上网，流量不再经过代理。'],
  restartAsk: ['Restart QforMiFi? Connections may be interrupted briefly.', '重启 QforMiFi 可能短暂中断连接。是否继续？'],
  updated: ['Update installed. Wait 20–30 seconds, reload this page and sign in again.', '更新已安装。请等待 20–30 秒，重新加载本页并登录。'],
  updateFailed: ['Update failed. Check the network, device clock, certificates and free space.', '更新失败，请检查网络、设备时间、证书和可用空间。'],
  updateAsk: ['Install the latest stable release and start QforMiFi? This may take several minutes and interrupt connections.', '安装最新稳定版并启动 QforMiFi？可能需要几分钟，期间连接可能中断。'],
  switchAsk: ['Replace the saved server and start QforMiFi. Both lists are kept. Switching clients may take several minutes.', '替换已保存的节点并启动 QforMiFi。两份名单保留。更换客户端可能需要几分钟。'],
  quickAsk: ['Start routing with this link without adding it to Servers. Both lists are kept. For failover, add and use a saved server.', '使用此链接启动服务，保留分流名单，不加入节点列表。要使用自动故障切换，请在“节点”中添加并启用。'],
  discardAsk: ['Reload rules from the hotspot? You will lose your unsaved changes.', '重新读取热点规则？未保存的修改将丢失。'],
  saveAsk: ['Apply the new rules and restart QforMiFi? Connections may be interrupted briefly.', '应用新规则并重启 QforMiFi？连接可能短暂中断。'],
  saveStopped: ['Save the new rules for the next start? QforMiFi will stay stopped.', '保存新规则供下次启动使用？服务将保持停止。'],
  link: ['Private server link', '私密节点链接'],
  linkError: ['Paste one ss:// or vless:// link of up to 8 KiB.', '请粘贴单条 ss:// 或 vless:// 链接，最大 8 KiB。'],
  linkTip: ['Links and keys are visible. Use trusted Wi-Fi.','链接和密钥明文显示，请仅在可信 Wi-Fi 下使用。'],
  ss: ['Suggested client · Shadowsocks', '建议客户端 · Shadowsocks'],
  xray: ['Suggested client · Xray', '建议客户端 · Xray'],
  low: ['Limited resources. Check free space and memory before switching.', '设备资源紧张。请先确认可用空间和内存。'],
  reading: ['Reading hotspot settings…', '正在读取热点设置…'],
  waiting: ['Applying changes. Keep this page open…', '正在应用更改，请保持此页面打开…'],
  done: ['Changes applied.', '更改已生效。'],
  saved: ['Rules saved.', '规则已保存。'],
  reloaded: ['Rules reloaded.', '已重新读取规则。'],
  large: ['A list exceeds 32 KiB. Shorten the highlighted list.', '名单超过 32 KiB，请缩短标出的名单。'],
  token: ['Open the full URL printed by the local manager, including the part after #.', '请打开本地管理程序输出的完整网址，包括 # 后的内容。'],
  busy: ['Another operation is in progress. Refresh when it finishes.', '另一项操作正在进行。请等待完成后刷新。'],
  ssh: ['Check the local manager and SSH connection, then refresh.', '请检查本地管理程序和 SSH 连接，然后刷新。'],
  invalid: ['The hotspot rejected these settings. Check the link or list format.', '设置无效，请检查节点链接或名单格式。'],
  conflict: ['Rules changed on the hotspot. Copy your edits before choosing Discard to reload.', '热点上的规则有变动。请先复制你的修改，再点“放弃修改”重新读取。'],
  failed: ['Operation failed. Refresh to check the current service status and available space.', '操作失败，请刷新确认实际服务状态和可用空间。'],
  boot: ['The service was updated and started, but automatic startup failed to register. Refresh to check the status. Check free space on the root partition and reinstall before rebooting.', '服务已更新并启动，但开机自启注册失败。请刷新确认状态，检查根分区可用空间，并在重启设备前重新安装。'],
  timeout: ['Request timed out. Refresh to check the hotspot before trying again.', '请求超时，请刷新确认热点状态后再试。'],
  recovery: ['Automatic recovery failed. Keep the hotspot powered on. Check /run/qformifi.*/old, /data/qformifi/.rules.* and /run/qformifi/snapshot.*/old over SSH. Backups contain credentials. Do not share them.', '自动恢复失败。请保持热点通电，通过 SSH 检查 /run/qformifi.*/old、/data/qformifi/.rules.* 和 /run/qformifi/snapshot.*/old。备份含私密凭据，请勿公开。'],
  version: ['Download and run the manager matching the hotspot release.', '请下载并运行与热点版本一致的管理程序。'],
  unavailable: ['Could not read the configuration. Check the installation over SSH.', '无法读取配置，请通过 SSH 检查安装情况。'],
  wifi: ['Hotspot management', '热点管理'],
  home: ['Overview','概览'], nodes: ['Servers','节点'], routes: ['Routing','分流'], tools: ['Tools','工具'],
  loginTimeout: ['Sign-in timed out. Check your Wi-Fi and try again.','登录超时，请检查热点连接后重试。'],
  signing: ['Signing in…','正在登录…'],
  signin: ['Manage this hotspot','管理这台热点'], login: ['Sign in','登录'], logout: ['Sign out','退出登录'],
  logoutAsk: ['Discard unsaved rules and sign out?','放弃未保存的规则并退出登录？'],
  httpTip: ['HTTP is unencrypted. Sign in only on trusted Wi-Fi.', 'HTTP 明文传输，请仅在可信 Wi-Fi 登录。'],
  loginTip: ['The default password is admin. Change it in Tools before sharing Wi-Fi.', '默认密码为 admin。共享 Wi-Fi 前，请在「工具」中修改。'],
  password: ['Management password','管理密码'], change: ['Change password','修改管理密码'],
  new: ['New password','新密码'], repeat: ['Confirm password','再次输入密码'],
  mismatch: ['Passwords differ.','两次输入不一致。'],
  changeAsk: ['Sign in again with the new password.','修改后请用新密码重新登录。'],
  desktopTip: ['For saved servers, diagnostics and backups, join the main Wi-Fi and open the address shown by web status.','要管理多节点、诊断网络或备份，请连接主 Wi-Fi 并打开 web status 显示的地址。'],
  auth: ['Check your password or sign in again.','请检查密码或重新登录。'],
  rate: ['Too many attempts. Try again later.','尝试次数过多，请稍后重试。'],
  offline: ['Reconnect to the main Wi-Fi and refresh.','请重新连接主 Wi-Fi 并刷新。'],
  localOut: ['Signed out locally. The session on the hotspot may remain active until it expires.','本机已退出，热点上的会话可能仍有效，稍后会过期。'],
  pending: ['An operation is still running. Refresh to check progress.','操作仍在进行中，可刷新查看进度。'],
  lastFailed: ['Last task failed.','上次任务未完成。'],
  invalidServer: ['Check the link format and make sure the server is not already saved.','请检查链接格式，以及该节点是否已保存。'],
  invalidBackup: ['Check the backup file and its password.','请检查备份文件和备份密码。'],
  changed: ['The saved servers may have changed. Refresh the list before continuing.','节点可能已更改，请刷新列表后重试。'],
  tcpFailed: ['TCP connection failed. Check the mobile connection and server.','TCP 连接失败，请检查移动网络及节点。'],
  traffic: ['Data usage','流量统计'], down: ['Download','下载'], up: ['Upload','上传'],
  today: ['Today','今日'], month: ['This month','本月'],
  clients: ['Recent devices','近期设备'],
  estimate: ['Estimates include the hotspot’s own traffic.','流量包含热点自身用量，仅供参考。'],
  none: ['No records','暂无记录'],
  nodeTip: ['Save up to 12 servers. Test measures TCP latency only.','最多保存 12 个节点。测试仅测量 TCP 延迟。'],
  unlisted: ['No saved server matches the current settings. Choose Use to apply a saved link.','当前配置未匹配任何已保存节点，点“启用”应用已保存的链接。'],
  add: ['Add server','添加节点'], name: ['Server name','节点名称'], edit: ['Edit','编辑'],
  use: ['Use','启用'], remove: ['Delete','删除'], ping: ['Test','测试'], current: ['Current','当前'],
  addAsk: ['Paste a link or fill in the fields.','粘贴链接或逐项填写。'],
  editAsk: ['Edit the link or fields. Select Use after saving to apply changes.','修改链接或下方参数。保存后点“启用”使更改生效。'],
  store: ['Save server','保存节点'],
  useAsk: ['Switch to this server and start routing? Changing engines needs internet access.','切换到此节点并启动服务？更换引擎需要联网。'],
  removeAsk: ['Delete this saved server?','删除该节点？'],
  failover: ['Automatic failover','自动故障切换'], on: ['Enabled','已开启'], off: ['Disabled','已关闭'],
  autoSwitch: ['Use a saved server first. After three failed TCP checks a minute apart, try another server of the same type.','请先启用已保存的节点。每分钟检测一次 TCP，连续三次失败后尝试其他同协议节点。'],
  enable: ['Enable failover','开启故障切换'], disable: ['Disable failover','关闭故障切换'],
  checks: ['Diagnostics','网络诊断'], checkTip: ['Check the current connection or save a redacted log.','检查当前连接或导出脱敏日志。'],
  diagnose: ['Run checks','开始诊断'], logs: ['View logs','查看日志'], export: ['Export log','导出日志'],
  ok: ['Passed','正常'], fail: ['Failed','失败'], service: ['Proxy service','代理服务'], route: ['Route','路由'],
  security: ['Backup & security','备份与安全'], backup: ['Back up','加密备份'], restore: ['Restore','恢复备份'],
  backupTip: ['Protect saved servers and rules with a separate backup password.','请用独立的备份密码保护节点和分流规则。'],
  backupAsk: ['Store the password separately. It cannot be recovered.','请单独保管密码，遗忘后无法找回。'],
  restoreAsk: ['Replace saved servers and rules with this backup?','用备份覆盖已保存的节点和分流规则？'],
  passphrase: ['Backup password','备份密码'], file: ['Backup file','备份文件'],
  changeTip: ['1–128 UTF-8 bytes.','长度为 1–128 个 UTF-8 字节。'],
  secretTip: ['12–128 UTF-8 bytes.','长度为 12–128 个 UTF-8 字节。'],
  presets: ['Tap to add or remove common domains on the proxy list. Review and save to apply.','点选可添加或移除代理名单中的常用域名，核对后保存生效。'],
  custom: ['Use lists','按名单'], allDirect: ['All direct','全局直连'], allProxy: ['All proxy','全局代理'],
  gfwMode: ['GFW blacklist','GFW 黑名单'],
  gfwTip: ['Proxy listed domains and subdomains only. Everything else goes direct.','仅名单内域名和子域名走代理，其余直连。'],
  getList: ['Download list','下载黑名单'],
  gfw: ['Update list','更新黑名单'],
  gfwAsk: ['Download domain suffixes from Johnshall? If this mode is active, connections may briefly drop.','从 Johnshall 下载域名后缀名单？若已开启黑名单模式，连接可能短暂中断。'],
  gfwMissing: ['Download the GFW list first','请先下载 GFW 黑名单'],
  domains: ['domains','个域名'],
  gfwDone: ['GFW list updated.','黑名单已更新。'],
  gfwPending: ['GFW list updated. Save rules to apply your edits.','黑名单已更新。点「保存规则」应用本次修改。'],
  gfwFailed: ['GFW list update failed. Check connectivity, time and storage.','黑名单更新失败，请检查网络、时间和存储空间。'],
  modeTip: ['Local exceptions remain. Return to Use lists to restore your rules.','本地地址仍直连。切回按名单即可恢复原规则。']
}
const hot = window.hotspot
const $all = s => document.querySelectorAll(s)
const value = k => $(k).value
const bytes = x => new TextEncoder().encode(x).length
const set = (id, text) => { $(id).textContent = text || '—' }
const fields = ['default', 'ipv6', 'direct', 'proxy']
let zh = navigator.language.startsWith('zh')
const t = key => words[key]?.[zh ? 1 : 0] || '—'
let info, rules, lastRead, action, message, failure, token, selected
let signing, sample
let dirty = false, busy = false, writing = false
let signed = !hot, tab = 'home', mode = 'custom'
let stats, nodes, checks, log, lastStats, polling, latency = {}
// Keep only the local session token across reloads. Never save a server link.
function readToken() {
  const fragment = location.hash.slice(1)
  if (fragment) history.replaceState(null, '', location.pathname)
  try {
    if (fragment) sessionStorage.setItem('token', fragment)
    return fragment || sessionStorage.getItem('token')
  } catch {
    return fragment
  }
}

async function request(name, body = {}) {
  if (hot) return hot.request(name, body, signing?.signal)
  if (!token) throw 'auth'
  const res = await fetch('/api/' + name, {
    method: 'POST', redirect: 'error', credentials: 'omit', cache: 'no-store',
    // Preserve the loopback Origin checked by the manager on same-origin POSTs.
    mode: 'same-origin', referrerPolicy: 'same-origin',
    headers: {'Content-Type': 'application/json', 'X-QforMiFi-Token': token},
    body: JSON.stringify(body)
  })
  const result = await res.json()
  if (!res.ok || result.ok !== true) throw result.error || 'failed'
  return result
}

function showStatus() {
  const active = info?.running
  const healthy = info?.client && info?.firewall
  const state = !info ? '' : !active ? 'stopped' : healthy ? 'running' : 'degraded'
  const [name, code] = models[info?.model] || ['QforMiFi', '']
  $('model').textContent = name
  $('code').textContent = [code, info?.lan].filter(Boolean).join(' · ')
  $('running').className = 'pill ' + state
  $('running').textContent = t(state)
  $('version').textContent = info?.version || ''
  $('time').textContent = lastRead?.toLocaleTimeString(zh ? 'zh-CN' : 'en-GB') || ''
  $('engine').textContent = !info ? '—' : info.engine === 'ss' ? 'Shadowsocks' : 'VLESS + REALITY + Vision'
  $('serverName').textContent = !info ? '' : info.serverName==='' ? t('unsaved') : info.serverName ?? t('noName')
  set('address',info?.server)
  for (const key of ['memory', 'available', 'storage']) {
    $(key).textContent = Number.isFinite(info?.[key]) ? info[key] + ' MiB' : '—'
  }
  $('client').textContent = !info ? '—' : t(info.client ? 'running' : 'stopped')
  $('firewall').textContent = !info ? '—' : t(info.firewall ? 'active' : 'inactive')
  $('active6').textContent = t({proxy: 'routed', block: 'blocked'}[info?.active6])
  $('boot').textContent = t(info?.boot)
  $('toggle').dataset.action = active ? 'stop' : 'start'
  $('toggle').querySelector('span').textContent = t($('toggle').dataset.action)
}

// Preset modes keep a reversible, commented copy of both lists on the device.
// Only unwrap our exact format. Hand-edited lists always remain visible.
const admin = 'mobile.hotspot\nhotspot.webui\n'
const hasGfw = () => info?.gfwCount>0 && info.gfwDate
function draft() {
  const d = Object.fromEntries(fields.map(k => [k, value(k)]))
  if (mode !== 'custom') {
    const hide = x => x.replace(/^/gm, '#|')
    d.direct = admin + hide(d.direct)
    d.proxy = '# qfm ' + (mode==='gfw'?'gfw ':'') + d.default + '\n' + hide(d.proxy)
    d.default = mode === 'allProxy' ? 'proxy' : 'direct'
  }
  return d
}
function fill(d) {
  rules = {...d}
  for (const k of fields) rules[k] = d[k].replace(/\r\n?/g,'\n')
  for (const k of fields) $(k).value = rules[k]
  mode = 'custom'
  const m = /^# qfm (gfw )?(direct|proxy)\n/.exec(rules.proxy)
  if (!m || !rules.direct.startsWith(admin)) return
  const a = rules.direct.slice(admin.length), b = rules.proxy.slice(m[0].length)
  if (a.split('\n').concat(b.split('\n')).every(x => x.startsWith('#|'))) {
    mode = m[1] ? 'gfw' : rules.default === 'direct' ? 'allDirect' : 'allProxy'
    $('default').value = m[2]
    $('direct').value = a.replace(/^#\|/gm, '')
    $('proxy').value = b.replace(/^#\|/gm, '')
  }
}
const presets = {
  // Match the bundled geosite:spotify list (qformifi/LICENSE.domain-list-community).
  Spotify:'byspotify.com lifeatspotify.com pscdn.co scdn.co spoti.fi spotify-everywhere.com spotify.com spotify.design spotify.link spotifycdn.com spotifycdn.net spotifycharts.com spotifycodes.com spotifyforbrands.com spotifyforvendors.com spotifyjobs.com tospotify.com audio-ak-spotify-com.akamaized.net audio4-ak-spotify-com.akamaized.net cdn-spotify-experiments.conductrics.com heads-ak-spotify-com.akamaized.net heads4-ak-spotify-com.akamaized.net spotify.map.fastly.net spotify.map.fastlylb.net spotify.com.edgesuite.net',
  YouTube:'youtube.com youtu.be ytimg.com googlevideo.com youtube-nocookie.com youtubei.googleapis.com',
  Netflix:'netflix.com netflix.net nflxvideo.net nflxso.net nflximg.net nflxext.com',
  'Disney+':'disneyplus.com disney-plus.net bamgrid.com dssott.com',
  ChatGPT:'chatgpt.com openai.com oaistatic.com oaiusercontent.com',
  Google:'google.com googleapis.com googleusercontent.com gstatic.com gmail.com'
}
const entry = x => x.split('#')[0].trim().toLowerCase().replace(/^\*?\./,'')
for (const [name,list] of Object.entries(presets)) {
  const b = document.createElement('button')
  b.textContent = name
  b.items = list.split(' ')
  b.onclick = () => {
    const lines = value('proxy').split('\n'), have = new Set(lines.map(entry))
    const add = b.items.filter(x => !have.has(x))
    if (add.length) {
      const old = value('proxy')
      $('proxy').value = old + (old && !old.endsWith('\n') ? '\n' : '') + add.join('\n') + '\n'
    } else {
      $('proxy').value = lines.filter(x => !b.items.includes(entry(x))).join('\n')
    }
    $('edit').oninput()
  }
  $('presets').append(b)
}
function editor() {
  const d = draft()
  dirty = !!rules && fields.some(k => d[k] !== rules[k])
  let large = false
  for (const k of ['direct','proxy']) {
    const invalid = bytes(d[k]) > 32768
    large ||= invalid
    $(k).setAttribute('aria-invalid', String(invalid))
    const entries = value(k).split('\n').map(entry).filter(Boolean)
    set(k + 'Count', rules ? String(entries.length) : '')
    if (k === 'proxy') {
      const have = new Set(entries)
      for (const b of $('presets').children) b.setAttribute('aria-pressed', b.items.every(x => have.has(x)))
    }
  }
  for (const b of $all('[data-mode]')) b.setAttribute('aria-pressed', b.dataset.mode === mode)
  $('lists').hidden = $('policy').hidden = mode !== 'custom'
  $('modeTip').hidden = mode === 'custom'
  $('gfwPanel').hidden = mode!=='gfw'
  const ready = hasGfw()
  set('gfwUpdate',t(ready?'gfw':'getList'))
  $('gfwUpdate').disabled = !info
  set('gfwInfo',ready ? info.gfwCount+' '+t('domains')+' · '+info.gfwDate+' UTC' : t('gfwMissing'))
  $('defaultTip').textContent = rules ? t(value('default') + 'Tip') : ''
  $('ipv6Tip').textContent = rules ? t((value('ipv6') === 'proxy' ? 'force' : value('ipv6')) + 'Tip') : ''
  $('dirty').hidden = !dirty
  $('tip').textContent = large ? t('large') : dirty ? t('lock') : ''
  $('edit').disabled = busy || !rules
  $('refresh').disabled = busy
  for (const b of $all('[data-action],#list button')) b.disabled = busy || !info || dirty
  if (!info?.running) $('restart').disabled = true
  $('save').disabled = busy || !info || !dirty || large || mode==='gfw' && !ready
  $('discard').disabled = busy || !dirty
  $('add').disabled ||= nodes?.nodes.length >= 12
  $('failover').disabled ||= !nodes
  for (const b of $all('nav button')) b.disabled = busy
  $('logout').disabled = busy
}
const reason = {
  'carrier probe failed':'运营商探测失败',
  'server probe failed':'节点探测失败',
  'no global LAN IPv6 or default route':'缺少公网 IPv6 或默认路由',
  'probe failed or timed out':'探测失败或超时',
  'IPv6 TPROXY unavailable':'内核不支持 IPv6 TPROXY',
  'IPv6 listener unavailable':'IPv6 监听不可用',
  'IPv6 policy routing or TPROXY unavailable':'IPv6 策略路由或 TPROXY 不可用',
  'probe unavailable':'无法启动探测',
  'TCP and UDP passed':'TCP 和 UDP 均通过',
  checking:'正在检测'
}
function el(parent, tag, text, cls='') {
  const o = document.createElement(tag)
  o.textContent = text
  o.className = cls
  parent.append(o)
  return o
}
function pair(box,k,v,c) {
  el(box,'dt',k)
  el(box,'dd',v || '—',c)
}
function data(n) {
  if (!Number.isFinite(n) || n < 0) return '—'
  const k = Math.min(4,Math.floor(Math.log2(Math.max(n,1))/10))
  return +(n / 1024**k).toFixed(k ? 1 : 0) + ' ' + ['B','KiB','MiB','GiB','TiB'][k]
}
function showStats() {
  const s = stats || {}
  for (const id of ['usage','speed','clients']) $(id).replaceChildren()
  set('live', lastStats?.toLocaleTimeString(zh?'zh-CN':'en-GB'))
  for (const [k,n,g] of [['down',s.rxRate,'↓'],['up',s.txRate,'↑']]) {
    const row = el($('speed'),'div','')
    el(row,'span',t(k))
    el(row,'b',g)
    row.append(Number.isFinite(n) ? data(n) + '/s' : '—')
  }
  for (const k of ['today','month']) pair($('usage'), t(k), data(s[k]))
  const detail = s.reason6 || info?.reason6
  if (info?.running && info.ipv6 === 'auto') pair($('usage'),'IPv6',zh && reason[detail] || detail)
  const clients = s.clients || []
  $('recent').textContent = t('clients') + (s.clients ? ' · '+clients.length : '')
  if (!clients.length) el($('clients'),'dt',t('none'))
  for (const c of clients) pair($('clients'),c.ip,[c.name,c.mac].filter(Boolean).join(' · '))
}
function showNodes() {
  const list = $('list')
  list.replaceChildren()
  for (const n of nodes?.nodes || []) {
    const row = el(list,'div','','item')
    const card = el(row,'div','')
    el(card,'strong',n.name)
    const ms = latency[n.id]
    el(card,'small',[n.active && t('current'), n.engine === 'ss' ? 'Shadowsocks' : 'VLESS', ms === -1 ? t('fail') : Number.isFinite(ms) && ms+' ms'].filter(Boolean).join(' · '),n.active?'active':'')
    for (const k of ['ping','use','edit','remove']) {
      if (n.active && ['remove','use'].includes(k)) continue
      const b = el(row,'button',t(k), k==='use'?'accent':'')
      b.onclick = () => k==='edit' ? run('node',n) : k==='ping' ? run('ping',{id:n.id}) : ask(k,n)
    }
  }
  set('failover', t(nodes?.auto?'on':'off'))
  $('unlisted').hidden = !nodes || nodes.nodes.some(n => n.active)
  $('failover').setAttribute('aria-pressed',!!nodes?.auto)
}
function showTools() {
  const box = $('checks')
  box.hidden = !checks
  box.replaceChildren()
  if (checks) {
    for (const k of ['service','firewall','route','dns','node']) {
      const name = {dns:'DNS',node:t('server')}[k] || t(k)
      pair(box,name,t(checks[k]), checks[k])
    }
    const d = checks.reason6
    pair(box,'IPv6',zh && reason[d] || d)
  }
  $('log').textContent = log || ''
  $('log').hidden = $('export').hidden = !log
}

function render() {
  document.documentElement.lang = zh ? 'zh-CN' : 'en'
  for (const b of $all('[data-t]')) b.textContent = t(b.dataset.t)
  set('local',t(hot?'wifi':'local'))
  for (const k of ['refresh','logout']) $(k).setAttribute('aria-label',t(k))
  if (hot && location.protocol==='http:') document.querySelector('[data-t="loginTip"]').textContent += ' ' + t('httpTip')
  $('logout').hidden = !hot || !signed
  $('login').hidden = signed || !hot
  const login = $('login'), submit = login.querySelector('button')
  login.setAttribute('aria-busy', !!signing)
  $('password').disabled = submit.disabled = busy
  submit.textContent = t(signing ? 'signing' : 'login')
  $('refresh').hidden = !signed
  $('desktopTip').hidden = !!hot
  $('stats').hidden = !hot
  document.querySelector('nav').hidden = !hot || !signed
  for (const b of $all('[data-tab]')) {
    const k = b.dataset.tab
    b.setAttribute('aria-current', k===tab)
    $(k).hidden = !signed || (hot ? k!==tab : !['home','routes'].includes(k))
  }
  $('notice').hidden = !message && !failure && !(dirty && tab!=='routes' && hot)
  $('notice').className = failure ? 'error' : busy ? 'pending' : ''
  $('notice').textContent = [signing ? 'signing' : message,failure].filter(Boolean).map(t).join(' ') || t('lock')
  showStatus()
  if (hot) { showStats(); showNodes(); showTools() }
  editor()
}
function wipe() {
  sample?.abort()
  sample = polling = null
  signed = dirty = false
  tab = 'home'
  info = nodes = stats = rules = checks = log = lastRead = lastStats = null
  message = null
  latency = {}
  for (const k of fields) $(k).value = ''
  clearSecret()
}
function download(file,name) {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(file)
  a.download = 'QforMiFi-' + name
  a.click()
  setTimeout(() => URL.revokeObjectURL(a.href),30000)
}
function error(err,name) {
  const code = typeof err === 'string' && Object.hasOwn(words,err) ? err : 'offline'
  if (code==='invalid' && name==='put') return 'invalidServer'
  if (code==='invalid' && name==='restore') return 'invalidBackup'
  if (code==='conflict' && ['node','ping','put','use','remove'].includes(name)) return 'changed'
  if (code==='failed' && name==='update') return 'updateFailed'
  if (name==='gfw' && ['invalid','failed'].includes(code)) return 'gfwFailed'
  if (code==='failed' && name==='ping') return 'tcpFailed'
  return !hot ? ({auth:'token',offline:'ssh'}[code] || code) : code
}
async function readings(signal=signing?.signal) {
  const session = info, result = await hot.request('stats',{},signal)
  if (!signed || info!==session) return
  stats = result
  lastStats = new Date()
}
async function run(name, payload) {
  if (busy) return
  busy = true
  writing = !['refresh','discard','login','logs','diagnose','ping','node'].includes(name)
  message = writing ? 'waiting' : 'reading'
  failure = null
  if (name==='diagnose' || tab!=='tools' || name==='restore') checks = null
  if (name==='logs' || tab!=='tools' || name==='restore') log = null
  if (name==='refresh') latency = {}
  if (name==='logout') wipe()
  let timer, link
  if (name==='login') {
    signing = new AbortController()
    timer = setTimeout(() => signing.abort(),30000)
  }
  render()
  try {
    if (polling) await polling
    if (!['refresh','discard'].includes(name)) {
      const result = await request(name,payload)
      message = writing ? 'done' : null
      if (name==='node') { link=result; return }
      if (name==='put') clearSecret()
      if (hot && name==='update') { message='updated'; return }
      if (name === 'login') signed = true
      if (name === 'logout' || name === 'password') return wipe()
      if (name === 'backup') {
        download(result.file,'backup.qfm')
        return
      }
      if (name === 'ping') { latency[payload.id] = result.ms; return }
      if (name === 'logs') { log = result.text || t('none'); return }
      if (name === 'diagnose') { checks = result; return }
      if (name === 'save') { rules = null; message = 'saved' }
      if (name==='gfw') message=dirty?'gfwPending':'gfwDone'
      if (name === 'restore') rules = null
      latency = {}
    }
    let job
    if (hot && ['refresh','login'].includes(name)) {
      job = await request('job')
      if (job.state==='running') {
        signed = true
        info = lastRead = stats = lastStats = null
        message = 'pending'
        return
      }
      if (job.state==='failed') failure = error(job.error || 'failed',job.action)
    }
    info = await request('status')
    signed = true
    lastRead = new Date()
    if (hot && tab==='home') {
      // A missing traffic sample does not invalidate the server we just read.
      try { await readings() } catch (err) {
        if (err==='auth') throw err
        stats = lastStats = null
      }
    }
    if (hot && tab==='nodes') nodes = await request('nodes')
    if ((!hot || tab==='routes') && (!dirty || name==='discard' || name==='save')) {
      fill(await request('rules'))
    } else if (tab==='routes' && job?.state==='done' && job.action==='save') {
      // Recover a lost response only when the complete draft is already live.
      const d = draft(), live = await request('rules')
      if (fields.every(k => live[k]===d[k])) fill(live)
    }
    if (!writing) message = failure ? 'lastFailed' : name === 'discard' ? 'reloaded' : null
  } catch (err) {
    if (message==='waiting' || message==='reading') message=null
    failure = signing?.signal.aborted ? (signed?'timeout':'loginTimeout') : error(err,name)
    if (name==='put' && $('confirm').open && failure!=='auth') {
      set('issue',t(failure))
      $('issue').hidden=false
      failure=null
      return
    }
    if (name==='logout') {
      failure = err==='auth' ? null : 'localOut'
      return wipe()
    }
    if (hot && failure==='auth') {
      if (!signed && name==='refresh') failure = null
      wipe()
    } else if (failure==='tcpFailed') latency[payload.id] = -1
    else if (!['invalid','invalidServer','invalidBackup','conflict','busy','rate','gfwFailed','gfwMissing'].includes(failure)) {
      info = lastRead = stats = lastStats = null
      if (!dirty || !rules) {
        rules = null
        for (const k of fields) $(k).value = ''
      }
    }
  } finally {
    if (name==='login') {
      clearTimeout(timer)
      signing = null
      $('password').value = ''
    }
    if (name==='put') {
      $('confirm').inert=false
      set('proceed',t('store'))
    }
    busy = writing = false
    render()
    if (link && signed && tab==='nodes') ask('edit',payload,link)
    if (name==='login' && !signed) $('password').focus()
  }
}

// Limit live sampling to a minute of visible use so it cannot keep an idle
// session authenticated indefinitely. Navigation and writes share the API.
if (hot) setInterval(() => {
  if (document.hidden || tab!=='home' || busy || polling || !info ||
      $('confirm').open || Date.now() - lastRead > 60000) return
  const current = sample = new AbortController()
  polling = readings(current.signal).then(showStats).catch(err => {
    if (!signed || current!==sample) return
    stats = lastStats = null
    if (err==='auth') { wipe(); render() }
    else showStats()
  }).finally(() => { if (current===sample) sample=polling=null })
},5000)

// Read a saved canonical link or a pasted URI. Never rewrite the pasted
// value until a field changes. The installer validates every saved link.
function readLink() {
  const box=$('params'), link=value('link').trim()
  box.replaceChildren()
  let host='', port='', key='', method, q
  const decode=s=>new TextDecoder('utf-8',{fatal:true}).decode(Uint8Array.from(
    atob(s.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0)))
  if (link) try {
    if (bytes(link)>8192) return
    let uri=link.split('#')[0], v=uri.startsWith('vless://')
    if (!v) {
      if (!uri.startsWith('ss://')) return
      const [raw,opts='']=uri.slice(5).split('?')
      // Match install.sh: allow passive metadata but never strip an active plugin or transport.
      if (opts.split('&').some(o=>/^(v2ray-)?plugin=./.test(o) ||
          /^(type|security|headerType)=./.test(o) && !/=(tcp|raw|none)$/.test(o))) return
      let s=raw.replace(/\/$/,'')
      if (!s.includes('@')) s=decode(decodeURIComponent(s))
      const i=s.lastIndexOf('@')
      if (i<0) return
      let user=uri.includes('@')?decodeURIComponent(s.slice(0,i)):s.slice(0,i)
      if (!user.includes(':')) user=decode(user)
      const j=user.indexOf(':')
      if (j<1) return
      method=user.slice(0,j).toLowerCase().replace(/^chacha20-poly1305$/,'chacha20-ietf-poly1305')
      key=user.slice(j+1)
      uri='ss://'+s.slice(i+1)
    }
    const u=new URL(uri)
    host=u.hostname.replace(/^\[|\]$/g,'')
    port=u.port
    if (!host || !port || !key && !v) return
    if (v) {
      q=u.searchParams
      const keys=[...q.keys()]
      if (new Set(keys).size!==keys.length || keys.some(k=>!['type','security','encryption','flow','sni','fp','pbk','sid','spx','headerType'].includes(k)) ||
          !/^(tcp|raw)?$/.test(q.get('type')||'') || ['encryption','headerType'].some(k=>q.get(k) && q.get(k)!=='none') ||
          !/^\/?$/.test(q.get('spx')||'')) return
      key=decodeURIComponent(u.username)
      if (!key || q.get('security')!=='reality' || q.get('flow')!=='xtls-rprx-vision') return
    }
  } catch { return }
  function field(id,label,cn,val,options) {
    const l=el(box,'label',zh?cn:label)
    const input=el(l,options?'select':'input','')
    input.id=id
    input.autocomplete='off'
    input.autocapitalize='off'
    if (options) for (const item of options.split(' ')) el(input,'option',item)
    if (val!=null) input.value=val
    return input
  }
  field('protocol','Protocol','协议',q?'VLESS':'Shadowsocks','Shadowsocks VLESS')
  field('host','IP or hostname','IP 或域名',host)
  field('port','Port','端口',port).inputMode='numeric'
  field('method','Cipher','加密方式',method,'chacha20-ietf-poly1305 aes-128-gcm aes-256-gcm 2022-blake3-aes-128-gcm 2022-blake3-aes-256-gcm 2022-blake3-chacha20-poly1305')
  field('key','Password / key','密码 / 密钥',q?'':key)
  field('uuid','UUID','UUID',q?key:'')
  field('sni','SNI','SNI',q?.get('sni'))
  field('pbk','REALITY public key','REALITY 公钥',q?.get('pbk'))
  field('sid','Short ID','短 ID',q?.get('sid'))
  field('fp','Fingerprint','指纹',(q?.get('fp')||'chrome').toLowerCase(),'chrome firefox safari random')
  syncFields(false)
}
function syncFields(write) {
  const v=value('protocol')==='VLESS'
  for (const id of ['method','key','uuid','sni','pbk','sid','fp'])
    $(id).parentNode.hidden=v===['method','key'].includes(id)
  if (!write) return
  const h=value('host').trim().replace(/^\[|\]$/g,''), p=value('port').trim()
  const addr='@'+(h.includes(':')?'['+h+']':h)+':'+p
  const key=value('key'), method=value('method')
  let link=''
  if (/^[a-z0-9.:-]+$/i.test(h) && /^\d+$/.test(p) && +p>0 && +p<65536) {
    if (v) {
      const opts=new URLSearchParams('type=tcp&encryption=none&security=reality&flow=xtls-rprx-vision')
      for (const k of ['sni','fp','pbk','sid']) opts.set(k,value(k).trim())
      if (value('uuid') && opts.get('sni') && opts.get('pbk') && opts.get('fp'))
        link='vless://'+encodeURIComponent(value('uuid').trim())+addr+'?'+opts
    } else if (key && method) {
      const user=new TextEncoder().encode(method+':'+key)
      if (user.length<=8192) link='ss://'+btoa(String.fromCharCode(...user)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'')+addr
    }
  }
  $('link').value=link
}
$('link').oninput=readLink
$('params').oninput=()=>syncFields(true)

let expires, expiryTimer
function expireEditor() {
  if (expires && Date.now()>=expires) clearSecret()
}
document.addEventListener('visibilitychange',expireEditor)
function clearSecret() {
  clearTimeout(expiryTimer)
  expires=0
  for (const k of ['password','current','secret','repeat','link','file','name']) $(k).value = ''
  $('params').replaceChildren()
  $('confirm').close()
  $('title').textContent = ''
  selected = null
}
function ask(name,n,link='') {
  if (busy) return
  clearSecret()
  action = name
  selected = n
  const key = name==='failover' ? nodes.auto?'disable':'enable' :
    name==='gfw' && !hasGfw() ? 'getList' : name
  set('title', t(key) + (n ? ' · '+n.name : ''))
  set('proceed',t(['add','edit'].includes(name)?'store':key))
  set('explain',t(name==='failover'?'autoSwitch':name==='save' && !info.running?'saveStopped':
    name==='switch' && hot ? 'quickAsk' : name+'Ask'))
  $('nameBox').hidden = !['add','edit'].includes(name)
  $('name').value = n?.name || ''
  $('node').hidden = $('nameBox').hidden && name!=='switch'
  if (!$('node').hidden) {
    $('link').value=link
    if (n) selected={...n,link}
    expires=Date.now()+900000
    expiryTimer=setTimeout(expireEditor,900001)
    readLink()
  }
  $('recommend').textContent = !info || info.recommend==='unknown' ? '' : t(info.recommend)
  $('fileBox').hidden = name!=='restore'
  $('currentBox').hidden = name!=='change'
  $('secretBox').hidden = !['change','backup','restore'].includes(name)
  $('repeatBox').hidden = name==='restore'
  set('secretTitle',t(name==='change'?'new':'passphrase'))
  set('secretTip',t(name==='change'?'changeTip':'secretTip'))
  validate()
  $('confirm').showModal()
  if (name==='switch') $('link').focus()
  else $('confirm').querySelector('div:not([hidden]) > input')?.focus()
}
function validate() {
  $('issue').hidden=true
  const link = value('link').trim(), name = value('name').trim(), pass = value('secret')
  const valid = /^(ss|vless):\/\/[^#\s]+(#.*)?$/.test(link) && bytes(link)<=8192
  $('linkError').hidden = !link || valid
  const mismatch = !$('repeatBox').hidden && pass!==value('repeat')
  $('mismatch').hidden = !mismatch || !value('repeat')
  $('proceed').disabled = !$('node').hidden && !valid ||
    !$('nameBox').hidden && (!name || bytes(name)>96 || /\p{Cc}/u.test(name)) ||
    !$('fileBox').hidden && !$('file').files.length ||
    !$('currentBox').hidden && !value('current') ||
    !$('secretBox').hidden && (mismatch || bytes(pass)<(action==='change'?1:12) || bytes(pass)>128 || /\p{Cc}/u.test(pass))
}
function submit() {
  const link = value('link').trim()
  const id = selected?.id || 0
  const passphrase = value('secret')
  switch(action) {
    case 'save': return run('save', {...draft(),revision:rules.revision})
    case 'switch': return run(action,{link})
    case 'add': case 'edit': return run('put',{id,name:value('name').trim(),link:link===selected?.link?'':link})
    case 'remove': case 'use': return run(action,{id})
    case 'failover': return run('auto',{enabled:!nodes.auto})
    case 'change': return run('password',{password:value('current'),newPassword:passphrase})
    case 'backup': return run(action,{passphrase})
    case 'restore': return run(action,{passphrase,file:$('file').files[0]})
    default: return run(action)
  }
}
for (const b of $all('[data-action]')) b.onclick = () =>
  ['diagnose','logs'].includes(b.dataset.action) ? run(b.dataset.action) : ask(b.dataset.action)
for (const b of $all('[data-mode]')) b.onclick = () => { mode=b.dataset.mode; $('edit').oninput() }
$('gfwUpdate').onclick = () => ask('gfw')
for (const b of $all('[data-tab]')) b.onclick = () => {
  tab=b.dataset.tab
  run('refresh')
}
$('login').onsubmit = e => {
  e.preventDefault()
  if (!busy) run('login',{password:value('password')})
}
$('logout').onclick = () => dirty ? ask('logout') : run('logout')
$('export').onclick = () => download(new Blob([log],{type:'text/plain'}),'log.txt')
$('language').onclick = () => { zh=!zh; render() }
$('refresh').onclick = () => run('refresh')
$('edit').oninput = () => {
  if (message && !failure) { message=null; $('notice').hidden=true }
  editor()
}
$('confirm').oninput = $('file').onchange = validate
$('cancel').onclick = $('confirm').oncancel = clearSecret
$('proceed').onclick = () => {
  if (busy) return
  const saving=!$('nameBox').hidden
  if (saving) {
    $('confirm').inert=true
    set('proceed',t('waiting'))
  }
  submit()
  if (!saving) clearSecret()
}
addEventListener('beforeunload', e => {
  if (dirty || writing) { e.preventDefault(); e.returnValue = true }
})
addEventListener('pagehide', () => {
  clearSecret()
  if (hot) wipe()
  render()
})
if (hot) addEventListener('pageshow', e => { if (e.persisted) run('refresh') })
else {
  addEventListener('hashchange', () => {
    if (!location.hash) return
    if (dirty || busy) return location.reload()
    token = readToken()
    run('refresh')
  })
  token = readToken()
}
run('refresh')
