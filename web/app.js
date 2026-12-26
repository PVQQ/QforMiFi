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
  reveal: ['Show', '显示'],
  mask: ['Hide', '隐藏'],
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
  updateAsk: ['Install the latest stable release and start QforMiFi? This may take several minutes and interrupt connections.', '安装最新稳定版并启动 QforMiFi？可能需要几分钟，期间连接可能中断。'],
  switchAsk: ['Replace the saved server and start QforMiFi. Both lists are kept. Switching clients may take several minutes.', '替换已保存的节点并启动 QforMiFi。两份名单保留。更换客户端可能需要几分钟。'],
  discardAsk: ['Reload rules from the hotspot? You will lose your unsaved changes.', '重新读取热点规则？未保存的修改将丢失。'],
  saveAsk: ['Apply the new rules and restart QforMiFi? Connections may be interrupted briefly.', '应用新规则并重启 QforMiFi？连接可能短暂中断。'],
  saveStopped: ['Save the new rules for the next start? QforMiFi will stay stopped.', '保存新规则供下次启动使用？服务将保持停止。'],
  link: ['Private server link', '私密节点链接'],
  linkError: ['Paste one ss:// or vless:// link of up to 8 KiB.', '请粘贴单条 ss:// 或 vless:// 链接，最大 8 KiB。'],
  linkTip: ['Use Shadowsocks or VLESS + REALITY + Vision over TCP. This page does not save your link.', '支持 Shadowsocks 或基于 TCP 的 VLESS + REALITY + Vision。此页面不会保存链接。'],
  ss: ['Suggested client · Shadowsocks', '建议客户端 · Shadowsocks'],
  xray: ['Suggested client · Xray', '建议客户端 · Xray'],
  low: ['Limited resources. Check free space and memory before switching.', '设备资源紧张。请先确认可用空间和内存。'],
  reading: ['Reading hotspot settings…', '正在读取热点设置…'],
  waiting: ['Applying changes. Keep this page open…', '正在应用更改，请保持此页面打开…'],
  done: ['Changes applied.', '更改已生效。'],
  saved: ['Rules saved.', '规则已保存。'],
  reloaded: ['Rules reloaded.', '已重新读取规则。'],
  large: ['A list exceeds 32 KiB. Shorten the highlighted list.', '名单超过 32 KiB，请缩短标出的名单。'],
  auth: ['Open the full URL printed by the local manager, including the part after #.', '请打开本地管理程序输出的完整网址，包括 # 后的内容。'],
  busy: ['Another operation is in progress. Refresh when it finishes.', '另一项操作正在进行。请等待完成后刷新。'],
  offline: ['Check the local manager and SSH connection, then refresh.', '请检查本地管理程序和 SSH 连接，然后刷新。'],
  invalid: ['The hotspot rejected these settings. Check the link or list format.', '设置无效，请检查节点链接或名单格式。'],
  conflict: ['Rules changed on the hotspot. Copy your edits before choosing Discard to reload.', '热点上的规则有变动。请先复制你的修改，再点“放弃修改”重新读取。'],
  failed: ['Operation failed. Refresh to check the current service status and available space.', '操作失败，请刷新确认实际服务状态和可用空间。'],
  boot: ['The service was updated and started, but automatic startup failed to register. Refresh to check the status. Check free space on the root partition and reinstall before rebooting.', '服务已更新并启动，但开机自启注册失败。请刷新确认状态，检查根分区可用空间，并在重启设备前重新安装。'],
  timeout: ['Request timed out. Refresh to check the hotspot before trying again.', '请求超时，请刷新确认热点状态后再试。'],
  recovery: ['Automatic recovery failed. Keep the hotspot powered on. Use SSH to inspect /run/qformifi.*/old or /data/qformifi/.rules.* before making changes. Backups contain secrets. Do not share them.', '自动恢复失败。请保持热点通电，先通过 SSH 检查 /run/qformifi.*/old 或 /data/qformifi/.rules.* 再继续。备份含敏感信息，请勿公开。'],
  version: ['Download and run the manager matching the hotspot release. Both must be v1.3.0 or newer.', '请下载并运行与热点版本一致的管理程序，两端均需 v1.3.0 或更高版本。'],
  unavailable: ['Could not read the configuration. Check the installation over SSH.', '无法读取配置，请通过 SSH 检查安装情况。']
}
let zh = navigator.language.startsWith('zh')
const t = key => words[key]?.[zh ? 1 : 0] || '—'
const fields = ['default', 'ipv6', 'direct', 'proxy']
let info, rules, lastRead, action, message, failure, token
let dirty = false, busy = false, reveal = false, writing = false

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
  $('version').textContent = info?.version || '—'
  $('time').textContent = lastRead?.toLocaleTimeString(zh ? 'zh-CN' : 'en-GB') || ''
  $('engine').textContent = !info ? '—' : info.engine === 'ss' ? 'Shadowsocks' : 'VLESS + REALITY + Vision'
  $('address').textContent = !info?.server ? '—' : reveal ? info.server : '••••••••••••'
  $('reveal').textContent = t(reveal ? 'mask' : 'reveal')
  $('reveal').disabled = busy || !info?.server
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

function editor() {
  dirty = !!rules && fields.some(k => $(k).value !== rules[k])
  let large = false
  for (const k of ['direct', 'proxy']) {
    const list = $(k).value
    const invalid = new TextEncoder().encode(list).length > 32768
    large ||= invalid
    $(k).setAttribute('aria-invalid', String(invalid))
    $(k + 'Count').textContent = rules ? list.split('\n').filter(line => /^[^#\s]/.test(line.trim())).length : '—'
  }
  $('defaultTip').textContent = rules ? t($('default').value + 'Tip') : ''
  $('ipv6Tip').textContent = rules ? t(($('ipv6').value === 'proxy' ? 'force' : $('ipv6').value) + 'Tip') : ''
  $('dirty').hidden = !dirty
  $('tip').textContent = large ? t('large') : dirty ? t('lock') : ''
  $('edit').disabled = busy || !rules
  $('refresh').disabled = busy
  for (const key of ['toggle', 'restart', 'update', 'switch']) $(key).disabled = busy || !info || dirty
  if (!info?.running) $('restart').disabled = true
  $('save').disabled = busy || !info || !dirty || large
  $('discard').disabled = busy || !dirty
}

function render() {
  document.documentElement.lang = zh ? 'zh-CN' : 'en'
  $('refresh').setAttribute('aria-label', t('refresh'))
  document.querySelectorAll('[data-t]').forEach(el => el.textContent = t(el.dataset.t))
  $('notice').hidden = !message && !failure
  $('notice').className = failure ? 'error' : busy ? 'pending' : ''
  $('notice').textContent = [message, failure].filter(Boolean).map(t).join(' ')
  showStatus()
  editor()
}

async function run(name, payload) {
  if (busy) return
  busy = true
  writing = !['refresh', 'discard'].includes(name)
  message = writing ? 'waiting' : 'reading'
  failure = null
  reveal = false
  render()
  try {
    if (writing) {
      await request(name, payload)
      message = name === 'save' ? 'saved' : 'done'
      if (name === 'save') rules = null
    }
    info = await request('status')
    lastRead = new Date()
    if (!dirty || name === 'discard' || name === 'save') {
      const fresh = await request('rules')
      rules = fresh
      fields.forEach(k => {
        $(k).value = fresh[k]
        rules[k] = $(k).value // Textareas normalize CRLF.
      })
    }
    if (!writing) message = name === 'discard' ? 'reloaded' : null
  } catch (err) {
    if (message === 'waiting' || message === 'reading') message = null
    failure = typeof err === 'string' && Object.hasOwn(words, err) ? err : 'offline'
    // A rejected edit can be corrected immediately. Keep drafts across outages.
    if (!['invalid', 'conflict', 'busy'].includes(failure)) {
      info = lastRead = null
      if (!dirty || !rules) {
        rules = null
        for (const key of fields) $(key).value = ''
      }
    }
  } finally {
    busy = writing = false
    render()
  }
}

function ask(name) {
  action = name
  $('title').textContent = $('proceed').textContent = t(name)
  $('explain').textContent = t(name === 'save' && !info.running ? 'saveStopped' : name + 'Ask')
  $('node').hidden = name !== 'switch'
  $('proceed').disabled = name === 'switch'
  $('link').value = ''
  $('linkError').hidden = true
  $('recommend').textContent = !info || info.recommend === 'unknown' ? '' : t(info.recommend)
  $('confirm').showModal()
  if (name === 'switch') $('link').focus()
}

for (const b of document.querySelectorAll('[data-action]')) b.onclick = () => ask(b.dataset.action)
$('language').onclick = () => { zh = !zh; render() }
$('refresh').onclick = () => run('refresh')
$('reveal').onclick = () => { reveal = !reveal; showStatus() }
$('edit').oninput = () => {
  if (message && !failure) {
    message = null
    $('notice').hidden = true
  }
  editor()
}
$('cancel').onclick = () => { $('link').value = ''; $('confirm').close() }
$('confirm').oncancel = () => { $('link').value = '' }
$('link').oninput = () => {
  const link = $('link').value.trim()
  const valid = /^(ss|vless):\/\/[^#\s]+(#.*)?$/.test(link) && new TextEncoder().encode(link).length <= 8192
  $('proceed').disabled = !valid
  $('linkError').hidden = !link || valid
}
$('proceed').onclick = () => {
  let payload
  if (action === 'save') {
    payload = {revision: rules.revision}
    fields.forEach(k => payload[k] = $(k).value)
  } else if (action === 'switch') {
    payload = {link: $('link').value.trim()}
    $('link').value = ''
  }
  $('confirm').close()
  run(action, payload)
}
addEventListener('beforeunload', e => {
  if (dirty || writing) { e.preventDefault(); e.returnValue = true }
})
addEventListener('pagehide', () => {
  $('link').value = ''
  $('confirm').close()
  reveal = false
  showStatus()
})
// Pasting the full URL into an already open tab may only change its fragment.
addEventListener('hashchange', () => {
  if (!location.hash) return
  if (dirty || busy) return location.reload()
  token = readToken()
  run('refresh')
})
token = readToken()
run('refresh')
