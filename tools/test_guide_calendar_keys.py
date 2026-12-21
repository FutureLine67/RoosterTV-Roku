"""Check Android-compatible guide airing keys without provider credentials."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','Str_Of'])
runner=r'''
sub Main()
    lists=[{id:"acct_provider",acct:"provider"},{id:"acct_provider:child",acct:"other"}]
    rows=[Row("acct_provider:s0","Station#2",""),Row("acct_provider:s1","Station",""),Row("acct_provider:s2","Station",""),Row("acct_provider:child:s3","Station",""),Row("acct_provider:s4","News|Local","guide"),Row("acct_provider:s5","news|local","guide")]
    if GuideCalendar_Source("acct_provider:child:s3",lists)<>"other" then print "FAIL longest source prefix"
    a=GuideCalendar_Find(rows,lists,"acct_provider:s2","")
    if a.canonical<>"provider||Station#3" then print "FAIL Android suffix collision"
    b=GuideCalendar_Find(rows,lists,"","provider||Station#3")
    if b.key<>"acct_provider:s2" then print "FAIL duplicate round trip"
    if GuideCalendar_Find(rows,lists,"","other||Station").key<>"acct_provider:child:s3" then print "FAIL provider identity"
    if GuideCalendar_Find(rows,lists,"","provider|guide|news|local").key<>"acct_provider:s5" then print "FAIL original case or pipe name"
    if GuideCalendar_Find(rows,lists,"","acct_provider|guide|News|Local").key<>"acct_provider:s4" then print "FAIL legacy local source alias"
    if GuideCalendar_Find(rows,lists,"","unknown|guide|News|Local").key<>"" then print "FAIL unknown source matched"
    recent=GuideCalendar_MapKeys(rows,lists,["provider||Station#3","other||Station","acct_provider|guide|News|Local","provider|guide|news|local","unknown|guide|News|Local"])
    if FormatJson(recent)<>FormatJson(["acct_provider:s2","acct_provider:child:s3","acct_provider:s4","acct_provider:s5"]) then print "FAIL bulk identity or remote order"
    if GuideCalendar_LegacyFind(rows,lists,"unknown|guide|News|Local")<>"" then print "FAIL ambiguous legacy source matched"
    unique=[Row("acct_provider:s4","News|Local","guide")]
    if GuideCalendar_LegacyFind(unique,lists,"removed|guide|News|Local")<>"acct_provider:s4" then print "FAIL unique legacy loaded-source compatibility"
    if GuideCalendar_LegacyFind(unique,lists,"provider|wrong|News|Local")<>"" then print "FAIL known source used legacy fallback"
    if GuideCalendar_LegacyFind(unique,lists,"removed|wrong|News|Local")<>"" then print "FAIL legacy fallback ignored guide ID"
    hint={source:"provider",guide:"guide"}
    if GuideCalendar_Find(rows,lists,"acct_provider:s4","",hint).canonical<>"provider|guide|News|Local" then print "FAIL focused guide hint"
    bulk=[]
    for i=0 to 19999
        bulk.Push(Row("acct_provider:"+i.ToStr(),"Station "+i.ToStr(),"guide"+i.ToStr()))
    end for
    timer=CreateObject("roTimespan") : timer.Mark()
    found=GuideCalendar_Find(bulk,lists,"acct_provider:19999","",{source:"provider",guide:"guide19999"})
    if found.canonical<>"provider|guide19999|Station 19999" then print "FAIL large loaded playlist"
    print "Guide key 20000-row host check milliseconds: ";timer.TotalMilliseconds()
    requested=[]
    for i=19999 to 19970 step -1
        requested.Push("provider|guide"+i.ToStr()+"|Station "+i.ToStr())
    end for
    timer.Mark()
    recent=GuideCalendar_MapKeys(bulk,lists,requested)
    if recent.Count()<>30 or recent[0]<>"acct_provider:19999" or recent[29]<>"acct_provider:19970" then print "FAIL bounded bulk Recent"
    print "Thirty Guide keys in one 20000-row pass milliseconds: ";timer.TotalMilliseconds()
    print "Guide Calendar source, case, duplicate and pipe keys passed"
end sub
function Row(key as string,name as string,epg as string) as string
    return [key,name,"group","logo","url",epg,""].Join(Chr(9))
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-guide-calendar-keys-') as folder:
    script=Path(folder,'main.brs');script.write_text(helpers+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/GuideCalendarKeys.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'pipe keys passed' not in output:raise SystemExit('Guide Calendar keys failed')
