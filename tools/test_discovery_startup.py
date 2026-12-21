"""Exercise source initialization and owner changes at account request boundaries."""
from pathlib import Path
import re,shutil,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
helpers=[]
for file,names in [('Util.brs',['IsStr','IsBool','Str_Of','Str_Any','Bool_Of','ToInt','Num_Whole']),('RoosterSync.brs',['Rs_PlaylistOwnerCurrent','Rs_SyncPlaylists']),('LocalDiscovery.brs',['LocalDiscovery_Run','LocalDiscovery_Owned'])]:
    source=(root/'components'/file).read_text(encoding='utf8')
    helpers.extend(re.search(r'(?ms)^function '+n+r'\(.*?^end function',source).group() for n in names)
runner=r'''
sub Main()
    p={profile:"one",scope:"account",stations:[],query:"",hiddenGroups:{},blocked:{}}
    Reset()
    answer=LocalDiscovery_Run(p)
    if not answer.ok or m.fetches<>1 or m.credentials<>1 or m.writes<>1 or m.reads<>1 then print "FAIL cold discovery source initialization"
    m.fetches=0 : m.credentials=0 : m.reads=0
    answer=LocalDiscovery_Run(p)
    if not answer.ok or m.fetches<>0 or m.credentials<>0 or m.reads<>1 then print "FAIL warm discovery requested account metadata"
    Reset() : m.change="list"
    answer=LocalDiscovery_Run(p)
    if answer.ok or m.writes<>0 or m.credentials<>0 or m.reads<>0 then print "FAIL owner changed after playlist request"
    Reset() : m.change="credentials"
    answer=LocalDiscovery_Run(p)
    if answer.ok or m.writes<>0 or m.reads<>0 then print "FAIL owner changed after credentials request"
    Reset() : m.scope="other"
    answer=Rs_SyncPlaylists(p)
    if answer.ok or m.fetches<>0 or m.writes<>0 then print "FAIL foreign owner entered sync"
    Reset() : m.signed=false
    answer=LocalDiscovery_Run(p)
    if not answer.ok or m.fetches<>0 then print "FAIL guest discovery requested account"
    print "Discovery startup and source ownership passed"
end sub
sub Reset()
    m.scope="account" : m.pid="one" : m.lists=[] : m.fetches=0 : m.credentials=0 : m.writes=0 : m.reads=0 : m.change="" : m.signed=true
end sub
function Iptv_Pid() as string
    return m.pid
end function
function Rs_PrefScope() as string
    return m.scope
end function
function Rs_SignedIn() as boolean
    return m.signed
end function
function Rs_PlaylistList() as object
    m.fetches++
    if m.change="list" then m.scope="other"
    return {ok:true,playlists:[{id:"provider",name:"Fixture",type:"m3u",enabled:true}]}
end function
function Rs_AccountPlaylists() as object
    m.credentials++
    if m.change="credentials" then m.pid="two"
    return {}
end function
sub Rs_ApplyPlaylistLogin(lst as object,creds as object,account as string)
end sub
function Iptv_Lists() as object
    return m.lists
end function
sub Iptv_SaveLists(lists as object)
    m.writes++ : m.lists=lists
end sub
function LocalDiscovery_New(p as object) as object
    return {matches:[],sports:{rows:[]},counts:[],search:[],priorities:{},limited:false}
end function
function LocalDiscovery_Done(state as object) as boolean
    return false
end function
function CalendarChannelDiscovery_SourceAllowed(state as object,lst as object) as boolean
    return true
end function
function LocalDiscovery_M3u(lst as object,meta as object,p as object,state as object) as boolean
    m.reads++
    return true
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-discovery-startup-') as folder:
    script=Path(folder,'main.brs');script.write_text('\n'.join(helpers)+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'Discovery startup and source ownership passed' not in output:raise SystemExit('Discovery startup failed')
