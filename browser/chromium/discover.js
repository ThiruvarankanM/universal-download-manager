// This function is serialized by scripting.executeScript. Keep its dependencies local.
function inspectPage(mode, target, page) {
  const types = {
    Media: "m3u8 mpd mp4 m4v mkv mov avi webm mp3 m4a wav flac ogg opus aac",
    Archives: "zip rar 7z tar gz bz2 xz zst tgz iso",
    Software: "dmg pkg exe msi deb rpm appimage apk",
    Documents: "pdf doc docx xls xlsx ppt pptx csv epub txt odt",
    Models: "gguf safetensors onnx ckpt",
    Images: "jpeg jpg png gif svg webp heic avif"
  };
  function classify(raw, hint) {
    try {
      const u = new URL(raw);
      if (!["http:", "https:"].includes(u.protocol) || u.username || u.password || u.href.length > 8192) return;
      u.hash = "";
      const leaf = u.pathname.split("/").pop();
      let name = leaf;
      try { name = decodeURIComponent(leaf); } catch {}
      name = name.replace(/[\u0000-\u001f\u202a-\u202e\u2066-\u2069]/g,"").slice(0,220);
      const ext = /\.([a-z0-9]{2,12})$/i.exec(name)?.[1]?.toLowerCase();
      const type = Object.keys(types).find(k => types[k].split(" ").includes(ext)) || hint || "Other";
      return {url:u.href, name:name || "Untitled link", host:u.host, type, stream:["m3u8","mpd"].includes(ext)};
    } catch {}
  }
  if (mode === "save") {
    const file=classify(target);
    if (!file || file.stream || file.url!==target || location.href!==page ||
        new URL(target).origin!==location.origin ||
        !Array.from(document.querySelectorAll("a[href]")).some(a=>classify(a.href)?.url===target)) return false;
    // Detached so neither page click listeners nor UDM capture handle this action.
    const link=document.createElement("a");
    link.href=target;
    link.download="";
    link.click();
    return true;
  }
  if (mode === "toggle") {
    if (globalThis.udmListener) {
      document.removeEventListener("click",globalThis.udmListener,true);
      delete globalThis.udmListener;
      return false;
    }
    globalThis.udmListener = async e => {
      const a = e.target.closest?.("a[href]");
      if (!a || !e.isTrusted || e.defaultPrevented || e.button !== 0 ||
          e.altKey || e.ctrlKey || e.shiftKey || e.metaKey || a.hasAttribute("onclick") ||
          a.hasAttribute("ping") || a.getAttribute("aria-disabled")==="true") return;
      const file = classify(a.href);
      if (!file || file.stream || (!a.hasAttribute("download") &&
          !["Archives","Software","Models"].includes(file.type))) return;
      const original = a.cloneNode(false);
      original.href = a.href;
      e.preventDefault();
      try {
        if (await (globalThis.browser??chrome).runtime.sendMessage({op:"send",url:file.url,media:false})) return;
      } catch {}
      if (confirm("UDM is unavailable. Continue in this browser?")) {
        original.rel = "noopener";
        original.click();
      }
    };
    document.addEventListener("click",globalThis.udmListener,true);
    return true;
  }
  const found = new Map();
  const current = new URL(location.href);
  current.hash = "";
  function collect(url, hint, mediaOnly = false) {
    const item = classify(url,hint);
    if (!item || item.url===current.href || (mediaOnly && item.type !== "Media")) return;
    const old = found.get(item.url);
    item.browserSave = !item.stream && !mediaOnly && hint!=="Media" && new URL(item.url).origin===current.origin;
    if(old && item.browserSave) old.browserSave=true;
    if (!old || old.type==="Other") found.set(item.url,item);
  }
  for (const el of document.querySelectorAll("video,audio,video source,audio source")) {
    if (el.currentSrc || el.src) collect(el.currentSrc || el.src, "Media");
  }
  for (const item of performance.getEntriesByType("resource")) collect(item.name, null, true);
  for (const el of document.querySelectorAll("a[href]")) collect(el.href,el.hasAttribute("download")?"Files":null);
  const items = [...found.values()].sort((a,b) => Number(a.type==="Other")-Number(b.type==="Other"));
  return {page:location.href,items:items.slice(0,500),total:items.length,enabled:!!globalThis.udmListener};
}
if (typeof module !== "undefined") module.exports = inspectPage;
