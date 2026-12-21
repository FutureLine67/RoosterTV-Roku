"""Account-backed category playback must use the existing ticket resolver."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf-8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Str_Any','ToInt','Bool_Of'])
iptv=(root/'components/Iptv.brs').read_text(encoding='utf-8')
functions='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',iptv).group() for name in ['Iptv_Server','Iptv_GroupPack'])
runner='''
sub Main()
    m.lists=[{id:"acct_provider",acct:"provider",type:"xtream",server:"",user:"",pass:""}]
    result=Iptv_GroupPack("acct_provider","80","Local","provider")
    if result.channels.Count()<>1 or result.channels[0].u<>"rstv:provider:77:live" then print "FAIL account ticket marker"
    if result.channels[0].k<>"acct_provider:77" then print "FAIL source/stream identity"
    m.fail=true : result=Iptv_GroupPack("acct_provider","80","Local","provider")
    if result.channels.Count()<>0 then print "FAIL failed account category retained stale channels"
    m.fail=false
    m.lists=[{id:"direct",type:"xtream",server:"https://provider.test",user:"fixture-user",pass:"fixture-password"}]
    result=Iptv_GroupPack("direct","80","Local","")
    if result.channels[0].u<>"https://provider.test/live/fixture-user/fixture-password/77.m3u8" then print "FAIL direct provider compatibility"
    print "Category account ticket markers, exact channel identity and direct playback compatibility passed"
end sub
function Iptv_All() as object
    return m.lists
end function
function Iptv_MaxChannels() as integer
    return 20000
end function
function Iptv_Pack(value as object) as object
    return value
end function
function Iptv_Api(lst as object) as string
    return "https://provider.test/player_api.php"
end function
function Iptv_M3uPack(lst as object,group as string) as object
    return []
end function
function Rs_Catalog(acct as string,kind as string,action as string,params as string) as object
    if params<>"category_id=80" then print "FAIL unfiltered category request"
    return FixtureReply()
end function
function Iptv_Fetch(url as string,timeout as integer) as object
    return FixtureReply()
end function
function FixtureReply() as object
    if m.fail=true then return {ok:false,code:503,body:""}
    return {ok:true,code:200,body:FormatJson([{stream_id:77,category_id:"80",name:"Fixture TV"},{stream_id:78,category_id:"other",name:"Foreign category"}])}
end function
sub Task_Yield(count as integer,interval as integer)
end sub
'''
with tempfile.TemporaryDirectory(prefix='roku-group-playback-') as folder:
    test=Path(folder)/'test.brs';test.write_text(helpers+'\n'+functions+'\n'+runner,encoding='utf-8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(test)],capture_output=True,text=True)
    print(result.stdout,end='');print(result.stderr,end='')
    assert result.returncode==0 and 'FAIL' not in result.stdout and 'compatibility passed' in result.stdout
