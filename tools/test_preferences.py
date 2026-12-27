from pathlib import Path
import re,subprocess,tempfile,shutil
root=Path(__file__).resolve().parents[1]
code=r'''
sub Main()
 m.store={}:m.profile={id:"n9"}:m.scope="account-a-9":m.index=9:m.signed=true:m.puts=0:m.gets=0
 m.remote={sports_mine:{t:"str",v:"preserved"}}:m.revision=4:m.conflicts=0
 result=Rs_SetupSync()
 if not result.ok or m.puts<>1 then print "FAIL first seed"
 if not m.remote.DoesExist("roku_settings_9") or not m.remote.DoesExist("sports_mine") then print "FAIL scope merge"
 parsed=ParseJson(m.remote.roku_settings_9.v)
 parsed.future_root="preserve"
 parsed.settings.future_setting="preserve"
 m.remote.roku_settings_9=Rs_WrapStr(FormatJson(parsed))
 m.puts=0:result=Rs_SetupSync()
 if not result.ok or m.puts<>0 then print "FAIL clean writes"
 Iptv_SetPref("preview",false)
 dirty=St_Get("rsPrefDirty_"+m.scope,{})
 if not dirty.DoesExist("preview") then print "FAIL dirty mark"
 m.conflicts=1:result=Rs_SetupSync()
 if not result.ok or m.puts<>2 or not m.remote.DoesExist("new_key") then print "FAIL conflict refetch"
 parsed=ParseJson(m.remote.roku_settings_9.v)
 if parsed.settings.preview<>false then print "FAIL local value"
 if parsed.settings.future_setting<>"preserve" or parsed.future_root<>"preserve" then print "FAIL future setting"
 numeric=ParseJson("{""prebuffer"":4}")
 if not Rs_PrefValid("prebuffer",numeric.prebuffer) then print "FAIL parsed numeric"
 m.scope="other-account-9":m.puts=0
 if St_Get("rsPrefDirty_"+m.scope,{}).Count()<>0 then print "FAIL account boundary"
 m.index=1
 if Rs_PrefSlot()<>"roku_settings" then print "FAIL primary slot"
 m.index=9:m.scope="account-a-9"
 baseline=St_Get("rsPrefBase_"+m.scope,{})
 Iptv_SetPref("barSecs",10)
 parsed.settings.barSecs=15:m.remote.roku_settings_9=Rs_WrapStr(FormatJson(parsed))
 m.puts=0:result=Rs_SetupSync()
 if result.ok or m.puts<>0 then print "FAIL same field conflict"
 if St_Get("rsPrefDirty_"+m.scope,{}).Count()<>1 then print "FAIL lost conflict edit"
 parsed.settings.barSecs=6:parsed.settings.prebuffer=999
 m.remote.roku_settings_9=Rs_WrapStr(FormatJson(parsed))
 result=Rs_SetupSync()
 if result.ok or m.puts<>0 then print "FAIL invalid remote"
 m.signed=false:m.gets=0:result=Rs_SetupSync()
 if result.ok or m.gets<>0 then print "FAIL guest network"
 Iptv_SetPref("logos",false)
 if St_Get("rsPrefDirty_"+m.scope,{}).DoesExist("logos") then print "FAIL guest dirty"
 if Rs_PrefValid("pin","1234") or Rs_PrefValid("url","secret") then print "FAIL unknown field"
 print "Finished preference scenarios"
end sub
function St_Get(key,fallback)
 if m.store.DoesExist(key) then return m.store[key]
 return fallback
end function
sub St_Set(key,value)
 m.store[key]=value
end sub
function St_ActiveProfile()
 return m.profile
end function
function Rs_PrefScope()
 return m.scope
end function
function Rs_ProfileIndex()
 return m.index
end function
function Rs_SignedIn()
 return m.signed
end function
function Rs_SetupGet()
 m.gets=m.gets+1
 data={}
 for each key in m.remote
  data[key]=m.remote[key]
 end for
 return {ok:true,revision:m.revision,data:data}
end function
function Rs_SetupPut(data,revision)
 m.puts=m.puts+1
 if m.conflicts>0
  m.conflicts=m.conflicts-1:m.revision=m.revision+1
  m.remote.new_key={t:"str",v:"concurrent"}
  return {ok:false,code:409}
 end if
 if revision<>m.revision then print "FAIL stale revision"
 m.remote=data:m.revision=m.revision+1
 return {ok:true,revision:m.revision}
end function
function Str_Of(value)
 if value=invalid then return ""
 return value
end function
function Bool_Of(value,fallback)
 if value=invalid then return fallback
 return value
end function
function ToInt(value,fallback)
 if value=invalid then return fallback
 return value
end function
function IsStr(value)
 return type(value)="String" or type(value)="roString"
end function
'''
setup=(root/'components/RoosterSetup.brs').read_text()
setup=re.sub(r'(?ms)^function Rs_PrefScope\(.*?^end function','',setup)
code+='\n'+setup+'\n'+(root/'components/IptvPrefs.brs').read_text()
with tempfile.TemporaryDirectory() as tmp:
 p=Path(tmp)/'preferences.brs';p.write_text(code)
 r=subprocess.run([shutil.which('brs') or 'brs',str(p)],cwd=tmp,capture_output=True,text=True)
 print(r.stdout,r.stderr)
 if r.returncode or 'FAIL' in r.stdout or 'Finished preference scenarios' not in r.stdout:raise SystemExit(1)
