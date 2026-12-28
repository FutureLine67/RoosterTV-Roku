sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    mode = m.top.mode
    p = m.top.params
    if p = invalid then p = {}
    if mode = "favorites"
        answer = Rs_FavoriteSync(Str_Of(p.rows))
        answer.mode = "favorites"
        m.top.result = answer
        return
    end if
    if mode="liveHistory"
        result=LiveHistory_Run(p)
        result.profile=p.profile : result.scope=p.scope
        m.top.result=result
        return
    end if
    if mode="localDiscovery"
        m.top.result=LocalDiscovery_Run(p)
        return
    end if
    if mode = "sportsEventFeed"
        m.top.result = Rs_EventFeed(p.league, p.stamp)
        return
    end if
    if mode = "sportsEvents"
        m.top.result = Rs_EventDay(p.league, p.day)
        return
    end if
    if mode="sportsMyTable"
        result=Rs_Standings(p.league)
        m.top.result={rows:MySports_Context(result.groups,p.game),error:result.error}
        return
    end if
    if mode = "sportsTables"
        m.top.result = Rs_Standings(p.league)
        return
    end if
    if mode = "sportsFollows" or mode = "sportsEventFollows"
        m.top.result = { teams: Rs_SportsTeams() }
        return
    else if mode = "sportsPick"
        m.top.result = { teams: Rs_LeagueTeams(p.league.id, p.page) }
        return
    else if mode = "sportsToggle"
        if p.profile <> Iptv_Pid() or p.scope <> Rs_PrefScope()
            m.top.result = { ok: false, error: "Profile changed." }
        else
            m.top.result = Rs_SportsToggle(p.team)
        end if
        return
    end if
    if mode = "sportsGames"
        sport=Str_Of(p.sport)
        if sport="" then sport="all"
        result=MySports_Load(Rs_SportsTeams(),Rs_EventCatalog(),ToInt(p.page,0),CreateObject("roDateTime").AsSeconds(),sport,ToInt(p.schedulePage,0))
        result.profile=p.profile
        m.top.result=result
        return
    end if
    if mode="calendarPreferences" or mode="calendarEdit"
        if mode="calendarEdit" then result=CalPrefs_Edit(p) else result=CalPrefs_Read(p)
        if result.ok then result={ok:true,preferences:result.preferences}
        result.profile=p.profile : result.scope=p.scope
        m.top.result=result
        return
    end if
    if mode = "calendarAiring"
        result = Cal_MazeAiring(p.day,"US")
        result.profile = p.profile : result.scope = p.scope : result.day = p.day
        m.top.result = result
        return
    end if
    if mode = "calendarEpisodes" or mode = "calendarSports"
        if mode = "calendarSports" then result = Cal_SportsSchedule(p.seed, CreateObject("roDateTime").AsSeconds()) else result = Cal_MazeSchedule(p.seed, CreateObject("roDateTime").AsSeconds())
        result.profile = p.profile
        result.scope = p.scope
        result.id = p.seed.id
        result.kind = p.seed.type
        m.top.result = result
        return
    end if
    if mode = "calendarCandidates"
        hits = Vod_FindByTitle(Str_Of(p.name), Str_Of(p.kind), "")
        rows = []
        for each hit in hits
            if rows.Count() >= 5 then exit for
            rows.Push({id:hit.ref, name:hit.name, poster:hit.logo})
        end for
        m.top.result = {rows:rows, profile:p.profile, scope:p.scope}
        return
    end if
    if mode = "calendar"
        entries = []
        follows = []
        sportTeams=[]
        for each reminder in Iptv_Reminders()
            entries.Push({ title: Str_Of(reminder.t), channel: Str_Of(reminder.ch), time: ToInt(reminder.a, 0), key: Str_Of(reminder.k) })
        end for
        warning = ""
        preferences={ok:true,follows:[],hidden:[],hideSpoilers:true,hideWatched:false}
        if Rs_SignedIn()
            setup = Rs_SetupGet()
            if setup.ok
                preferences=CalPrefs_State(setup.data,Rs_ProfileIndex())
                if not preferences.ok then warning=preferences.error : preferences={ok:true,follows:[],hidden:[],hideSpoilers:true,hideWatched:false}
                for each slot in Rs_SportsSlots(Rs_ProfileIndex())
                    if setup.data.DoesExist(slot)
                        parsed=Rs_TeamsOf(setup.data[slot])
                        if parsed.Count()>0 then sportTeams=parsed : exit for
                    end if
                end for
                for each slot in ["calendar_plans", "calendar_follows"]
                    rows = Rs_UnwrapArray(setup.data[Rs_SetupName(slot)])
                    if slot = "calendar_follows" and type(rows) = "roArray" then follows = rows
                    if type(rows) = "roArray"
                        for each row in rows
                            if type(row) = "roAssociativeArray"
                                if slot = "calendar_plans"
                                    entries.Push({ title: Str_Of(row.title), channel: Str_Of(row.net), time: CalendarSeconds(row.air), key: "" })
                                else if row.type = "airing"
                                    entries.Push(CalendarAiringEntry(row))
                                end if
                            end if
                        end for
                    end if
                end for
            else
                warning = Str_Of(setup.error)
            end if
        end if
        if not Rs_SignedIn()
            sportTeams=St_Get("guestSports_"+Iptv_Pid(),[])
            read=CalPrefs_Read(p)
            if read.ok
                preferences=read.preferences : follows=preferences.follows
                for each row in follows
                    if row.type="airing" then entries.Push(CalendarAiringEntry(row))
                end for
            else
                warning=Str_Of(read.error)
            end if
        end if
        entries.SortBy("time")
        targets = Cal_Targets(CalPrefs_Filter(follows,preferences.hidden),CalPrefs_Filter(St_Library(),preferences.hidden),CalPrefs_Filter(St_Progress(),preferences.hidden),CreateObject("roDateTime").AsSeconds())
        sportTargets=Cal_SportTargets(sportTeams,Rs_EventCatalog())
        combined=[]
        count=targets.Count()
        if sportTargets.Count()>count then count=sportTargets.Count()
        for index=0 to count-1
            if index<sportTargets.Count() then combined.Push(sportTargets[index])
            if index<targets.Count() then combined.Push(targets[index])
        end for
        if type(p.seen)="roAssociativeArray" then history={ok:true,state:p.seen} else history=CalSeen_Read(p)
        if not history.ok then warning=warning+" Watch history could not load. Later episode details stay hidden until you refresh."
        m.top.result = { entries: entries, targets: combined, preferences:preferences, seen:history.state, warning: warning, profile: p.profile,scope:p.scope }
        return
    end if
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
        path = "https://webapp.roostertv.app/api/local-channels?profile=" + p.profile.ToStr()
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
        answer = Http_Request("POST", "https://api.roostertv.app/api/feedback", { Authorization: "Bearer " + access, "Content-Type": "application/json" }, p, 15000)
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
        if (App_Lite() or Bool_Of(p.categoryOnly,false)) and type(keys) = "roAssociativeArray" and keys.Count() > 0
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

function CalendarAiringEntry(row as object) as object
    return {id:Str_Of(row.id),type:"airing",name:Str_Of(row.name),title:Str_Of(row.name),poster:Str_Of(row.poster),channel:Str_Of(row.chName),time:CalendarSeconds(row.start),key:"",calendarChannel:Str_Of(row.ch)}
end function

function CalendarSeconds(milliseconds as dynamic) as integer
    if milliseconds = invalid then return 0
    if GetInterface(milliseconds, "ifString") <> invalid
        digits = milliseconds.Trim()
        if Len(digits) <= 3 then return 0
        if not CreateObject("roRegex", "^[0-9]+$", "").IsMatch(digits) then return 0
        return Left(digits, Len(digits) - 3).ToInt()
    end if
    if GetInterface(milliseconds, "ifInt") <> invalid or GetInterface(milliseconds, "ifLongInt") <> invalid or GetInterface(milliseconds, "ifFloat") <> invalid or GetInterface(milliseconds, "ifDouble") <> invalid
        value# = milliseconds
        if value# > 0
            seconds% = value# / 1000
            return seconds%
        end if
    end if
    return 0
end function
