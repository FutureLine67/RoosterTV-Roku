"""Saved airing resolution preserves source, original case, pipes and collisions."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of','ToInt'])
iptv=(root/'components/Iptv.brs').read_text(encoding='utf8')
helpers+='\n'+re.search(r'(?ms)^function Iptv_Clean\(.*?^end function',iptv).group()
local=(root/'components/LocalDiscovery.brs').read_text(encoding='utf8').split("' A fixed path")[0]
runner='''
sub Main()
    p={stations:[],query:"",hidden:{},hiddenGroups:{},blocked:{},calendarTarget:{key:"",calendarChannel:"provider||Station#3"}}
    state=LocalDiscovery_New(p) : category={lid:"acct_provider",acct:"provider",cat:"80",label:"Local",m3u:false}
    if CalendarChannelDiscovery_SourceAllowed(state,{id:"acct_other",acct:"other"}) then print "FAIL other source accepted"
    if not CalendarChannelDiscovery_SourceAllowed(state,{id:"acct_provider",acct:"provider"}) then print "FAIL original source rejected"
    LocalDiscovery_Keep(state,{k:"acct_provider:s0",n:"Station#2",g:"Local",e:""},category,p)
    LocalDiscovery_Keep(state,{k:"acct_provider:s1",n:"Station",g:"Local",e:""},category,p)
    if LocalDiscovery_Done(state) then print "FAIL premature duplicate resolution"
    LocalDiscovery_Keep(state,{k:"acct_provider:s2",n:"Station",g:"Local",e:""},category,p)
    if not LocalDiscovery_Done(state) or state.calendar.resolved.key<>"acct_provider:s2" then print "FAIL duplicate/suffix collision"
    p.calendarTarget={calendarChannel:"provider|guide|news|local"} : names=LocalDiscovery_New(p)
    LocalDiscovery_Keep(names,{k:"acct_provider:s3",n:"News|Local",e:"guide",g:"Local"},category,p)
    if names.calendar.resolved<>invalid then print "FAIL original case ignored"
    LocalDiscovery_Keep(names,{k:"acct_provider:s4",n:"news|local",e:"wrong",g:"Local"},category,p)
    if names.calendar.resolved<>invalid then print "FAIL guide ID ignored"
    LocalDiscovery_Keep(names,{k:"acct_provider:s5",n:"news|local",e:"guide",g:"Local"},category,p)
    if names.calendar.resolved.key<>"acct_provider:s5" or names.calendar.resolved.category.cat<>"80" then print "FAIL original case, pipes or playback category"
    p.calendarTarget={key:"acct_provider:direct"} : exact=LocalDiscovery_New(p)
    if CalendarChannelDiscovery_SourceAllowed(exact,{id:"provider",acct:"provider"}) then print "FAIL wrong playback source prefix"
    LocalDiscovery_Keep(exact,{k:"acct_provider:direct",n:"Exact",g:"Local"},category,p)
    if exact.calendar.resolved.key<>"acct_provider:direct" then print "FAIL exact playback key"
    p.calendarTarget={calendarChannel:"provider||Station#1000"} : bounded=LocalDiscovery_New(p)
    for i=0 to 199
        LocalDiscovery_Keep(bounded,{k:"acct_provider:"+i.ToStr(),n:"Station",g:"Local"},category,p)
    end for
    if bounded.calendar.hits.Count()<>150 or not bounded.calendar.limited or not LocalDiscovery_Done(bounded) or bounded.calendar.resolved<>invalid then print "FAIL bounded unresolved collisions"
    p.calendarTarget={calendarChannel:"provider||Hidden"} : p.hidden["private"]=true : hidden=LocalDiscovery_New(p)
    LocalDiscovery_Keep(hidden,{k:"private",n:"Hidden",g:"Local"},category,p)
    if hidden.calendar.resolved<>invalid then print "FAIL hidden channel"
    print "Saved Calendar channel source, case, pipe, duplicate suffix and bounded resolution passed"
end sub
'''
with tempfile.TemporaryDirectory(prefix='roku-calendar-channel-') as folder:
    test=Path(folder)/'test.brs'
    test.write_text(helpers+'\n'+local+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs','--root',str(root),str(root/'components/StationMatcher.brs'),str(root/'components/GuideCalendarKeys.brs'),str(root/'components/CalendarChannelDiscovery.brs'),str(test)],capture_output=True,text=True)
    output=result.stdout+result.stderr
    print(output)
    assert result.returncode==0 and 'FAIL' not in output and 'resolution passed' in output
