'use strict'
// Hotspot only. The loopback desktop adapter in app.js keeps its SSH transport.
window.hotspot = (document.documentElement.hasAttribute('data-hotspot') || location.protocol === 'https:') ? (() => {
  const encoder = new TextEncoder(), decoder = new TextDecoder('utf-8', {fatal:true})
  const bytes = value => encoder.encode(value).length
  const delay = ms => new Promise(resolve => setTimeout(resolve,ms))
  let key = ''
  try { key = sessionStorage.getItem('mifi-session') || '' } catch {}
  function remember(value) {
    key = value
    try {
      if (value) sessionStorage.setItem('mifi-session',value)
      else sessionStorage.removeItem('mifi-session')
    } catch {}
  }
  function body(name,b) {
    switch(name) {
      case 'login': return b.password
      case 'password': return b.password + '\n' + b.newPassword
      case 'backup': return b.passphrase + '\n'
      case 'restore':
        if (!b.file || b.file.size>196000) throw 'invalid'
        return new Blob([b.passphrase,'\n',b.file])
      case 'put': return [b.id,b.name,b.link].join('\t')+'\n'
      case 'use': case 'remove': case 'ping': return b.id+'\n'
      case 'auto': return Number(b.enabled)+'\n'
      case 'switch': return b.link+'\n'
      case 'save':
        return [b.revision,b.default,b.ipv6,bytes(b.proxy),bytes(b.direct)].join(' ')+'\n'+b.proxy+b.direct
      default: return ''
    }
  }
  function fields(text) {
    const result = Object.create(null)
    for (const line of text.split('\n')) {
      const pos = line.indexOf('=')
      if (pos>0) result[line.slice(0,pos)] = line.slice(pos+1)
    }
    return result
  }
  function decode(name, buf) {
    if (name==='backup') return {file:new Blob([buf],{type:'application/octet-stream'})}
    if (name==='rules') {
      const i = buf.indexOf(10)
      if (i<0) throw 'unavailable'
      const [revision,route,ipv6,p,d] = decoder.decode(buf.slice(0,i)).split(/ +/)
      if (buf.length!==i+1+Number(p)+Number(d)) throw 'unavailable'
      return {revision,default:route,ipv6,proxy:decoder.decode(buf.slice(i+1,i+1+Number(p))),
        direct:decoder.decode(buf.slice(i+1+Number(p)))}
    }
    const text = decoder.decode(buf), f = fields(text)
    if (name==='login') {
      if (!/^[0-9a-f]{64}$/.test(text)) throw 'auth'
      remember(text)
    }
    if (name==='logout' || name==='password') remember('')
    if (name==='logs') return {text}
    if (name==='ping') return {ms:Number(text)}
    if (name==='nodes') {
      const lines=text.trimEnd().split('\n')
      return {auto:lines.shift()==='auto\t1', nodes:lines.map(line => {
        const [id,name,engine,active]=line.split('\t')
        return {id:Number(id),name,engine,active:active==='1'}
      })}
    }
    const number = key => f[key] && Number.isFinite(+f[key]) ? +f[key] : null
    if (name==='status') {
      const mib = k => number(k)===null ? null : Math.round(number(k)/102.4)/10
      return {...f,engine:f.engine==='xray'?'xray':'ss',memory:mib('rss'),available:mib('ram_available_kib'),
        storage:mib('data_free_kib'),recommend:f.engine_hint,running:f.running==='1',
        client:f.client==='1',firewall:f.firewall==='1'}
    }
    if (name==='stats' || name==='diagnose') {
      for (const k of ['rxRate','txRate','today','month','battery','temperature','signal']) f[k]=number(k)
      for (const k of ['carrier','radio','reason6']) if (!f[k] || f[k]==='unknown') f[k]=null
      f.charging = f.charging==='1'?true:f.charging==='0'?false:null
      f.clients = text.split('\n').filter(l=>l.startsWith('client=')).map(l => {
        const [ip,mac,name]=l.slice(7).split('\t')
        return {ip,mac,name:name==='unknown'?'':name}
      })
    }
    return f
  }
  async function request(name,b={}) {
    if (!key && name!=='login') throw 'auth'
    const payload=body(name,b)
    const session=key
    if (name==='logout') remember('')
    const res=await fetch('/ctl/'+name,{method:'POST',credentials:'omit',redirect:'error',
      cache:'no-store',mode:'same-origin',referrerPolicy:'same-origin',
      headers:{'Content-Type':'application/octet-stream','X-QforMiFi-Token':session || 'login'},
      body:typeof payload==='string'?encoder.encode(payload):payload})
    if (!res.ok) {
      const code=await res.text()
      if (code==='auth') remember('')
      throw code
    }
    if (res.status===202) {
      const id=await res.text()
      for (let tries=0;tries<300;tries++) {
        await delay(tries<6?800:2000)
        const job=await request('job')
        if (job.id!==id) throw 'conflict'
        if (job.state==='done') return {}
        if (job.state!=='running') throw job.error || 'failed'
      }
      throw 'timeout'
    }
    return decode(name,new Uint8Array(await res.arrayBuffer()))
  }
  return {request}
})() : null
