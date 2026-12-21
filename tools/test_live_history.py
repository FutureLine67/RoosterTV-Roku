"""Exercise production Roku history routines through the BrightScript interpreter."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
source=(root/'components/views/LiveScreen.brs').read_text(encoding='utf8')
functions='\n'.join(re.search(r'(?ms)^(function|sub) '+name+r'\(.*?^end \1',source).group() for name in ['Live_Recent','Live_AddRecent','Live_RecordPlayingHistory'])
runner=r'''
sub Main()
 m.store={} : m.pid="one" : m.historyPid="one" : m.historyRecordedKey=""
 m.mode="guide" : m.top={active:true} : m.video={state:"playing"}
 m.playingKey="news" : m.channel={n:"News",g:"Local"}
 Live_RecordPlayingHistory()
 if Live_Recent().Count()<>0 then print "FAIL preview recorded"
 m.mode="watch" : m.video.state="buffering"
 Live_RecordPlayingHistory()
 if Live_Recent().Count()<>0 then print "FAIL buffering recorded"
 m.video.state="error" : Live_RecordPlayingHistory()
 if Live_Recent().Count()<>0 then print "FAIL failed playback recorded"
 m.video.state="playing" : m.pid="two" : Live_RecordPlayingHistory()
 if Live_Recent().Count()<>0 then print "FAIL owner changed"
 m.pid="one" : Live_RecordPlayingHistory() : Live_RecordPlayingHistory()
 if Live_Recent().Count()<>1 or m.writes<>1 then print "FAIL playing not once"
 for i=1 to 35
  m.playingKey="channel"+i.ToStr() : Live_RecordPlayingHistory()
 end for
 rows=Live_Recent()
 if rows.Count()<>30 or rows[0]<>"channel35" or rows[29]<>"channel6" then print "FAIL thirty newest"
 m.playingKey="channel10" : Live_RecordPlayingHistory()
 rows=Live_Recent()
 if rows.Count()<>30 or rows[0]<>"channel10" then print "FAIL recency reorder"
 for each name in ["XXX feed","Adult feed","Pornography"]
  m.playingKey=name : m.channel.n=name : Live_RecordPlayingHistory()
 end for
 if Live_Recent()[0]<>"channel10" then print "FAIL adult recents"
 m.pid="two"
 if Live_Recent().Count()<>0 then print "FAIL profile leakage"
 print "Roku confirmed playback, preview/error/owner guards, adult exclusion and 30-entry history passed"
end sub
function St_ActiveProfile() as object
 return {id:m.pid}
end function
function St_Get(key as string,fallback as dynamic) as dynamic
 if m.store.DoesExist(key) then return m.store[key]
 return fallback
end function
sub St_Set(key as string,value as dynamic)
 m.store[key]=value
 if m.writes=invalid then m.writes=0
 m.writes=m.writes+1
end sub
function Str_Of(value as dynamic) as string
 if value=invalid then return ""
 return value
end function
function Live_PlayingChan() as dynamic
 return m.channel
end function
function Rs_PrefScope() as string
 return ""
end function
function Bool_Of(value as dynamic,fallback as boolean) as boolean
 if value=invalid then return fallback
 return value
end function
sub Live_AccountHistoryWatched(channel as object,addToRecent as boolean)
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-live-history-') as folder:
 p=Path(folder,'main.brs');p.write_text(functions+'\n'+runner,encoding='utf8')
 result=subprocess.run([shutil.which('brs') or 'brs',str(p)],capture_output=True,text=True)
 output=result.stdout+result.stderr;print(output)
 if result.returncode or 'FAIL' in output or '30-entry history passed' not in output:raise SystemExit('Roku history checks failed')
