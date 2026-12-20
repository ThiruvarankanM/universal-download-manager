import http.server,threading,tempfile,subprocess,functools,pathlib,json
with tempfile.TemporaryDirectory() as tmp:
    root=pathlib.Path(tmp)
    handler=functools.partial(http.server.SimpleHTTPRequestHandler,directory=tmp)
    srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),handler)
    threading.Thread(target=srv.serve_forever,daemon=True).start()
    def ff(*args):
        subprocess.run(['ffmpeg','-v','error',*args],check=True,cwd=tmp)
    ff('-f','lavfi','-i','testsrc2=s=320x180:r=24','-f','lavfi','-i','sine=frequency=440','-t','5','-c:v','libx264','-g','24','-c:a','aac','video.mp4')
    ff('-t','1','-i','video.mp4','-i','video.mp4','-map','0:v','-map','1:a','-c','copy','short.mp4')
    ff('-i','video.mp4','-c','copy','-hls_time','1','list.m3u8')
    ff('-i','video.mp4','-c','copy','-f','dash','manifest.mpd')
    (root/"video2.mp4").write_bytes((root/"video.mp4").read_bytes())
    (root/"playlist.html").write_text('<html><title>Fixture</title><video controls src="video.mp4"></video><video controls src="video2.mp4"></video></html>')
    (root/"subs.vtt").write_text("WEBVTT\n\n00:00.500 --> 00:01.500\nUDM demo\n")
    (root/"captions.html").write_text('<html><title>Test</title><video controls><source src="video.mp4" type="video/mp4"><track kind="subtitles" src="subs.vtt" srclang="en"></video></html>')
    subprocess.run(['.build/media-test',tmp,f'http://127.0.0.1:{srv.server_port}/'],check=True,timeout=90)
    assert len(list((root/'out5').glob('*.mp4')))==2,list((root/'out5').iterdir())
    assert 'UDM demo' in next((root/'out6').glob('*.srt')).read_text()
    for i in range(8):
        file=next(p for p in (root/f'out{i}').iterdir() if p.suffix!='.srt')
        result=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_streams','-show_format','-of','json',file]))
        kinds={s['codec_type'] for s in result['streams']}
        assert kinds==({'audio'} if i in (3,7) else {'video','audio'}),kinds
        assert abs(float(result['format']['duration'])-(2 if i==4 else 5))<0.4,result['format']
        print('PASS',i,kinds,result['format']['duration'])
    srv.shutdown()
