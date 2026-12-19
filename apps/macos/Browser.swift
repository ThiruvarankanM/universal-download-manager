import Foundation
enum BrowserSetup {
 static func install(_ enable:Bool)throws{
   let path=Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/udm-browser").path
   let home=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
   let name="io.github.thiruvarankanm.udm"
   let origin="chrome-extension://gmdbaifeaaiecjapifhmgcjimfdenlci/"
   for folder in ["Google/Chrome","Chromium","Microsoft Edge","BraveSoftware/Brave-Browser","Mozilla"]{
     let dir=home.appendingPathComponent(folder+"/NativeMessagingHosts")
     let file=dir.appendingPathComponent(name+".json")
     var config:[String:Any]=["name":name,"description":"UDM link review","path":path,"type":"stdio"]
     if folder=="Mozilla"{config["allowed_extensions"]=["udm@thiruvarankanm.github.io"]}
     else{config["allowed_origins"]=[origin]}
     if enable{
       try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
       try JSONSerialization.data(withJSONObject:config,options:[.prettyPrinted,.sortedKeys]).write(to:file,options:.atomic)
     }else if let data=try? Data(contentsOf:file),let original=try JSONSerialization.jsonObject(with:data) as? [String:Any],original["path"] as? String == path{
       try FileManager.default.removeItem(at:file)
     }
   }
 }
}
