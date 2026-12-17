sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    mode = m.top.mode
    p = m.top.params
    if p = invalid then p = {}
    if mode = "sourceCheck" or mode = "addPlaylist" or mode = "removePlaylist" or mode = "togglePlaylist"
        if not Rs_SignedIn()
            m.top.result = { ok: false }
            return
        end if
        if mode = "addPlaylist"
            saved = Rs_AccountPlaylistAdd(p)
            refreshed = false
            if type(saved.sync) = "roAssociativeArray" then refreshed = Bool_Of(saved.sync.ok, false)
            m.top.result = { ok: Bool_Of(saved.ok, false), refreshed: refreshed }
        else
            if mode = "togglePlaylist"
                if not Rs_SetPlaylistEnabled(Str_Of(p.acct), Bool_Of(p.enabled, false))
                    m.top.result = { ok: false }
                    return
                end if
            else if mode = "removePlaylist"
                if not Rs_PlaylistRemove(Str_Of(p.acct))
                    m.top.result = { ok: false }
                    return
                end if
            end if
            sync = Rs_SyncPlaylists()
            m.top.result = { ok: Bool_Of(sync.ok, false), refreshed: Bool_Of(sync.ok, false) }
        end if
        return
    end if
    if mode = "localStations"
        path = "https://roostertv-app.nolanslab.cc/api/local-channels?profile=" + p.profile.ToStr()
        headers = { Authorization: "Bearer " + Str_Of(St_Integrations().nuvioAccess) }
        if p.zip = ""
            r = Http_Request("GET", path, headers, invalid, 20000)
        else
            r = Http_Request("PUT", path, headers, { zip: p.zip }, 20000)
        end if
        m.top.result = { ok: r.code = 200, market: r.json, profile: p.profile }
        return
    end if
    if mode = "feedback"
        access = Str_Of(St_Integrations().nuvioAccess)
        if access = ""
            m.top.result = { ok: false }
            return
        end if
        answer = Http_Request("POST", "https://roostertv.nolanslab.cc/api/feedback", { Authorization: "Bearer " + access, "Content-Type": "application/json" }, p, 15000)
        m.top.result = { ok: answer.code = 202 }
        return
    end if
    if mode = "load"
        m.iptvGen = ToInt(p.gen, 0)
        force = Bool_Of(p.force, false)
        ' Account work stays off the screen thread. This task runs it before the
        ' channel load, so choosing a profile never freezes the picker.
        if Bool_Of(p.startup, false) then Rs_StartupSync()
        r = Iptv_Load(force)
        pack = r.pack
        if pack = invalid then pack = { ok: Bool_Of(r.ok, false), errors: r.errors, count: 0 }
        pack.errors = r.errors
        count = ToInt(pack.count, 0)
        m.top.channels = pack
        pack = invalid
        if count > 0 and App_Lite()
            Dbg_Log("iptv sent " + count.ToStr() + Dbg_Mem())
            clock = CreateObject("roTimespan")
            while not m.top.ack and clock.TotalMilliseconds() < 30000
                sleep(150)
            end while
            Dbg_Log("iptv ack " + clock.TotalMilliseconds().ToStr() + "ms")
            if count > Iptv_BigList() then sleep(3000)
        end if
        if Bool_Of(r.vodChanged, false) then m.top.vod = { changed: true }
        wanted = r.wanted
        if type(wanted) <> "roAssociativeArray" then wanted = {}
        epgs = r.epgs
        if type(epgs) <> "roArray" then epgs = []
        if Iptv_Stale()
            Dbg_Log("iptv load replaced, stop")
            return
        end if
        if epgs.Count() = 0
            if App_Lite() then Iptv_EpgDrop()
            m.top.result = { mode: "epg", ok: true, count: 0, none: true }
        else
            res = Iptv_Epg(force or Bool_Of(p.forceEpg, false), epgs, wanted)
            res.mode = "epg"
            m.top.result = res
        end if
        wanted = invalid
        r = invalid
        if Vod_Building() and not Iptv_Stale()
            if App_Lite() then Dbg_Log("vod start" + Dbg_Mem())
            if Vod_Finish() then m.top.vod = { changed: true }
        end if
    else if mode = "guide"
        ids = p.ids
        if type(ids) <> "roArray" then ids = []
        shift = ToInt(p.shift, 0)
        guide = Iptv_Guide(ids, shift)
        none = []
        keys = p.keys
        if App_Lite() and type(keys) = "roAssociativeArray" and keys.Count() > 0
            reqs = []
            for each id in ids
                if id <> "" and not guide.DoesExist(LCase(id)) and keys.DoesExist(id) then reqs.Push({ id: LCase(id), key: keys[id] })
            end for
            if reqs.Count() > 0
                got = Iptv_ShortEpg(reqs, shift)
                for each k in got.guide
                    guide[k] = got.guide[k]
                end for
                none = got.none
            end if
        end if
        m.top.result = { mode: "guide", ok: true, guide: guide, none: none, token: Str_Of(p.token) }
    else if mode = "vodCandidates"
        m.top.result = { mode: "vodCandidates", list: Vod_Candidates(Str_Of(p.query), Str_Of(p.kind)) }
    else if mode = "vodFix"
        Vod_Fix(Str_Of(p.ref), Str_Of(p.id))
        m.top.result = { mode: "vodFix", id: Str_Of(p.id) }
    else if mode = "cats"
        lists = Iptv_Lists()
        cats = Iptv_Categories(lists)
        m.top.result = { mode: "cats", ok: cats.Count() > 0, cats: cats }
    else if mode = "group"
        Iptv_LoadStep("fetch")
        pack = Iptv_GroupPack(Str_Of(p.lid), Str_Of(p.cat), Str_Of(p.group), Str_Of(p.acct))
        m.top.channels = pack
        m.top.result = { mode: "group", ok: Bool_Of(pack.ok, false), count: ToInt(pack.count, 0) }
    else if mode = "sync"
        lists = Rs_SyncPlaylists()
        setup = Rs_SetupSync()
        m.top.result = { mode: "sync", ok: Bool_Of(lists.ok, false), added: ToInt(lists.added, 0), error: Str_Of(lists.error), setupOk: Bool_Of(setup.ok, false), setupError: Str_Of(setup.error) }
    else if mode = "art"
        titles = p.titles
        if type(titles) <> "roArray" then titles = []
        m.top.result = { mode: "art", art: Iptv_Art(titles) }
    end if
end sub
