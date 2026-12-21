"""Exercise production Calendar preference reducers and guarded setup writes."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of'])
for file,names in [('components/tasks/IptvTask.brs',['CalendarAiringEntry','CalendarSeconds']),('components/views/ProgrammeCalendar.brs',['Cal_MenuTarget']),('components/CalendarDates.brs',['Cal_String']),('components/GuideCalendarUi.brs',['GuideCalendarHasAiring','GuideCalendarLabel'])]:
    text=(root/file).read_text(encoding='utf8')
    helpers+='\n'+'\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',text).group() for name in names)
runner=r'''
sub Main()
    m.profile="p2" : m.scope="account|p2" : m.index=2 : m.auth=true : m.writes=0 : m.code=200 : m.changeProfile=false : m.store={}
    m.setup={ok:true,revision:7,data:{other:{t:"str",v:"keep"},calendar_follows:{t:"str",v:"[]"},calendar_follows_p2:{t:"str",v:FormatJson([{id:"air|saved",type:"airing"}])},calendar_hidden_shows_p2:{t:"str",v:FormatJson([{id:"tt1",name:"One"},{id:"tt2",name:"Two"}])}}}
    m.setup.data.SetModeCaseSensitive() : m.setup.data["Other"]={t:"str",v:"distinct"}
    p={profile:m.profile,scope:m.scope,action:"bell",target:{id:"tt1",type:"series",name:"One"}}
    read=CalPrefs_Read(p)
    if not read.ok or read.preferences.follows.Count()<>1 or read.preferences.hidden.Count()<>2 then print "FAIL profile decoding"
    if not read.preferences.hideSpoilers or read.preferences.hideWatched then print "FAIL Calendar flag defaults"
    toggled=CalPrefs_Change(read.preferences,"hideSpoilers",{value:false},1797616800)
    encoded=CalPrefs_Encoded(m.setup.data,toggled,2)
    if CalPrefs_State(encoded,2).hideSpoilers or not CalPrefs_State(encoded,1).hideSpoilers then print "FAIL profile spoiler flag encoding"
    if encoded.calendar_hide_spoilers_p2.t<>"b" or encoded.calendar_follows_p2.v<>m.setup.data.calendar_follows_p2.v then print "FAIL boolean wrapper or unrelated follows"
    toggled=CalPrefs_Change(read.preferences,"hideWatched",{value:true},1797616800)
    if not CalPrefs_State(CalPrefs_Encoded(m.setup.data,toggled,2),2).hideWatched then print "FAIL unwatched flag encoding"
    edited=CalPrefs_Change(read.preferences,"bell",p.target,1797616800)
    if not edited.ok or not CalPrefs_Has(edited.follows,"tt1") or CalPrefs_Has(edited.hidden,"tt1") then print "FAIL bell unhide"
    if edited.follows[0].type<>"airing" or read.preferences.follows.Count()<>1 then print "FAIL saved airing or immutable edit"
    if edited.follows[1].at<>1797616800000# then print "FAIL millisecond timestamp precision"
    off=CalPrefs_Change(edited,"bell",p.target,1797616800)
    if off.follows.Count()<>1 or off.fields.Count()<>1 then print "FAIL remove bell"
    result=CalPrefs_Edit(p)
    if not result.ok or m.writes<>1 then print "FAIL setup edit"
    if m.saved.baseRevision<>7 or m.saved.data["other"].v<>"keep" or m.saved.data.calendar_follows.v<>"[]" then print "FAIL revision or unrelated fields"
    if m.saved.data["Other"].v<>"distinct" or m.saved.data["other"].v<>"keep" then print "FAIL opaque setup key case"
    roundTrip=CalPrefs_State(m.saved.data,2)
    if roundTrip.follows.Count()<>2 or roundTrip.hidden.Count()<>1 then print "FAIL encoded JSON rows"
    airing={id:"air|provider|station|Station|1797616800000",type:"airing",name:"Movie",ch:"provider|station|Station",chName:"Station",start:1797616800000#,stop:1797620400000#}
    entry=CalendarAiringEntry(airing)
    target=Cal_MenuTarget(entry)
    if entry.time<>1797616800 or entry.calendarChannel<>airing.ch or entry.type<>"airing" or target.id<>airing.id or target.type<>"airing" then print "FAIL saved identity lost before options"
    if Cal_MenuTarget({type:"game",id:"sports"}).Count()<>0 then print "FAIL sports gained airing actions"
    saved=CalPrefs_Change(roundTrip,"airing",airing,1797616800)
    if not saved.ok or saved.follows.Count()<>3 or not CalPrefs_Has(saved.follows,"tt1") or saved.hidden.Count()<>1 then print "FAIL guide save preserves follows or hidden shows"
    repeated=CalPrefs_Change(saved,"airing",airing,1797616800)
    if repeated.follows.Count()<>3 or repeated.follows[2].start<>1797616800000# then print "FAIL guide save duplicate or timestamp"
    if not GuideCalendarHasAiring(saved,airing) or GuideCalendarHasAiring(roundTrip,airing) then print "FAIL Guide saved state"
    if GuideCalendarHasAiring({follows:[{id:airing.id,type:"series"}]},airing) then print "FAIL Guide wrong type"
    if GuideCalendarLabel({calendarSaved:true})<>"Remove from Calendar" then print "FAIL Guide remove label"
    if GuideCalendarLabel({calendarSaved:false})<>"Add to Calendar" then print "FAIL Guide add label"
    if GuideCalendarLabel({calendarSaved:true,calendarError:"Failed"})<>"Retry Calendar" then print "FAIL Guide retry label"
    removed=CalPrefs_Change(saved,"removeAiring",airing,1797616800)
    if not removed.ok then print "FAIL saved airing cannot be removed":return
    if removed.follows.Count()<>2 or CalPrefs_Has(removed.follows,airing.id) or not CalPrefs_Has(removed.follows,"tt1") then print "FAIL remove changed another follow"
    if saved.follows.Count()<>3 or removed.hidden.Count()<>1 then print "FAIL remove mutated input or hidden rows"
    again=CalPrefs_Change(removed,"removeAiring",airing,1797616800)
    if not again.ok or again.follows.Count()<>2 then print "FAIL removal retry is not idempotent"
    wrong=CalPrefs_Change(saved,"removeAiring",{id:"tt1",type:"airing"},1797616800)
    if wrong.ok then print "FAIL airing removal accepted series identity"
    airing.stop=airing.start
    if CalPrefs_Change(saved,"airing",airing,1797616800).ok then print "FAIL invalid airing interval"
    filtered=CalPrefs_Filter([{id:"tt2"},{content:"tt2",id:"episode"},{id:"tt1"}],roundTrip.hidden)
    if filtered.Count()<>1 or filtered[0].id<>"tt1" then print "FAIL hidden target filtering"
    m.code=409 : result=CalPrefs_Edit(p)
    if result.ok then print "FAIL conflict accepted"
    m.code=200 : m.changeProfile=true : before=m.writes
    if CalPrefs_Edit(p).ok or m.writes<>before then print "FAIL changed profile wrote setup"
    m.changeProfile=false : m.profile="p2"
    m.setup.data.calendar_follows_p2={t:"str",v:"broken"}
    if CalPrefs_Edit(p).ok or m.writes<>before then print "FAIL malformed follows overwritten"
    m.auth=false : m.profile="g1" : m.scope="local|g1" : m.index=1
    p={profile:m.profile,scope:m.scope,action:"bell",target:{id:"tt1",type:"series",name:"One"}}
    if not CalPrefs_Edit(p).ok then print "FAIL guest bell"
    p.action="hide"
    if not CalPrefs_Edit(p).ok or CalPrefs_Read(p).preferences.hidden.Count()<>1 then print "FAIL guest hide"
    airing.stop=airing.start+3600000#
    p.action="airing" : p.target=airing
    if not CalPrefs_Edit(p).ok then print "FAIL guest airing save"
    p.action="removeAiring"
    if not CalPrefs_Edit(p).ok or CalPrefs_Has(CalPrefs_Read(p).preferences.follows,airing.id) then print "FAIL guest airing removal"
    if not CalPrefs_Has(CalPrefs_Read(p).preferences.follows,"tt1") then print "FAIL guest removal changed series"
    m.profile="g2" : m.scope="local|g2" : p.profile=m.profile : p.scope=m.scope
    if CalPrefs_Read(p).preferences.follows.Count()<>0 then print "FAIL guest profile isolation"
    print "Calendar preferences, revision preservation, conflicts and profile guards passed"
end sub
function Iptv_Pid() as string
    return m.profile
end function
function Rs_PrefScope() as string
    return m.scope
end function
function Rs_ProfileIndex() as integer
    return m.index
end function
function Rs_SignedIn() as boolean
    return m.auth
end function
function Rs_SetupGet() as object
    if m.changeProfile then m.profile="p3"
    return m.setup
end function
function St_Get(key as string,fallback as dynamic) as dynamic
    if m.store.DoesExist(key) then return m.store[key]
    return fallback
end function
sub St_Set(key as string,value as dynamic)
    m.store[key]=value
end sub
function Rs_Headers(auth as boolean) as object
    return {Authorization:"Bearer fixture"}
end function
function Rs_Base() as string
    return "https://example.test"
end function
function Rs_DeviceId() as string
    return "fixture"
end function
function Rs_Error(response as object,fallback as string) as string
    return fallback
end function
function Http_Request(method as string,url as string,headers as object,body as object,timeout as integer) as object
    m.writes++ : m.saved=body
    if method<>"PUT" or headers.Authorization<>"Bearer fixture" or timeout<>20000 then print "FAIL request contract"
    return {code:m.code,json:{revision:8}}
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-calendar-preferences-') as folder:
    script=Path(folder,'main.brs');script.write_text(helpers+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/CalendarPreferences.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'profile guards passed' not in output:raise SystemExit('Calendar preferences failed')
