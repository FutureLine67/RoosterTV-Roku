"""Selecting an ended channel restarts it without interrupting an active preview."""
from pathlib import Path
import re, shutil, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
source = (root / 'components/views/LiveWatch.brs').read_text(encoding='utf8')
function = re.search(r'(?ms)^sub Watch_Start\(.*?^end sub', source).group()
runner = '''
sub Main()
    m.sel=0 : m.playingKey="station" : m.top={}
    m.previewTimer={} : m.guideGroup={} : m.watch={} : m.watchMsg={}
    for each state in ["finished","stopped","error","playing","buffering"]
        m.video={content:{},state:state,hasField:NoField} : m.started=false
        Watch_Start()
        shouldStart=state="finished" or state="stopped" or state="error"
        if m.started<>shouldStart then print "FAIL restart for ";state
    end for
    m.video={content:invalid,state:"none",hasField:NoField} : m.started=false
    Watch_Start()
    if not m.started then print "FAIL missing content"
    m.video={content:{},state:"playing",hasField:NoField} : m.started=false : m.playingKey="other"
    Watch_Start()
    if not m.started then print "FAIL different channel"
    print "Watch restart and active preview reuse passed"
end sub
function NoField(name as string) as boolean
    return false
end function
function Live_Chan(index as integer) as object
    return {k:"station"}
end function
sub Screen_Apply(video as object,mode as string,force as boolean)
end sub
function Screen_Mode(kind as string) as string
    return "fit"
end function
sub Live_PlayChannel(channel as object,preview as boolean)
    m.started=true
end sub
sub Live_AskGuide()
end sub
sub Watch_ShowBar()
end sub
sub Live_RecordPlayingHistory()
end sub
'''
with tempfile.TemporaryDirectory(prefix='roku-watch-restart-') as folder:
    test=Path(folder)/'test.brs'
    test.write_text(function+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(test)],capture_output=True,text=True)
    print(result.stdout,end=''); print(result.stderr,end='')
    assert result.returncode==0 and 'FAIL' not in result.stdout and 'reuse passed' in result.stdout
