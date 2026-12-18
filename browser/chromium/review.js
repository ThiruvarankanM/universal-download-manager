const link = decodeURIComponent(location.hash.slice(1));
history.replaceState(null, "", location.pathname);
const url = new URL(link);
if (["http:","https:"].includes(url.protocol) && !url.username && !url.password) {
  document.getElementById("item").textContent = url.hostname + " · " + (url.pathname.split("/").pop() || "Download");
  document.getElementById("open").href = "udm://add?url=" + encodeURIComponent(url.href);
  document.getElementById("copy").onclick = async event => {
    await navigator.clipboard.writeText(url.href);
    event.target.textContent = "Copied";
  };
}
