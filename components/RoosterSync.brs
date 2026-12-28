' RoosterTV playlist sync between the account and the local Live TV lists.
'
' Two kinds of list live side by side:
'   - local lists: added on this Roku, with their own URL or Xtream login
'   - account lists: created on any RoosterTV surface. The provider login stays
'     in the account; the Roku reads channels and signed playback URLs.

' Pull the account playlists and the saved setup once at start. A TV that is
' already signed in then shows the account lists without a manual sync.
sub Rs_StartupSync()
    if m.rsStartupDone then return
    m.rsStartupDone = true
    if not Rs_SignedIn() then return
    if not Rs_StartupDue() then return
    lists = Rs_SyncPlaylists()
    if not lists.ok then return
    Rs_SetupSync()
    St_Set("rsStartupAt", CreateObject("roDateTime").AsSeconds())
end sub

' Four account requests at the start of a channel load add a long wait. The
' playlists and the setup rarely change, so do it at most every 30 minutes.
function Rs_StartupDue() as boolean
    at = ToInt(St_Get("rsStartupAt", 0), 0)
    return Abs(CreateObject("roDateTime").AsSeconds() - at) > 1800
end function

function Rs_AccountPlaylistAdd(entry as object) as object
    kind = Str_Of(entry["type"])
    if kind = "" then kind = "m3u"
    r = Rs_PlaylistCreate(Str_Of(entry.name), kind, Str_Of(entry.url), Str_Of(entry.server), Str_Of(entry.user), Str_Of(entry.pass))
    if not r.ok then return r
    sync = Rs_SyncPlaylists()
    r.sync = sync
    return r
end function

' The saved playlist entries in the account setup. Each entry carries the
' provider login, so the channel list can load straight from the provider and
' the account only has to sync the playlist itself.
function Rs_AccountPlaylists() as object
    out = {}
    g = Rs_SetupGet()
    if not Bool_Of(g.ok, false) then return out
    data = g.data
    if type(data) <> "roAssociativeArray" then return out
    raw = data.playlists
    if type(raw) = "roAssociativeArray" and raw.DoesExist("v") then raw = raw.v
    if IsStr(raw) then
        if Str_Of(raw) = "" then return out
        raw = Json_Parse(raw)
    end if
    if type(raw) <> "roArray" then return out
    for each p in raw
        if type(p) = "roAssociativeArray" and Str_Of(p.id) <> ""
            server = Str_Of(p.xtreamServer)
            kind = LCase(Str_Of(p["type"]))
            if kind = "" then kind = "m3u"
            if server <> "" then kind = "xtream"
            out[Str_Of(p.id)] = { type: kind, url: Str_Of(p.url), server: server, user: Str_Of(p.xtreamUsername), pass: Str_Of(p.xtreamPassword), name: Str_Of(p.name) }
        end if
    end for
    return out
end function

sub Rs_ApplyPlaylistLogin(lst as object, creds as object, acct as string)
    c = creds[acct]
    if type(c) <> "roAssociativeArray" then return
    lst.type = Str_Of(c.type)
    lst.url = Str_Of(c.url)
    lst.server = Str_Of(c.server)
    lst.user = Str_Of(c.user)
    lst.pass = Str_Of(c.pass)
end sub

function Rs_PlaylistOwnerCurrent(owner as dynamic) as boolean
    if type(owner)<>"roAssociativeArray" then return true
    return owner.profile=Iptv_Pid() and owner.scope=Rs_PrefScope()
end function

function Rs_SyncPlaylists(owner=invalid as dynamic) as object
    if not Rs_PlaylistOwnerCurrent(owner) then return {ok:false,error:"Profile changed."}
    if not Rs_SignedIn() then return { ok: false, error: "Sign in to your RoosterTV account." }
    r = Rs_PlaylistList()
    if not Rs_PlaylistOwnerCurrent(owner) then return {ok:false,error:"Profile changed."}
    if not r.ok then return r
    creds = Rs_AccountPlaylists()
    if not Rs_PlaylistOwnerCurrent(owner) then return {ok:false,error:"Profile changed."}
    local = Iptv_Lists()
    keep = []
    known = {}
    for each lst in local
        acct = Str_Of(lst.acct)
        if acct <> "" then
            known[acct] = lst
        else
            keep.Push(lst)
        end if
    end for
    added = 0
    updated = 0
    for each p in r.playlists
        if type(p) = "roAssociativeArray" then
            acct = Str_Of(p.id)
            if acct <> "" then
                lst = known[acct]
                if type(lst) = "roAssociativeArray" then
                    lst.name = Str_Of(p.name)
                    lst.on = Bool_Of(p.enabled, true)
                    lst.favoriteSourceId = Str_Of(p.favoriteSourceId)
                    ' Account playlists belong to the account, so every profile sees
                    ' them. An owner from an older local profile hides them.
                    lst.owner = ""
                    Rs_ApplyPlaylistLogin(lst, creds, acct)
                    keep.Push(lst)
                    known.Delete(acct)
                    updated = updated + 1
                else
                    kind = LCase(Str_Of(p["type"]))
                    if kind <> "xtream" then kind = "m3u"
                    lst = { id: "acct_" + acct, acct: acct, name: Str_Of(p.name), type: kind, url: "", server: "", user: "", pass: "", epg: "", on: Bool_Of(p.enabled, true), owner: "", shared: false, account: true, favoriteSourceId: Str_Of(p.favoriteSourceId) }
                    Rs_ApplyPlaylistLogin(lst, creds, acct)
                    keep.Push(lst)
                    added = added + 1
                end if
            end if
        end if
    end for
    removed = known.Count()
    if not Rs_PlaylistOwnerCurrent(owner) then return {ok:false,error:"Profile changed."}
    Iptv_SaveLists(keep)
    return { ok: true, added: added, updated: updated, removed: removed, total: r.playlists.Count() }
end function

function Rs_SetPlaylistEnabled(acct as string, enabled as boolean) as boolean
    if acct = "" or not Rs_SignedIn() then return false
    saved = Rs_SetupGet()
    if not saved.ok then return false
    raw = saved.data.playlists
    if type(raw) = "roAssociativeArray" then raw = raw.v
    if IsStr(raw) then raw = Json_Parse(raw)
    if type(raw) <> "roArray" then return false
    for each playlist in raw
        if type(playlist) = "roAssociativeArray" and Str_Of(playlist.id) = acct
            playlist.enabled = enabled
            saved.data.playlists = { t: "str", v: FormatJson(raw) }
            written = Rs_SetupPut(saved.data, saved.revision)
            return Bool_Of(written.ok, false)
        end if
    end for
    return false
end function

function Rs_PlaylistIsAccount(lst as object) as boolean
    return Str_Of(lst.acct) <> ""
end function
