chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.create({
    id: "udm-review",
    title: "Send link to UDM…",
    contexts: ["link"],
    targetUrlPatterns: ["https://*/*", "http://*/*"]
  });
});
chrome.contextMenus.onClicked.addListener((info, tab) => {
  if (info.menuItemId !== "udm-review" || !info.linkUrl || tab?.incognito) return;
  chrome.tabs.create({url:chrome.runtime.getURL("review.html") + "#" + encodeURIComponent(info.linkUrl)});
});
