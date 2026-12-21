"""Preview changes must apply without rebuilding unchanged Guide rows."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
view=(root/'components/views/LiveScreen.brs').read_text(encoding='utf8')
prefs=(root/'components/IptvPrefs.brs').read_text(encoding='utf8')
util=(root/'components/Util.brs').read_text(encoding='utf8')
def routines(source,names):
    return '\n'.join(re.search(r'(?ms)^(function|sub) '+name+r'\(.*?^end \1',source).group() for name in names)
source=routines(view,['Live_Layout','Live_ApplyPreviewPref','Live_StopVideo'])+'\n'+routines(prefs,['Iptv_SizeSpec'])+'\n'+routines(util,['IsStr','IsBool','Str_Of','Bool_Of'])
runner=r'''
sub Main()
 m.prefs={size:"normal",nums:true,logos:true,names:true,twoLine:false,times:true,preview:true}
 m.win=7200 : m.mode="guide" : m.playingKey="channel" : m.builds=0
 m.dayLabel={} : m.infoTitle={} : m.infoLine={} : m.infoTrack={} : m.infoDesc={}
 m.previewFrame={} : m.previewHint={} : m.video={visible:true,content:{url:"fixture"}}
 m.prebufferTimer={control:"start"} : m.watchdog={control:"start"} : m.retryTimer={control:"start"}
 Live_Layout()
 if m.builds<>1 or m.infoW<>930 then print "FAIL initial layout"
 m.prefs.preview=false : Live_Layout()
 if m.previewFrame.visible or m.previewHint.visible or m.video.visible then print "FAIL preview window remains visible"
 if m.video.content<>invalid or m.playingKey<>"" or m.video.control<>"stop" then print "FAIL decoder retained after disabling preview"
 if m.prebufferTimer.control<>"stop" or m.watchdog.control<>"stop" or m.retryTimer.control<>"stop" then print "FAIL pending playback timers retained"
 if m.infoW<>1440 or m.builds<>1 then print "FAIL unnecessary row rebuild or header width"
 m.prefs.preview=true : Live_Layout()
 if not m.previewFrame.visible or not m.previewHint.visible or m.infoW<>930 then print "FAIL preview reenable layout"
 m.mode="watch" : m.video={visible:true,content:{url:"fixture"},control:"play"} : m.playingKey="channel"
 m.prefs.preview=false : Live_Layout()
 if not m.video.visible or m.video.control<>"play" or m.playingKey<>"channel" then print "FAIL fullscreen playback interrupted"
 Live_StopVideo()
 if m.video.visible then print "FAIL stopped video surface remains visible after fullscreen"
 print "Guide preview preference, decoder cleanup, timers, row reuse and fullscreen isolation passed"
end sub
sub Live_BuildRows()
 m.builds++
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-guide-preview-') as folder:
    p=Path(folder,'main.brs');p.write_text(source+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(p)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'fullscreen isolation passed' not in output:raise SystemExit('Guide preview preferences failed')
