"""Exercise real category handoff/owner guards with the network boundary stubbed."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf-8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of','ToInt'])
source=(root/'components/views/LiveScreen.brs').read_text(encoding='utf-8')
functions='\n'.join(re.search(r'(?ms)^sub '+name+r'\(.*?^end sub',source).group() for name in ['Live_PlayCategory','Live_CategoryUnavailable','Live_CancelCategoryPlay'])+'\n'+re.search(r'(?ms)^function Live_ProfileChanged\(.*?^end function',source).group()
functions+='\n'+re.search(r'(?ms)^function Live_CategoryMode\(.*?^end function',source).group()
runner='''
sub Main()
    if Live_CategoryMode([{type:"m3u",on:true}],invalid) then print "FAIL ordinary M3U mode changed"
    if not Live_CategoryMode([{type:"m3u",on:true}],{category:{m3u:true}}) then print "FAIL cold M3U handoff has no category callback"
    if not Live_CategoryMode([{type:"xtream",on:true}],invalid) then print "FAIL Xtream category mode"
    if Live_CategoryMode([{type:"xtream",on:false}],invalid) then print "FAIL disabled Xtream category mode"
    m.top={} : m.cats=[{lid:"acct_provider",acct:"provider",cat:"80",label:"Local"}]
    m.hiddenGroups={} : m.locks={} : m.unlocked={}
    m.keyIndex={channel:0} : m.catSelection={lid:"acct_provider",cat:"80"} : m.loaded=true
    cmd={key:"channel",profile:"n1",scope:"account",category:{lid:"acct_provider",cat:"80",acct:"untrusted"}}
    Live_PlayCategory(cmd)
    if m.played<>"channel" or m.groupIdx<>2 or not m.applied then print "FAIL loaded category reuse"
    m.played=invalid : m.keyIndex={} : m.fetched=invalid
    Live_PlayCategory(cmd)
    if m.pendingPlay<>"channel" or m.pendingPlayOwner.scope<>"account" or not m.pendingPlayOwner.category then print "FAIL queued category owner"
    if m.fetched.cat.acct<>"provider" then print "FAIL handoff trusted caller account instead of current categories"
    m.pendingPlay=invalid : m.pendingPlayOwner=invalid : m.fetched=invalid
    cmd.scope="other" : Live_PlayCategory(cmd)
    if m.pendingPlay<>invalid or m.fetched<>invalid then print "FAIL foreign account"
    cmd.scope="account" : cmd.profile="n2" : Live_PlayCategory(cmd)
    if m.pendingPlay<>invalid or m.fetched<>invalid then print "FAIL foreign profile"
    cmd.profile="n1" : m.hiddenGroups={Local:true} : Live_PlayCategory(cmd)
    if m.top.event.action<>"localUnavailable" or m.fetched<>invalid then print "FAIL hidden category"
    m.hiddenGroups={} : m.locks={Local:true} : m.top.event=invalid : Live_PlayCategory(cmd)
    if m.top.event.action<>"localUnavailable" or m.fetched<>invalid then print "FAIL locked category"
    cmd.client="sports" : Live_PlayCategory(cmd)
    if m.top.event.action<>"sportsUnavailable" then print "FAIL Sports retry destination"
    cmd.client="local"
    m.locks={} : m.cats=[] : m.reloaded=false : m.top.event=invalid
    Live_PlayCategory(cmd)
    if not m.reloaded or m.pendingCategory.key<>"channel" then print "FAIL missing category metadata refresh"
    m.reloaded=false : m.pendingCategory=invalid : Live_PlayCategory(cmd,false)
    if m.reloaded or m.top.event.action<>"localUnavailable" then print "FAIL unbounded missing-category retry"
    m.loadedPid="old" : m.pendingCategory=cmd : m.pendingPlay="channel" : m.pendingPlayOwner={category:true} : m.reloaded=false
    if not Live_ProfileChanged() or m.pendingCategory<>invalid or m.pendingPlay<>invalid or m.pendingPlayOwner<>invalid then print "FAIL profile keeps pending playback"
    if not m.reloaded then print "FAIL new profile load"
    m.pendingCategory=invalid : m.pendingPlay="channel" : m.pendingPlayOwner={category:true,client:"sports"} : m.loading=true : m.status={visible:true}
    Live_CancelCategoryPlay("local")
    if m.pendingPlay<>"channel" or not m.loading then print "FAIL another section cancelled Sports handoff"
    Live_CancelCategoryPlay("sports")
    if m.pendingPlay<>invalid or m.pendingPlayOwner<>invalid or m.loading or m.status.visible then print "FAIL Sports handoff cancellation"
    m.pendingCategory={client:"calendar"} : m.loading=true
    Live_CancelCategoryPlay("sports")
    if m.pendingCategory=invalid then print "FAIL another section cancelled Calendar handoff"
    Live_CancelCategoryPlay("calendar")
    if m.pendingCategory<>invalid or m.loading then print "FAIL Calendar metadata cancellation"
    print "Category handoff source ownership, cache reuse, hidden/PIN guards and profile cancellation passed"
end sub
function Iptv_Pid() as string
    return "n1"
end function
function Rs_PrefScope() as string
    return "account"
end function
function St_ActiveProfile() as object
    return {id:"n1"}
end function
sub Live_ApplyGroup(reset as boolean)
    m.applied=true
end sub
sub Live_PlayKey(key as string)
    m.played=key
end sub
sub Live_LoadCat(group as object,force as boolean)
    m.fetched=group
end sub
sub Live_Load(force as boolean)
    m.reloaded=true
end sub
sub Live_ClearAll()
end sub
sub Live_PrefsLoad()
end sub
sub Live_Layout()
end sub
sub Live_FavLoad()
end sub
'''
with tempfile.TemporaryDirectory(prefix='roku-category-handoff-') as folder:
    test=Path(folder)/'test.brs';test.write_text(helpers+'\n'+functions+'\n'+runner,encoding='utf-8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(test)],capture_output=True,text=True)
    print(result.stdout,end='');print(result.stderr,end='')
    assert result.returncode==0 and 'FAIL' not in result.stdout and 'cancellation passed' in result.stdout
