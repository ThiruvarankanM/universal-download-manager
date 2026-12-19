const assert=require("node:assert/strict");
const scan=require("../browser/chromium/discover.js");
global.location={href:"https://example.org/page#top"};
const link=(href,download=false)=>({href,hasAttribute:k=>k==="download" && download,getAttribute:()=>null,cloneNode:()=>({})});
const page="https://example.org/";
const archive=link(page+"pack.ZIP?key=abc#first");
const other=link(page+"guide");
const anchors=[other,archive,link(page+"pack.ZIP?key=abc#second"),
  link("file:///tmp/file"),link(page+"page#next"),link("https://user:pass@example.org/secret"),
  link(page+"download",true),link(page+"model.gguf"),link(page+"book.pdf")];
let click;
global.document={
  querySelectorAll:s=>s==="a[href]"?anchors:[],
  addEventListener:(name,f)=>{click=f},
  removeEventListener:(name,f)=>{assert.equal(f,click);click=null}
};
global.performance={getEntriesByType:()=>[{name:page+"movie.m3u8?ticket=x"},{name:page+"logo.svg"}]};
const {items}=scan("scan");
assert.deepEqual(items.map(x=>x.type),["Media","Archives","Files","Models","Documents","Other"]);
assert.equal(items[1].name,"pack.ZIP");
assert.equal(items[1].url,page+"pack.ZIP?key=abc");
assert.equal(items[0].stream,true);
assert.equal(scan("toggle"),true);
const sent=[];
global.chrome={runtime:{sendMessage:async msg=>{sent.push(msg.url);return true}}};
async function press(a,extra={}) {
  let intercepted=false;
  await click({target:{closest:()=>a},isTrusted:true,button:0,preventDefault:()=>{intercepted=true},...extra});
  return intercepted;
}
(async()=>{
  assert.equal(await press(archive),true);
  assert.equal(await press(archive,{metaKey:true}),false);
  assert.equal(await press(archive,{isTrusted:false}),false);
  assert.equal(await press(other),false);
  assert.equal(await press(link(page+"movie.mpd",true)),false);
  assert.equal(await press(link(page+"download",true)),true);
  assert.deepEqual(sent,[items[1].url,page+"download"]);
  assert.equal(scan("toggle"),false);
  assert.equal(click,null);
  console.log("PASS discovery, deduplication, capture scope and bypass");
})().catch(e=>{console.error(e);process.exitCode=1});
global.location.origin="https://example.org";
let clicked="";
global.document.createElement=()=>({click(){clicked=this.href;}});
assert.equal(items[1].browserSave,true);
assert.equal(scan("save",items[1].url,"https://example.org/changed"),false);
assert.equal(scan("save","https://example.org/absent",location.href),false);
anchors.push(link("https://other.example/file.zip"));
assert.equal(scan("save",anchors.at(-1).href,location.href),false);
assert.equal(scan("save",items[1].url,location.href),true);
assert.equal(clicked,items[1].url);
