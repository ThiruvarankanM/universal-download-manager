import Foundation
@main struct MediaTest{
 static func main()throws{
 precondition(MediaRequest.youtubePage("https://www.youtube.com/watch?v=example"))
 precondition(!MediaRequest.youtubePage("https://notyoutube.com/watch?v=example"))
 precondition(MediaRequest.failure("HTTP Error 403: Forbidden").contains("403"))
 let root=URL(fileURLWithPath:CommandLine.arguments[1])
 precondition(MediaRequest.mismatchedTracks(root.appendingPathComponent("short.mp4")))
 precondition(!MediaRequest.mismatchedTracks(root.appendingPathComponent("video.mp4")))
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
