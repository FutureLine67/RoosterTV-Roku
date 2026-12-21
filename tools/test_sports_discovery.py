"""Broadcast discovery retains eight owned channels and matches Android aliases."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of','ToInt'])
local=(root/'components/LocalDiscovery.brs').read_text(encoding='utf8').split("' A fixed path")[0]
runner='''
sub Main()
    m.pick="" : m.blocked={}
    p={stations:[],query:"",hidden:{},hiddenGroups:{},blocked:{},sportsGame:{id:"fixture",start:"2026-12-18T18:00Z",networks:["FOX"]}}
    state=LocalDiscovery_New(p) : category={lid:"provider",acct:"provider",cat:"80",label:"Sports",m3u:false}
    for i=0 to 19999
        LocalDiscovery_Keep(state,{k:"p:"+i.ToStr(),n:"Unrelated "+i.ToStr(),g:"Other"},category,p)
    end for
    if state.total<>0 then print "FAIL unrelated retained"
    for each name in ["FOX News","FOX Business","FOX Sports 1","FOX Sports 2","FOX Replay","##### FOX #####"]
        LocalDiscovery_Keep(state,{k:name,n:name,g:"Sports"},category,p)
    end for
    if state.total<>0 then print "FAIL excluded network retained"
    LocalDiscovery_Keep(state,{k:"AA",n:"KTVI FOX HD",g:"Sports"},category,p)
    LocalDiscovery_Keep(state,{k:"aa",n:"KTVI FOX SD",g:"Sports"},category,p)
    LocalDiscovery_Keep(state,{k:"AA",n:"KTVI FOX duplicate",g:"Sports"},category,p)
    if state.total<>2 then print "FAIL case identity or duplicate"
    for each row in state.sports.rows
        if row.state<>"plausible" or row.category.cat<>"80" then print "FAIL evidence or playback category"
    end for
    for i=0 to 999
        LocalDiscovery_Keep(state,{k:"feed:"+i.ToStr(),n:"FOX feed "+i.ToStr(),g:"Sports"},category,p)
    end for
    if state.total<>8 or state.sports.rows.Count()<>8 or state.sports.seen.Count()<>8 then print "FAIL retained bound"
    m.pick="last" : p.sportsGame.networks=["ESPN+"] : plus=LocalDiscovery_New(p)
    for i=0 to 30
        LocalDiscovery_Keep(plus,{k:i.ToStr(),n:"ESPN Plus "+i.ToStr(),g:"Sports"},category,p)
    end for
    LocalDiscovery_Keep(plus,{k:"last",n:"ESPN+ Last",g:"Sports"},category,p)
    LocalDiscovery_Keep(plus,{k:"base",n:"ESPN HD",g:"Sports"},category,p)
    if plus.total<>8 or plus.sports.rows[0].key<>"last" or plus.sports.rows[0].state<>"picked" then print "FAIL late manual pick"
    m.blocked={last:true} : p.hidden["private"]=true : p.hiddenGroups["Hidden"]=true : p.blocked["Locked"]=true
    denied=LocalDiscovery_New(p)
    for each c in [{k:"last",n:"ESPN+",g:"Sports"},{k:"private",n:"ESPN+",g:"Sports"},{k:"hidden",n:"ESPN+",g:"Hidden"},{k:"locked",n:"ESPN+",g:"Locked"}]
        LocalDiscovery_Keep(denied,c,category,p)
    end for
    if denied.total<>0 then print "FAIL wrong/hidden/PIN feed"
    p.sportsGame.networks=[] : empty=LocalDiscovery_New(p)
    if not LocalDiscovery_Done(empty) then print "FAIL missing broadcasts scans provider"
    print "Sports category discovery bounds, exclusions, picks, ownership metadata and visibility passed"
end sub
function St_Get(key,fallback)
    if Left(key,12)="rsSportPick_" then return m.pick
    if Left(key,13)="rsSportBlock_" then return m.blocked
    return fallback
end function
'''
with tempfile.TemporaryDirectory(prefix='roku-sports-discovery-') as folder:
    test=Path(folder)/'test.brs'
    test.write_text(helpers+'\n'+local+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs','--root',str(root),str(root/'components/StationMatcher.brs'),str(root/'components/RoosterMatch.brs'),str(root/'components/SportsDiscovery.brs'),str(test)],capture_output=True,text=True)
    output=result.stdout+result.stderr
    print(output)
    assert result.returncode==0 and 'FAIL' not in output and 'visibility passed' in output
