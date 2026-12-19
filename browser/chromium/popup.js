const api = globalThis.browser ?? chrome;
const el = id => document.getElementById(id);
const selected = new Set();
let items=[], visible=[], busy=false;
function status(text) { el("status").textContent=text; }
function include(url) {
  if (selected.has(url)) return true;
  if (selected.size>=100 || [...selected,url].join("").length>24576) return false;
  selected.add(url);
  return true;
}
function controls() {
  const choices=visible.filter(x=>!x.stream);
  const checked=choices.filter(x=>selected.has(x.url)).length;
  el("count").textContent=visible.length+" shown · "+selected.size+" selected";
  el("all").disabled=!choices.length;
  el("all").checked=checked>0 && checked===choices.length;
  el("all").indeterminate=checked>0 && checked<choices.length;
  const eligible=selected.size===1 && items.some(i=>i.browserSave && selected.has(i.url));
  el("browserSave").hidden=el("sessionHint").hidden=!eligible;
  el("browserSave").disabled=busy;
  el("send").disabled=busy || !selected.size;
  el("copy").disabled=el("clear").disabled=!selected.size;
  el("send").textContent=selected.size ? "Review "+selected.size+" in UDM" : "Review in UDM";
  status(items.length ? (visible.length ? "Select files to review. Streams use Media." : "No matching links.") : "No HTTP or HTTPS links found.");
}
async function send(message) {
  if(busy)return;
  busy=true; controls(); status("Opening UDM…");
  let ok=false;
  try {ok=await api.runtime.sendMessage(message);} catch {}
  busy=false; controls();
  status(ok ? "Review in UDM before starting." : "Could not open UDM. Enable the connector or copy the selected links.");
}
function render() {
  const query=el("query").value.toLowerCase().trim();
  const type=el("kind").value;
  visible=items.filter(x=>(type==="likely" ? x.type!=="Other" : !type || x.type===type) &&
    (x.name+" "+x.host).toLowerCase().includes(query));
  const list=el("links");
  list.replaceChildren();
  for(const item of visible) {
    const row=document.createElement("li"),label=document.createElement("label");
    const box=document.createElement("input"),text=document.createElement("span");
    const name=document.createElement("b"),meta=document.createElement("small");
    box.type="checkbox"; box.checked=selected.has(item.url); box.disabled=item.stream;
    box.onchange=()=>{
      const full=box.checked && !include(item.url);
      if (!box.checked) selected.delete(item.url);
      box.checked=selected.has(item.url); controls();
      if(full)status("Batch limit reached. Send these files first.");
    };
    name.textContent=item.name;
    meta.textContent=item.type+" · "+item.host;
    text.append(name,meta); label.append(box,text); row.append(label);
    if(item.type==="Media" || item.type==="Other") {
      const media=document.createElement("button");
      media.textContent="Media";
      media.setAttribute("aria-label","Export media from "+item.name);
      media.onclick=()=>send({op:"send",url:item.url,media:true});
      row.append(media);
    }
    list.append(row);
  }
  controls();
}
async function start() {
  const [tab]=await api.tabs.query({active:true,currentWindow:true});
  if(!tab || tab.incognito || !/^https?:/.test(tab.url)) throw new Error();
  async function run(mode,...args) {
    const [entry]=await api.scripting.executeScript({target:{tabId:tab.id},func:inspectPage,args:[mode,...args]});
    if(entry.result===undefined) throw new Error();
    return entry.result;
  }
  const data=await run("scan");
  items=data.items;
  if (data.total>items.length) el("count").title="Showing the first 500 ranked links.";
  for(const type of [...new Set(items.map(x=>x.type))].sort())
    el("kind").add(new Option(type,type));
  if (!items.some(x=>x.type!=="Other")) el("kind").value="";
  el("kind").onchange=el("query").oninput=render;
  el("clear").onclick=()=>{selected.clear();render();};
  el("all").onchange=()=>{
    let limited=false;
    for(const item of visible) {
      if(item.stream)continue;
      if(!el("all").checked)selected.delete(item.url);
      else if(!include(item.url))limited=true;
    }
    render();
    if(limited)status("Batch limit reached. Send these files first.");
  };
  el("send").onclick=()=>send({op:"batch",urls:[...selected]});
  el("copy").onclick=async()=>{
    try {await navigator.clipboard.writeText([...selected].join("\n")); status("Copied. Paste into UDM or use Review clipboard.");}
    catch {status("Clipboard unavailable. Use the browser link menu.");}
  };
  el("browserSave").onclick=async()=>{
    if (busy || selected.size!==1) return;
    const [target]=selected;
    if(!items.some(i=>i.browserSave && i.url===target)) return;
    busy=true; controls();
    let ok=false;
    try { ok=await run("save",target,data.page); } catch {}
    busy=false; controls();
    status(ok ? "Requested in browser. Check your downloads." : "Page or link changed. Reopen the picker.");
  };
  const toggle=el("capture");
  toggle.checked=data.enabled;toggle.disabled=false;
  toggle.onchange=async()=>{
    toggle.disabled=true;
    try {
      toggle.checked=await run("toggle");toggle.disabled=false;
      status(toggle.checked?"Capturing in this tab until navigation.":"Capture disabled.");
    } catch {status("Tab changed. Reopen the extension.");}
  };
  render();
}
start().catch(()=>status("Open a regular HTTP or HTTPS tab and try again."));
