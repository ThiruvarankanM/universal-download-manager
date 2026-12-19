const api = globalThis.browser ?? chrome;
const host = "io.github.thiruvarankanm.udm";
function validate(text) {
  try {
    const u = new URL(text);
    return ["http:", "https:"].includes(u.protocol) && !u.username && !u.password && text.length <= 8192 && !/\s/.test(text);
  } catch { return false; }
}
async function handoff(url, media) {
  if (!validate(url)) return false;
  const request = crypto.randomUUID();
  try {
    const reply = await api.runtime.sendNativeMessage(host, {version:1,request,url,media});
    return reply.review === request;
  } catch { return false; }
}
async function batch(urls) {
  if (!Array.isArray(urls) || !urls.length || urls.length>100 ||
      !urls.every(url => typeof url==="string" && validate(url)) ||
      new Set(urls).size!==urls.length || urls.join("").length>24576) return false;
  if (urls.length===1) return handoff(urls[0],false);
  const request=crypto.randomUUID();
  try {
    const reply=await api.runtime.sendNativeMessage(host,{version:2,request,urls,media:false});
    return reply.review===request;
  } catch {return false;}
}
api.runtime.onInstalled.addListener(() => {
  for (const [id,title] of [["link","Send link to UDM…"],["media","Export media in UDM…"]]) {
    api.contextMenus.create({id,title,contexts:["link","audio","video"],targetUrlPatterns:["https://*/*","http://*/*"]});
  }
});
api.contextMenus.onClicked.addListener(async (info,tab) => {
  const url=info.linkUrl || info.srcUrl;
  if (tab?.incognito || !validate(url)) return;
  const media=info.menuItemId==="media";
  if (!await handoff(url,media)) {
    await api.tabs.create({url:api.runtime.getURL("review.html")+"#"+encodeURIComponent(url)+(media ? "#media":"")});
  }
});
api.runtime.onMessage.addListener((msg,sender,send) => {
  if (sender.id!==api.runtime.id || sender.tab?.incognito) return;
  if (msg?.op==="batch" && sender.url===api.runtime.getURL("popup.html")) batch(msg.urls).then(send);
  else if (msg?.op==="send") handoff(msg.url, msg.media===true).then(send);
  else return;
  return true;
});
