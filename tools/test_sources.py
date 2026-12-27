"""Run source routing and playlist reconciliation against isolated Roku stores with brs."""
from pathlib import Path
import re
import subprocess
import tempfile

COMPONENTS = Path(__file__).resolve().parents[1] / "components"
CODE = """
sub Main()
    m.profile = "n9"
    m.page = "home"
    m.signedIn = false
    m.addons = ["https://v3-cinemeta.strem.io/manifest.json"]
    m.servers = []
    m.playlists = []
    m.opens = 0
    m.sourceProfile = m.profile
    Source_Check()
    Source_Check()
    if m.opens <> 1 then print "FAIL empty guest or repeated redirect"
    m.playlists = [{id:"local", on:true}]
    if not Source_Configured() then print "FAIL guest IPTV"
    m.playlists = [{id:"disabled", on:false}]
    if Source_Configured() then print "FAIL disabled playlist"
    m.servers = [{on:true}]
    if not Source_Configured() then print "FAIL server"
    m.servers = []
    m.addons = ["https://media.example.test/manifest.json"]
    if not Source_Configured() then print "FAIL addon"
    m.addons = []
    m.signedIn = true
    m.sourceProfile = "n1"
    Source_Check()
    if m.opens <> 1 then print "FAIL stale profile"
    m.sourceProfile = m.profile
    Source_Check()
    if m.opens <> 2 then print "FAIL empty signed-in profile"
    m.playlists = [{id:"local", on:true}]
    m.remote = [{id:"abc", name:"News", enabled:true}]
    first = Rs_SyncPlaylists()
    second = Rs_SyncPlaylists()
    if first.added <> 1 or second.updated <> 1 or m.playlists.Count() <> 2 then print "FAIL repeated sync"
    m.remote = []
    removed = Rs_SyncPlaylists()
    if removed.removed <> 1 or m.playlists.Count() <> 1 then print "FAIL removed account list or lost local list"
    m.profileRows = [{id:"n9", remote:9, name:"Before", pin:false}]
    m.url = Config_NuvioServer()
    m.status = 200
    edit = ProfileEdit_Save({kind:"icon", remote:9, avatarId:"avatar_rooster_happy"})
    if not edit.ok or m.args.p_avatar_id <> "avatar_rooster_happy" or not m.args.p_avatar_url_provided then print "FAIL avatar patch"
    if m.profileRows[0].avatar <> "fixture.png" then print "FAIL avatar readback"
    edit = ProfileEdit_Save({kind:"profilePin", remote:9, draft:"1234", current:""})
    if not edit.ok or not m.profileRows[0].pin or m.args.p_pin <> "1234" then print "FAIL set PIN"
    m.status = 403
    edit = ProfileEdit_Save({kind:"profileClearPin", remote:9, current:"1234"})
    if edit.ok or not m.profileRows[0].pin then print "FAIL rejected PIN"
    m.status = 200
    edit = ProfileEdit_Save({kind:"refresh", remote:9})
    if not edit.ok or m.profileRows[0].pin then print "FAIL lock refresh"
    edit = ProfileEdit_Save({kind:"name", remote:1, name:"Wrong profile"})
    if edit.ok then print "FAIL stale editor"
    m.url = "https://foreign.invalid"
    edit = ProfileEdit_Save({kind:"refresh", remote:9})
    if edit.ok then print "FAIL wrong backend"
    print "Finished source scenarios"
end sub
function St_Integrations()
    return {nuvioAccess:"fixture", nuvioUrl:m.url}
end function
function Config_NuvioServer()
    return "https://backend.invalid"
end function
function St_ActiveProfile()
    return m.profileRows[0]
end function
function St_Get(key, fallback)
    return fallback
end function
function St_Profiles()
    return m.profileRows
end function
function St_ProfileIndex(profiles, id)
    return 0
end function
function ToInt(value, fallback)
    if value = invalid then return fallback
    return value
end function
function Nuvio_Ensure()
    return true
end function
function Nuvio_Call(method, path, args)
    m.args = args
    return {code:m.status}
end function
function Nuvio_Rpc(name, args)
    if name = "sync_pull_profile_locks" then return [{profile_index:9, pin_enabled:false}]
    return [{profile_index:9, name:"After", avatar_id:"avatar_rooster_happy"}]
end function
function Nuvio_Avatars()
    return {avatar_rooster_happy:"fixture.png"}
end function
sub St_Set(key, value)
    if key = "profiles" then m.profileRows = value
end sub
function Cloud_Connected(integ)
    return []
end function
function St_Addons()
    return m.addons
end function
function Srv_List()
    return m.servers
end function
function Iptv_Lists()
    return m.playlists
end function
sub Iptv_SaveLists(lists)
    m.playlists = lists
end sub
function Iptv_Pid()
    return m.profile
end function
function Rs_SignedIn()
    return m.signedIn
end function
function Rs_PlaylistList()
    return {ok:true, playlists:m.remote}
end function
function Rs_AccountPlaylists()
    return {}
end function
sub Rs_ApplyPlaylistLogin(item, creds, acct)
end sub
function overlayOpen()
    return false
end function
sub openMenu(id, params)
    if id = "addSource" then m.opens = m.opens + 1
end sub
function Str_Of(s)
    if s = invalid then return ""
    return s
end function
function Bool_Of(b, fallback)
    if b = invalid then return fallback
    return b
end function
"""
for file, name in [("Account","ProfileEdit_Save"),("MainScene","Source_Configured"),("MainScene","Source_Check"),
                   ("LiveUi","Live_Host"),("RoosterSync","Rs_PlaylistOwnerCurrent"),("RoosterSync","Rs_SyncPlaylists")]:
    source = (COMPONENTS / (file + ".brs")).read_text(encoding="utf8")
    CODE += re.search(r"(?ms)^(?:function|sub) " + name + r"\(.*?^end (?:function|sub)", source).group() + "\n"

with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / "sources.brs"
    path.write_text(CODE, encoding="utf8")
    import shutil
    result = subprocess.run([shutil.which("brs") or "brs", str(path)], cwd=directory, capture_output=True, text=True)
    print(result.stdout, result.stderr)
    if result.returncode or "FAIL" in result.stdout or "Finished source scenarios" not in result.stdout:
        raise SystemExit(1)
