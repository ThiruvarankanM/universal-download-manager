const api=globalThis.browser??chrome;
const statusText=document.querySelector("#status");
async function start(){
 const [tab]=await api.tabs.query({active:true,currentWindow:true});
 if(!tab || tab.incognito || !/^https?:/.test(tab.url)) throw new Error("Open an ordinary web page.");
 const [{result}]=await api.scripting.executeScript({target:{tabId:tab.id},func:()=>{
   const links=Array.from(document.querySelectorAll("video,audio,source,a[href]"),x=>x.currentSrc||x.src||x.href);
   const media=performance.getEntriesByType("resource").map(x=>x.name).filter(x=>/\.(mp4|webm|m4a|m3u8|mpd|mp3)(\?|$)/i.test(x));
   return [...new Set([...media,...links])].filter(x=>/^https?:/.test(x)).slice(0,100);
 }});
 for(const link of result){
   const u=new URL(link);
   if(u.username||u.password)continue;
   const row=document.createElement("li"),label=document.createElement("span");
   label.textContent=u.hostname+" · "+(u.pathname.split("/").pop()||"Link");
   label.title=u.origin+u.pathname;
   row.append(label);
   for(const media of [false,true]){
     const button=document.createElement("button");
     button.textContent=media?"Media":"File";
     button.onclick=async ()=>{
       const ok=await api.runtime.sendMessage({op:"send",url:link,media});
       statusText.textContent=ok?"Review in UDM.":"Enable the connector in UDM settings or use the link context menu.";
     };
     row.append(button);
   }
   document.querySelector("#links").append(row);
 }
 statusText.textContent=result.length+" links found";
 document.querySelector("#capture").onclick=async ()=>{
   const [{result:enabled}]=await api.scripting.executeScript({target:{tabId:tab.id},func:()=>{
     if(globalThis.udmListener){
       document.removeEventListener("click",globalThis.udmListener,true);
       globalThis.udmListener=null;
       return false;
     }
     globalThis.udmListener=async e=>{
       const a=e.target.closest?.("a[download]");
       if(!a||!e.isTrusted||e.button!==0||e.defaultPrevented||e.altKey||e.ctrlKey||e.shiftKey||e.metaKey||!/^https?:/.test(a.href))return;
       const url=a.href;
       e.preventDefault();
       try{if(await (globalThis.browser??chrome).runtime.sendMessage({op:"send",url,media:false}))return;}catch{}
       if(confirm("UDM is unavailable. Continue in this browser?")){
         const fallback=document.createElement("a");fallback.href=url;fallback.download=a.download;fallback.click();
       }
     };
     document.addEventListener("click",globalThis.udmListener,true);
     return true;
   }});
   statusText.textContent=enabled?"Download attributes intercepted until navigation. Click again to disable.":"Browser downloads restored.";
 };
}
start().catch(()=>statusText.textContent="Open a regular HTTP or HTTPS tab.");
