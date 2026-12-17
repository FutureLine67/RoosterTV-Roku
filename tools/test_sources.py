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
    print "Finished source scenarios"
end sub
function St_Integrations()
    return {}
end function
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
for file, name in [("MainScene","Source_Configured"),("MainScene","Source_Check"),
                   ("LiveUi","Live_Host"),("RoosterSync","Rs_SyncPlaylists")]:
    source = (COMPONENTS / (file + ".brs")).read_text(encoding="utf8")
    CODE += re.search(r"(?ms)^(?:function|sub) " + name + r"\(.*?^end (?:function|sub)", source).group() + "\n"

with tempfile.TemporaryDirectory() as directory:
    path = Path(directory) / "sources.brs"
    path.write_text(CODE, encoding="utf8")
    import shutil
    result = subprocess.run([shutil.which("brs") or "brs", str(path)], capture_output=True, text=True)
    print(result.stdout, result.stderr)
    if result.returncode or "FAIL" in result.stdout or "Finished source scenarios" not in result.stdout:
        raise SystemExit(1)
