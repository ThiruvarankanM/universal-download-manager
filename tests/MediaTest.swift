import Foundation
@main struct MediaTest{
 static func main()throws{
 let root=URL(fileURLWithPath:CommandLine.arguments[1])
 for (id,route) in ["video.mp4","list.m3u8","manifest.mpd","video.mp4","video.mp4","playlist.html","captions.html","video.mp4"].enumerated(){
 var r=MediaRequest()
 r.link=CommandLine.arguments[2]+route
 if id==5{r.playlist=true}
 if id==6{r.subtitles=true}
 if id==7{r.format="Audio · MP3"}
 if id==3{r.format="Audio · M4A"}
 if id==4{r.clip=true;r.start=0;r.end=2}
 let folder=root.appendingPathComponent("out"+String(id))
 try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:false)
 let p=try r.process(folder:folder)
 try p.run();p.waitUntilExit()
 guard p.terminationStatus==0 else{exit(1)}
 }
 }
}
