"""Execute actual RPC, sync error mapping, and retry dispatch in BrightScript."""
from pathlib import Path
import re,subprocess,tempfile,shutil
ROOT=Path(__file__).resolve().parents[1]
CODE=r'''
sub Main()
 m.response={code:503,json:invalid}
 rows=Nuvio_Rpc("sync_pull_profiles",{})
 if rows<>invalid or m.nuvioRpcStatus<>503 then print "FAIL RPC503 propagation"
 failure=Nuvio_Sync()
 if failure.code<>503 then print "FAIL sync status boundary"
 if Nuvio_ErrorReaction(failure)<>"sleepy" then print "FAIL maintenance"
 m.response={code:0,json:invalid}
 rows=Nuvio_Rpc("sync_pull_profiles",{})
 failure=Nuvio_SyncFailure("Message contains 503 but this is offline",m.nuvioRpcStatus)
 if Nuvio_ErrorReaction(failure)<>"nervous" then print "FAIL transport"
 m.response={code:500,json:invalid}
 failure=Nuvio_Sync()
 if failure.code<>500 or Nuvio_ErrorReaction(failure)<>"dizzy" then print "FAIL server error"
 m.response={code:200,json:{unexpected:"shape"}}
 rows=Nuvio_Rpc("sync_pull_profiles",{})
 failure=Nuvio_SyncFailure("Profiles malformed",m.nuvioRpcStatus)
 if Nuvio_ErrorReaction(failure)<>"dizzy" then print "FAIL unexpected"
 m.response={code:200,json:[{profile_index:9,name:"Original"}]}
 rows=Nuvio_Rpc("sync_pull_profiles",{})
 if type(rows)<>"roArray" or rows[0].name<>"Original" or m.nuvioRpcStatus<>200 then print "FAIL success contract"
 Sync_ShowError(Nuvio_SyncFailure("Unavailable",503))
 if m.cfg.reaction<>"sleepy" or m.handler<>"syncError" or m.cfg.items[0].id<>"retry" then print "FAIL recovery sheet"
 m.accountTask=invalid:m.starts=0:m.focus=0
 Sync_ErrorAction("retry")
 if m.starts<>1 then print "FAIL retry dispatch"
 m.accountTask={running:true}:m.pendingSync=false
 Sync_ErrorAction("retry")
 if m.starts<>1 or not m.pendingSync then print "FAIL duplicate request"
 Sync_ErrorAction("dismiss")
 if m.focus<>1 then print "FAIL dismiss focus"
 print "Finished error scenarios"
end sub
function Nuvio_Ensure()
 return true
end function
function St_Integrations()
 return {nuvioAccess:"fixture"}
end function
function Nuvio_Configured(integ)
 return true
end function
function St_ActiveProfile()
 return {id:"n9"}
end function
function St_SyncDirty(id)
 return []
end function
function Nuvio_Call(method,path,args)
 return m.response
end function
function ToInt(value,fallback)
 if value=invalid then return fallback
 return value
end function
function Str_Of(value)
 if value=invalid then return ""
 return value
end function
function L(value)
 return value
end function
sub hideBusy()
end sub
sub Sheet_Open(cfg,handler,data)
 m.cfg=cfg:m.handler=handler
end sub
sub startNuvioSync()
 m.starts=m.starts+1
end sub
sub focusCurrent()
 m.focus=m.focus+1
end sub
'''
for file,name in [('Account','Nuvio_Sync'),('Account','Nuvio_Rpc'),('Account','Nuvio_SyncFailure'),('Settings','Nuvio_ErrorReaction'),('Settings','Sync_ShowError'),('Settings','Sync_ErrorAction')]:
 s=(ROOT/'components'/f'{file}.brs').read_text(encoding='utf8')
 CODE+=re.search(r'(?ms)^(?:function|sub) '+name+r'\(.*?^end (?:function|sub)',s).group()+'\n'
with tempfile.TemporaryDirectory() as directory:
 p=Path(directory)/'errors.brs';p.write_text(CODE,encoding='utf8')
 r=subprocess.run([shutil.which('brs') or 'brs',str(p)],cwd=directory,capture_output=True,text=True)
 print(r.stdout,r.stderr)
 if r.returncode or 'FAIL' in r.stdout or 'Finished error scenarios' not in r.stdout:raise SystemExit(1)
