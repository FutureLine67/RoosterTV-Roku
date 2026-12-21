"""Compact Local matching stays bounded before SceneGraph ever sees results."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf-8')
names=['IsStr','IsBool','Str_Of','Bool_Of','ToInt']
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in names)
source=(root/'components/LocalDiscovery.brs').read_text(encoding='utf-8')
pure=source[:source.index("' A fixed path")]
runner='''
sub Main()
    if not LocalDiscovery_Owned({profile:"n1",scope:"fixture"}) then print "FAIL active owner rejected"
    if LocalDiscovery_Owned({profile:"n2",scope:"fixture"}) or LocalDiscovery_Owned({profile:"n1",scope:"other"}) then print "FAIL foreign profile/account accepted"
    station={callsign:"KMOV",number:"4",network:"CBS",city:"St Louis, MO"}
    p={stations:[station],query:"",hidden:{},hiddenGroups:{},blocked:{}}
    state=LocalDiscovery_New(p) : category={lid:"provider",acct:"provider",cat:"80",label:"Local",m3u:false}
    for i=0 to 19999
        LocalDiscovery_Keep(state,{k:"provider:"+i.ToStr(),n:"Unrelated "+i.ToStr(),g:"Other"},category,p)
    end for
    if state.total<>0 then print "FAIL retained unrelated lineup"
    LocalDiscovery_Keep(state,{k:"provider:AA",n:"KMOV CBS HD",g:"St Louis"},category,p)
    LocalDiscovery_Keep(state,{k:"provider:aa",n:"KMOV CBS SD",g:"St Louis"},category,p)
    LocalDiscovery_Keep(state,{k:"provider:AA",n:"KMOV CBS duplicate",g:"St Louis"},category,p)
    if state.total<>2 then print "FAIL case-sensitive identity or duplicate"
    for i=0 to 999
        LocalDiscovery_Keep(state,{k:"provider:local"+i.ToStr(),n:"KMOV CBS feed "+i.ToStr(),g:"St Louis"},category,p)
    end for
    if state.total<>150 or state.matches[0].Count()<>150 or state.seen[0].Count()<>150 or state.counts[0]<>150 or not state.limited then print "FAIL per-station bound"
    if state.matches[0][0].category.cat<>"80" or state.matches[0][0].category.acct<>"provider" then print "FAIL playback context"
    if not state.priorities.DoesExist(FormatJson(["provider","80"])) then print "FAIL known-category search priority"
    p.hidden["private"]=true : p.hiddenGroups["Hidden"]=true : p.blocked["Locked"]=true
    p.query="Search feed" : found=LocalDiscovery_New(p)
    LocalDiscovery_Keep(found,{k:"private",n:"Search feed",g:"Local"},category,p)
    LocalDiscovery_Keep(found,{k:"hidden",n:"Search feed",g:"Hidden"},category,p)
    LocalDiscovery_Keep(found,{k:"locked",n:"Search feed",g:"Locked"},category,p)
    if found.search.Count()<>0 then print "FAIL hidden or locked feed"
    for i=0 to 999
        LocalDiscovery_Keep(found,{k:"provider:"+i.ToStr(),n:"Search feed "+i.ToStr(),g:"Local"},category,p)
    end for
    if found.search.Count()<>150 or found.searchSeen.Count()<>150 or not LocalDiscovery_Done(found) then print "FAIL search bound"
    many=[]
    for i=0 to 39
        many.Push({callsign:"KTEST"+i.ToStr(),number:"4",network:"CBS",city:"Fixture"})
    end for
    p.query="" : p.stations=many : bulk=LocalDiscovery_New(p)
    for i=0 to 39
        for j=0 to 150
            LocalDiscovery_Keep(bulk,{k:"p:"+i.ToStr()+":"+j.ToStr(),n:"KTEST"+i.ToStr()+" CBS "+j.ToStr(),g:"Local"},category,p)
        end for
    end for
    if bulk.total>3000 or not bulk.limited then print "FAIL total retained bound"
    print "Local category discovery matching, identities, visibility and retained/search bounds passed"
end sub
function Iptv_Pid() as string
    return "n1"
end function
function Rs_PrefScope() as string
    return "fixture"
end function
'''
with tempfile.TemporaryDirectory(prefix='roku-local-discovery-') as folder:
    test=Path(folder)/'test.brs'
    test.write_text(helpers+'\n'+(root/'components/StationMatcher.brs').read_text(encoding='utf-8')+'\n'+pure+'\n'+runner,encoding='utf-8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(test)],capture_output=True,text=True)
    print(result.stdout,end='');print(result.stderr,end='')
    assert result.returncode==0 and 'FAIL' not in result.stdout and 'bounds passed' in result.stdout
