import http.server,threading,tempfile,subprocess,functools,pathlib,json
with tempfile.TemporaryDirectory() as tmp:
    root=pathlib.Path(tmp)
    handler=functools.partial(http.server.SimpleHTTPRequestHandler,directory=tmp)
    srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),handler)
    threading.Thread(target=srv.serve_forever,daemon=True).start()
    def ff(*args):
        subprocess.run(['ffmpeg','-v','error',*args],check=True,cwd=tmp)
    ff('-f','lavfi','-i','testsrc2=s=320x180:r=24','-f','lavfi','-i','sine=frequency=440','-t','5','-c:v','libx264','-g','24','-c:a','aac','video.mp4')
    ff('-i','video.mp4','-c','copy','-hls_time','1','list.m3u8')
    ff('-i','video.mp4','-c','copy','-f','dash','manifest.mpd')
    subprocess.run(['.build/media-test',tmp,f'http://127.0.0.1:{srv.server_port}/'],check=True,timeout=90)
    for i in range(5):
        file=next((root/f'out{i}').iterdir())
        result=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',file]))
        kinds={s['codec_type'] for s in result['streams']}
        assert kinds==({'audio'} if i==3 else {'video','audio'}),kinds
        assert abs(float(result['format']['duration'])-(2 if i==4 else 5))<0.4,result['format']
        print('PASS',i,kinds,result['format']['duration'])
    srv.shutdown()
