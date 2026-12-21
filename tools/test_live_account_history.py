"""Exercise Android history slots, conflict retries and owner-safe transport."""
from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','IsBool','Str_Of','Bool_Of'])
runner=r'''
sub Main()
 m.profile="p2" : m.scope="account2" : m.index=2 : m.writes=0 : m.reads=0 : m.conflicts=0 : m.changeOwner=false
 data={recent:{t:"str",v:"["+Chr(34)+"other-profile"+Chr(34)+"]"},recent_p2:{t:"str",v:"[]"},last_channel_p2:{t:"str",v:"old"},unknown:{t:"str",v:"keep"}}
 data.SetModeCaseSensitive() : data["Unknown"]={t:"str",v:"distinct"}
 changed=LiveHistory_Change(data,2,"source|id|News"+Chr(10)+"copy:Sports",true)
 if not changed.ok or changed.history.recent[0]<>"source|id|News" or changed.history.previous<>"old" then print "FAIL Android base identity and previous"
 if changed.data.recent.v<>data.recent.v or changed.data["Unknown"].v<>"distinct" or changed.data["unknown"].v<>"keep" then print "FAIL other profiles or unknown fields ";changed.data.recent.v;" U ";changed.data["Unknown"].v;" u ";changed.data["unknown"].v
 if data.last_channel_p2.v<>"old" then print "FAIL mutated input"
 for i=1 to 35
  changed=LiveHistory_Change(changed.data,2,"channel"+i.ToStr(),true)
 end for
 if changed.history.recent.Count()<>30 or changed.history.recent[29]<>"channel6" then print "FAIL newest thirty"
 adult=LiveHistory_Change(changed.data,2,"adult",false)
 if adult.history.recent[0]<>"channel35" or adult.history.last<>"adult" or adult.history.previous<>"channel35" then print "FAIL adult privacy"
 malformed={recent_p2:{t:"str",v:"not-json"}}
 if LiveHistory_Change(malformed,2,"key",true).ok then print "FAIL invalid data overwritten"
 m.setup={ok:true,revision:7,data:data}
 p={profile:m.profile,scope:m.scope,key:"source|id|News",addToRecent:true}
 m.conflicts=1
 result=LiveHistory_Run(p)
 if not result.ok or m.writes<>2 or m.reads<>2 then print "FAIL conflict retry"
 if m.saved.concurrent.v<>"keep remote" then print "FAIL conflict lost remote edit"
 if m.saved.last_channel_p2.v<>p.key or m.saved.recent.v<>data.recent.v then print "FAIL transport slot ownership"
 m.changeOwner=true : before=m.writes
 result=LiveHistory_Run(p)
 if result.ok or m.writes<>before then print "FAIL stale read wrote"
 m.scope="account2" : m.changeOwner=false : m.conflicts=3 : before=m.writes
 result=LiveHistory_Run(p)
 if result.ok or m.writes<>before+2 then print "FAIL unbounded conflicts"
 print "Roku account history slots, Android identities, privacy, conflict merge and owner guards passed"
end sub
function Rs_SignedIn() as boolean
 return true
end function
function Iptv_Pid() as string
 return m.profile
end function
function Rs_PrefScope() as string
 return m.scope
end function
function Rs_ProfileIndex() as integer
 return m.index
end function
function Rs_SetupGet() as object
 m.reads++
 if m.changeOwner then m.scope="other"
 return m.setup
end function
function Rs_Headers(auth as boolean) as object
 return {}
end function
function Rs_Base() as string
 return "https://fixture.invalid"
end function
function Rs_DeviceId() as string
 return "fixture"
end function
function Rs_Error(response as object,message as string) as string
 return message
end function
function Http_Request(method as string,url as string,headers as object,body as object,timeout as integer) as object
 m.writes++
 if body.baseRevision<>m.setup.revision then print "FAIL stale revision"
 if m.conflicts>0
  m.conflicts-- : m.setup.revision++ : m.setup.data.concurrent={t:"str",v:"keep remote"}
  return {code:409}
 end if
 m.saved=body.data
 return {code:200}
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-account-history-') as folder:
 p=Path(folder,'main.brs');p.write_text(helpers+'\n'+runner,encoding='utf8')
 result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/LiveHistory.brs'),str(p)],capture_output=True,text=True)
 output=result.stdout+result.stderr;print(output)
 if result.returncode or 'FAIL' in output or 'owner guards passed' not in output:raise SystemExit('Account history checks failed')
