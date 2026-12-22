// URLs stay inside Zen. Only acknowledge session IDs to the native host.
let session = '', pinned = null, timeout, port, released = ''
const paused = browser.runtime.getURL('paused.html')
function site(url) {
  try {
    const u = new URL(url)
    if (u.protocol === 'file:') return 'file:'
    if (!['https:', 'http:'].includes(u.protocol)) return ''
    const host = u.hostname.replace(/\.$/, '')
    return tldts.getDomain(host, {allowPrivateDomains:true}) || host
  } catch { return '' }
}
function allowed(url, root) {
  const domain = site(url)
  if (!domain) return false
  if (domain === root || domain === 'file:') return true
  const u = new URL(url)
  if (u.protocol !== 'https:' || u.port) return false
  return domain === 'chatgpt.com' || domain === 'notion.com' ||
    domain === 'notion.so'
}
function unlock() {
  clearTimeout(timeout)
  session = ''
  pinned = null
  browser.browserAction.setBadgeText({text:''})
}
function release() {
  released = session
  unlock()
}
async function heartbeat(id) {
  if (!id || id === 'off') { unlock(); return }
  if (released === id) return
  clearTimeout(timeout)
  timeout = setTimeout(unlock, 4000)
  if (id !== session || !pinned) {
    session = id
    pinned = null
    const [tab] = await browser.tabs.query({active:true, lastFocusedWindow:true})
    if (session !== id || pinned || !tab || !site(tab.url)) return
    pinned = {tab:tab.id, win:tab.windowId, root:site(tab.url), url:tab.url, seq:0, recent:[]}
    browser.browserAction.setBadgeText({text:'ON'})
  }
  port.postMessage(id)
}
function restore(pin) {
  if (pin !== pinned) return
  browser.tabs.update(pin.tab,{active:true}).catch(()=>{if(pin===pinned) release()})
}
browser.tabs.onActivated.addListener(async ({tabId,windowId})=>{
  const pin = pinned
  if (!pin || windowId !== pin.win) return
  const seq = ++pin.seq
  if (tabId === pin.tab) return
  const tab = await browser.tabs.get(tabId).catch(()=>null)
  if (pin.seq === seq && (!tab || !allowed(tab.url, pin.root))) restore(pin)
})
browser.tabs.onUpdated.addListener((id,change,tab)=>{
  const pin = pinned
  if (!pin || !change.url) return
  if (id !== pin.tab) {
    if (tab?.active && tab.windowId === pin.win && !allowed(change.url,pin.root)) restore(pin)
    return
  }
  if (change.url === paused) return
  if (allowed(change.url,pin.root)) {pin.url=change.url;return}
  const now = Date.now()
  pin.recent = pin.recent.filter(t => now - t < 3500)
  pin.recent.push(now)
  const destination = pin.recent.length > 4 ? paused : pin.url
  browser.tabs.update(id,{url:destination}).catch(()=>{
    if (pinned===pin) browser.browserAction.setBadgeText({text:'!'})
  })
})
browser.tabs.onRemoved.addListener(id=>{if (pinned && id===pinned.tab) release()})
browser.browserAction.onClicked.addListener(release)
port=browser.runtime.connectNative('local.studycountdown.focus')
port.onMessage.addListener(id=>heartbeat(id).catch(release))
port.onDisconnect.addListener(()=>{unlock();browser.browserAction.setBadgeText({text:'!'})})
browser.runtime.onMessage.addListener((request,sender)=>{
  if(request!=='return'||sender.url!==paused||!pinned||sender.tab?.id!==pinned.tab) return Promise.resolve(false)
  pinned.recent=[]
  return browser.tabs.update(pinned.tab,{url:pinned.url}).then(()=>true,()=>false)
})
