const [encoded,mode] = location.hash.slice(1).split("#");
const link=decodeURIComponent(encoded);
history.replaceState(null, "", location.pathname);
const url = new URL(link);
if (["http:","https:"].includes(url.protocol) && !url.username && !url.password) {
  document.getElementById("item").textContent = url.hostname + " · " + (url.pathname.split("/").pop() || "Download");
  document.getElementById("open").href = (mode==="media" ? "udm://media?url=" : "udm://add?url=") + encodeURIComponent(url.href);
  document.getElementById("copy").onclick = async event => {
    await navigator.clipboard.writeText(url.href);
    event.target.textContent = "Copied";
  };
}
