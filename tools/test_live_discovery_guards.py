"""Exercise real loaded-Guide entry points before task discovery/handoff."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of'])
view=(root/'components/views/LiveScreen.brs').read_text(encoding='utf8')
functions='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',view).group() for name in ['Live_MatchGame','Live_CalendarChannel','Live_LocalDiscoveryInfo'])
runner='''
sub Main()
    m.changed=false : m.guardCalls=0
    m.hidden={hidden:true} : m.hiddenGroups={Private:true} : m.locks={Locked:true} : m.unlocked={}
    m.rows=[{k:"visible",n:"FOX",g:"Local"},{k:"hidden",n:"FOX",g:"Local"},{k:"private",n:"FOX",g:"Private"},{k:"locked",n:"FOX",g:"Locked"}]
    m.keyIndex={visible:0,hidden:1,private:2,locked:3}
    result=Live_MatchGame({})
    if result.matches.Count()<>1 or result.matches[0].key<>"visible" then print "FAIL loaded hidden/PIN channel suggestions"
    m.unlocked.Locked=true : result=Live_MatchGame({})
    if result.matches.Count()<>2 then print "FAIL unlocked group remains unavailable"
    m.changed=true : result=Live_MatchGame({})
    if result.matches.Count()<>0 then print "FAIL old profile's loaded channels"
    m.changed=false : m.all=[["acct_provider:s1","News|Local","Local","","","guide"].Join(Chr(9))] : m.keyIndex={"acct_provider:s1":0}
    target={calendarChannel:"provider|guide|News|Local"}
    if Live_CalendarChannel(target).key<>"acct_provider:s1" then print "FAIL loaded canonical handoff"
    m.hidden["acct_provider:s1"]=true
    if Live_CalendarChannel(target).key<>"" then print "FAIL hidden saved channel"
    m.hidden={} : m.changed=true
    if Live_CalendarChannel(target).key<>"" then print "FAIL saved channel from old profile"
    info=Live_LocalDiscoveryInfo()
    if not info.hidden.DoesExist("new-profile") or not info.lazy then print "FAIL discovery gets stale preferences"
    if m.guardCalls<>7 then print "FAIL discovery entry point skipped profile guard"
    print "Loaded Sports, saved Calendar and discovery profile/hidden/PIN guards passed"
end sub
function Live_ProfileChanged() as boolean
    m.guardCalls++
    if m.changed then m.hidden["new-profile"]=true
    return m.changed
end function
function Live_Rec(index as integer) as object
    return m.rows[index]
end function
function Live_Name(c as object) as string
    return c.n
end function
function Live_Progs(c as object) as object
    return []
end function
function Rs_MatchGame(event as object,channels as object,guide as object) as object
    return {matches:channels}
end function
function Iptv_Lists() as object
    return [{id:"acct_provider",acct:"provider",type:"xtream",on:true}]
end function
'''
with tempfile.TemporaryDirectory(prefix='roku-live-guards-') as folder:
    test=Path(folder)/'test.brs';test.write_text(helpers+'\n'+functions+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/GuideCalendarKeys.brs'),str(test)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    assert result.returncode==0 and 'FAIL' not in output and 'guards passed' in output
