"""Exercise the production station scorer and real guide matching path."""
from pathlib import Path
import re, shutil, subprocess, tempfile
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
view=(root/'components/views/LiveScreen.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of'])
for name in ['Live_LocalVisible','Live_LocalMatches','Live_LocalBatch','Live_LocalSearch']:
    helpers+='\n'+re.search(r'(?ms)^function '+name+r'\(.*?^end function',view).group()
cases='''sub Main()
rule=Stn_Rule({callsign:"KSDK-TV",number:"5",network:"NBC",city:"Saint Louis, MO"})
if Stn_Score(rule,"KSDK HD")<>110 then print "FAIL exact station"
if Stn_Score(rule,"NBC St Louis")<>84 then print "FAIL geography"
if Stn_Score(rule,"NBC Chicago")<>0 or Stn_Score(rule,"NBC")<>0 then print "FAIL national affiliate"
if Stn_Score(rule,"KSDKDT2")<>0 then print "FAIL unrelated subchannel"
rule=Stn_Rule({callsign:"KSDK-TV",number:"5.2",network:"MeTV",sub:true})
if Stn_Score(rule,"KSDKDT2")<>150 or Stn_Score(rule,"KSDK HD")<>0 then print "FAIL subchannel rule"
rule=Stn_Rule({callsign:"KXXX",network:"Independent",city:"St Louis"})
if Stn_Score(rule,"Independent St Louis")<>0 then print "FAIL generic network"
m.keyIndex={fixture:0}
m.all=[{k:"city",n:"NBC",g:"St Louis"},{k:"exact",n:"KSDK HD",g:"Local"},{k:"wrong",n:"KSDKDT2",g:"Local"},{k:"hidden",n:"KSDK NBC",g:"Local"},{k:"locked",n:"KSDK NBC",g:"Locked"}]
m.hidden={hidden:true} : m.hiddenGroups={} : m.locks={Locked:true} : m.unlocked={}
result=Live_LocalMatches({callsign:"KSDK-TV",number:"5",network:"NBC",city:"Saint Louis"})
if result.Count()<>2 or result[0].key<>"exact" or result[1].key<>"city" then print "FAIL real guide ranking or visibility"
m.unlocked.Locked=true
result=Live_LocalMatches({callsign:"KSDK-TV",number:"5",network:"NBC",city:"Saint Louis"})
if result.Count()<>3 or result[0].key<>"locked" then print "FAIL unlocked group"
m.all=[]
for i=0 to 249
    m.all.Push({k:i.ToStr(),n:"KSDK HD",g:"Local"})
end for
stations=[{callsign:"KSDK",network:"NBC",city:"St Louis",number:"5"},{callsign:"KMOV",network:"CBS",number:"4"}]
batch=Live_LocalBatch(stations,0)
if batch.next<>100 or batch.done or batch.hits.Count()<>100 then print "FAIL bounded matching batch"
batch=Live_LocalBatch(stations,200)
if batch.next<>250 or not batch.done or batch.hits.Count()<>50 then print "FAIL final matching batch"
search=Live_LocalSearch("KSDK",0)
if search.next<>200 or search.done or search.hits.Count()<>200 then print "FAIL bounded search batch"
search=Live_LocalSearch("KSDK",200)
if search.next<>250 or not search.done or search.hits.Count()<>50 then print "FAIL final search batch"
print "Station matching and guide integration checks passed"
end sub
function Live_Rec(index)
return m.all[index]
end function
function Live_Name(channel)
return channel.n
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-station-model-') as folder:
    runner=Path(folder,'main.brs');runner.write_text(cases+helpers,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/StationMatcher.brs'),str(runner)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'Station matching and guide integration checks passed' not in output:
        raise SystemExit('Station model checks failed')
