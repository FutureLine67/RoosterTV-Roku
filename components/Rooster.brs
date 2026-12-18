' RoosterTV account layer.
'
' Everything the channel keeps in the user account goes through here:
'   - the encrypted Live TV setup (playlists, guides, sports follows)
'   - account playlist management and provider reads
'   - signed playback URLs for account playlists
'   - the sports feed used by the followed teams list
'
' The account password never reaches the channel. Sign-in happens with a device
' code on the phone or the browser, and the channel keeps only the session token.

function Rs_Integ() as object
    integ = St_Integrations()
    changed = false
    if integ.nuvioUrl = "" then
        integ.nuvioUrl = Config_NuvioServer()
        changed = true
    end if
    if integ.nuvioKey = "" then
        integ.nuvioKey = Config_NuvioKey()
        changed = true
    end if
    if changed then St_SaveIntegrations(integ)
    return integ
end function

function Rs_Base() as string
    return Str_Of(Rs_Integ().nuvioUrl)
end function

function Rs_SignedIn() as boolean
    return Str_Of(Rs_Integ().nuvioAccess) <> ""
end function

function Rs_Headers(withAuth as boolean) as object
    integ = Rs_Integ()
    h = { apikey: integ.nuvioKey }
    if withAuth and integ.nuvioAccess <> "" then h.Authorization = "Bearer " + integ.nuvioAccess
    return h
end function

function Rs_Refresh() as boolean
    integ = Rs_Integ()
    if integ.nuvioRefresh = "" then return false
    r = Http_Request("POST", integ.nuvioUrl + "/auth/v1/token?grant_type=refresh_token", { apikey: integ.nuvioKey }, { refresh_token: integ.nuvioRefresh }, 15000)
    if r.code <> 200 then return false
    v = Rs_Json(r)
    if type(v) <> "roAssociativeArray" then return false
    access = Str_Of(v.access_token)
    if access = "" then return false
    integ = Rs_Integ()
    integ.nuvioAccess = access
    if Str_Of(v.refresh_token) <> "" then integ.nuvioRefresh = Str_Of(v.refresh_token)
    St_SaveIntegrations(integ)
    return true
end function

function Rs_Call(method as string, path as string, body as dynamic) as object
    integ = Rs_Integ()
    r = Http_Request(method, integ.nuvioUrl + path, Rs_Headers(true), body, 20000)
    if r.code = 401 and Rs_Refresh()
        integ = Rs_Integ()
        r = Http_Request(method, integ.nuvioUrl + path, Rs_Headers(true), body, 20000)
    end if
    return r
end function

function Rs_Json(r as object) as dynamic
    if type(r) <> "roAssociativeArray" then return invalid
    if r.json <> invalid then return r.json
    if IsStr(r.body) and r.body <> "" then return ParseJson(r.body)
    return invalid
end function

function Rs_Error(r as object, fallback as string) as string
    v = Rs_Json(r)
    if type(v) = "roAssociativeArray" then
        msg = Str_Of(v.error)
        if msg <> "" then return msg
        msg = Str_Of(v.message)
        if msg <> "" then return msg
    end if
    return fallback
end function

' ---------------------------------------------------------------- Live TV setup

function Rs_SetupGet() as object
    if not Rs_SignedIn() then return { ok: false, code: 401, error: "Sign in to your RoosterTV account." }
    r = Rs_Call("GET", "/functions/v1/livetv-cloud/v1/setup", invalid)
    if r.code = 404 then return { ok: true, revision: 0, data: {} }
    data = Rs_Json(r)
    if r.code < 200 or r.code >= 300 or type(data) <> "roAssociativeArray" then
        return { ok: false, code: r.code, error: Rs_Error(r, "The account setup could not load.") }
    end if
    setup = data.data
    if type(setup) <> "roAssociativeArray" then setup = {}
    return { ok: true, revision: ToInt(data.revision, 0), data: setup }
end function

function Rs_SetupPut(data as object, base as integer) as object
    r = Rs_Call("PUT", "/functions/v1/livetv-cloud/v1/setup", { data: data, baseRevision: base, device: "roku", deviceId: Rs_DeviceId() })
    v = Rs_Json(r)
    if r.code >= 200 and r.code < 300 and type(v) = "roAssociativeArray" then
        return { ok: true, code: r.code, revision: ToInt(v.revision, base) }
    end if
    return { ok: false, code: r.code, error: Rs_Error(r, "The account setup could not save.") }
end function

function Rs_Me() as string
    r = Rs_Call("GET", "/auth/v1/user", invalid)
    v = Rs_Json(r)
    if type(v) = "roAssociativeArray" then return Str_Of(v.email)
    return ""
end function

function Rs_DeviceId() as string
    id = Str_Of(St_Get("rsDeviceId", ""))
    if id = "" then
        id = CreateObject("roDeviceInfo").GetRandomUUID()
        St_Set("rsDeviceId", id)
    end if
    return id
end function

' ------------------------------------------------------------------ Playlists

function Rs_PlaylistList() as object
    r = Rs_Call("GET", "/functions/v1/livetv-cloud/v1/playlists", invalid)
    v = Rs_Json(r)
    if r.code < 200 or r.code >= 300 or type(v) <> "roAssociativeArray" then
        return { ok: false, code: r.code, error: Rs_Error(r, "The account playlists could not load."), playlists: [] }
    end if
    list = v.playlists
    if type(list) <> "roArray" then return { ok: false, error: "Invalid playlist response." }
    return { ok: true, revision: ToInt(v.revision, 0), playlists: list }
end function

function Rs_PlaylistCreate(name as string, kind as string, url as string, server as string, user as string, pass as string) as object
    body = { name: name, type: kind }
    if LCase(kind) = "xtream" then
        body.server = server
        body.username = user
        body.password = pass
    else
        body.url = url
    end if
    r = Rs_Call("POST", "/functions/v1/livetv-cloud/v1/playlists", body)
    v = Rs_Json(r)
    if r.code >= 200 and r.code < 300 and type(v) = "roAssociativeArray" then
        return { ok: true, revision: ToInt(v.revision, 0), playlist: v.playlist }
    end if
    return { ok: false, code: r.code, error: Rs_Error(r, "The playlist could not be saved to your account.") }
end function

function Rs_PlaylistRemove(acct as string) as boolean
    if acct = "" then return false
    r = Rs_Call("DELETE", "/functions/v1/livetv-cloud/v1/playlists?id=" + acct.EncodeUriComponent(), invalid)
    return r.code >= 200 and r.code < 300
end function

' Provider reads for an account playlist. The provider login stays in the
' backend, so the Roku only receives channel data and playback URLs.
function Rs_Catalog(acct as string, kind as string, action as string, params as string) as object
    path = "/functions/v1/livetv-cloud/v1/catalog?playlistId=" + acct.EncodeUriComponent() + "&kind=" + kind
    if action <> "" then path = path + "&action=" + action.EncodeUriComponent()
    if params <> "" then path = path + "&" + params
    r = Rs_Call("GET", path, invalid)
    if r.code >= 200 and r.code < 300 then return { ok: true, code: r.code, body: Str_Of(r.body) }
    return { ok: false, code: r.code, error: Rs_Error(r, "The provider did not answer."), body: "" }
end function

function Rs_StreamUrl(acct as string, kind as string, sid as string, ext as string) as string
    if acct = "" or sid = "" then return ""
    path = "/functions/v1/livetv-cloud/v1/stream-ticket?playlistId=" + acct.EncodeUriComponent() + "&kind=" + kind + "&id=" + sid.EncodeUriComponent() + "&ext=" + ext
    r = Rs_Call("GET", path, invalid)
    v = Rs_Json(r)
    ticket = ""
    if type(v) = "roAssociativeArray" then ticket = Str_Of(v.ticket)
    if ticket = "" then return ""
    if kind <> "live" then return Rs_Base() + "/functions/v1/livetv-cloud/v1/stream?ticket=" + ticket.EncodeUriComponent()
    return Rs_Base() + "/api/livetv/hls?ticket=" + ticket.EncodeUriComponent()
end function

' --------------------------------------------------------------------- Sports

function Rs_ProfileIndex() as integer
    ' Server profile IDs are not zero-based positions in the local picker.
    idx = ToInt(St_ActiveProfile().remote, St_ActiveProfileIndex() + 1)
    if idx < 1 then idx = 1
    return idx
end function

function Rs_SportsSlot(idx as integer) as string
    if idx > 1 then return "sports_mine_p" + idx.ToStr()
    return "sports_mine"
end function

function Rs_SportsSlots(idx as integer) as object
    if idx > 1 then return ["sports_mine_p" + idx.ToStr(), "sports_mine_all"]
    return ["sports_mine", "sports_mine_all"]
end function

function Rs_TeamsOf(value as dynamic) as object
    out = []
    if type(value) = "roAssociativeArray" and value.DoesExist("v") then value = value.v
    if IsStr(value) then
        if Str_Of(value) = "" then return out
        value = ParseJson(value)
    end if
    if type(value) <> "roAssociativeArray" then return out
    teams = value.teams
    if type(teams) <> "roArray" then return out
    for each t in teams
        if type(t) = "roAssociativeArray" and Str_Of(t.n) <> "" then
            out.Push({ l: Str_Of(t.l), n: Str_Of(t.n), id: Str_Of(t.id), a: Str_Of(t.a), c: t.c, logo: Str_Of(t.logo), s: Str_Of(t.s), k: Str_Of(t.k) })
        end if
    end for
    return out
end function

function Rs_SportsTeams() as object
    if not Rs_SignedIn() then return []
    ' The Live TV settings page rebuilds often, so keep the follow list for a
    ' minute instead of reading the setup on every redraw.
    if m.rsTeamsCache <> invalid and m.rsTeamsAt <> invalid
        if CreateObject("roDateTime").AsSeconds() - ToInt(m.rsTeamsAt, 0) < 60 then return m.rsTeamsCache
    end if
    g = Rs_SetupGet()
    if not g.ok then return []
    data = g.data
    for each slot in Rs_SportsSlots(Rs_ProfileIndex())
        if data.DoesExist(slot) then
            teams = Rs_TeamsOf(data[slot])
            if teams.Count() > 0 then
                m.rsTeamsCache = teams
                m.rsTeamsAt = CreateObject("roDateTime").AsSeconds()
                return teams
            end if
        end if
    end for
    m.rsTeamsCache = []
    m.rsTeamsAt = CreateObject("roDateTime").AsSeconds()
    return []
end function

function Rs_CleanTeams(teams as object) as object
    out = []
    seen = {}
    for each t in teams
        if type(t) = "roAssociativeArray" then
            leagueId = Str_Of(t.l)
            n = Str_Of(t.n)
            if leagueId <> "" and n <> "" then
                key = leagueId + ":" + Str_Of(t.id) + Str_Of(t.n)
                if not seen.DoesExist(key) then
                    seen[key] = true
                    team = { l: leagueId, n: n, id: Str_Of(t.id), a: Str_Of(t.a), logo: Str_Of(t.logo), s: Str_Of(t.s), k: Str_Of(t.k) }
                    if t.c <> invalid then team.c = t.c
                    out.Push(team)
                end if
            end if
        end if
    end for
    return out
end function

' Save the full follow list for the active profile. The setup is shared with
' provider logins, so this reads the current copy, changes only the sports slot
' and retries when another device wrote in between.
function Rs_SportsSet(teams as object) as object
    if not Rs_SignedIn() then return { ok: false, error: "Sign in to your RoosterTV account." }
    m.rsTeamsCache = invalid
    m.rsTeamsAt = invalid
    clean = Rs_CleanTeams(teams)
    for attempt = 1 to 3
        g = Rs_SetupGet()
        if not g.ok then return g
        data = g.data
        if type(data) <> "roAssociativeArray" then data = {}
        slot = Rs_SportsSlot(Rs_ProfileIndex())
        data[slot] = { t: "str", v: FormatJson({ teams: clean }) }
        w = Rs_SetupPut(data, ToInt(g.revision, 0))
        if w.ok then
            m.rsTeamsCache = clean
            m.rsTeamsAt = CreateObject("roDateTime").AsSeconds()
            return { ok: true, revision: w.revision, teams: clean }
        end if
        if ToInt(w.code, 0) <> 409 then return w
    end for
    return { ok: false, error: "The account changed on another device. Try again." }
end function

function Rs_SportsToggle(team as object) as object
    teams = Rs_SportsTeams()
    out = []
    found = false
    key = Str_Of(team.l) + ":" + Str_Of(team.id) + Str_Of(team.n)
    for each t in teams
        if Str_Of(t.l) + ":" + Str_Of(t.id) + Str_Of(t.n) = key then
            found = true
        else
            out.Push(t)
        end if
    end for
    if not found then out.Push(team)
    r = Rs_SportsSet(out)
    if r.ok then r.followed = not found
    return r
end function

function Rs_SportsLeagues() as object
    return [
        { id: "football/nfl", s: "American football", n: "NFL" },
        { id: "football/college-football", s: "American football", n: "College Football" },
        { id: "basketball/nba", s: "Basketball", n: "NBA" },
        { id: "basketball/mens-college-basketball", s: "Basketball", n: "NCAAM" },
        { id: "baseball/mlb", s: "Baseball", n: "MLB" },
        { id: "hockey/nhl", s: "Hockey", n: "NHL" },
        { id: "soccer/eng.1", s: "Football", n: "Premier League" },
        { id: "soccer/esp.1", s: "Football", n: "LaLiga" },
        { id: "soccer/ita.1", s: "Football", n: "Serie A" },
        { id: "soccer/ger.1", s: "Football", n: "Bundesliga" },
        { id: "soccer/fra.1", s: "Football", n: "Ligue 1" },
        { id: "soccer/uefa.champions", s: "Football", n: "Champions League" },
        { id: "soccer/usa.1", s: "Football", n: "MLS" },
        { id: "soccer/mex.1", s: "Football", n: "Liga MX" },
        { id: "racing/f1", s: "Racing", n: "Formula 1" },
        { id: "mma/ufc", s: "Fighting", n: "UFC" },
        { id: "tennis/atp", s: "Tennis", n: "ATP" },
        { id: "golf/pga", s: "Golf", n: "PGA Tour" }
    ]
end function

function Rs_Espn(league as string, tail as string) as dynamic
    r = Http_Request("GET", "https://site.api.espn.com/apis/site/v2/sports/" + league + "/" + tail, { Accept: "application/json" }, invalid, 15000)
    if r.code < 200 or r.code >= 300 then return invalid
    return Rs_Json(r)
end function

function Rs_LeagueTeams(league as string) as object
    d = Rs_Espn(league, "teams?limit=1000")
    out = []
    if type(d) <> "roAssociativeArray" then return out
    rows = invalid
    if type(d.sports) = "roArray" and d.sports.Count() > 0 then
        s = d.sports[0]
        if type(s) = "roAssociativeArray" and type(s.leagues) = "roArray" and s.leagues.Count() > 0 then
            leagueId = s.leagues[0]
            if type(leagueId) = "roAssociativeArray" then rows = leagueId.teams
        end if
    end if
    if type(rows) <> "roArray" and type(d.teams) = "roArray" then rows = d.teams
    if type(rows) <> "roArray" then return out
    for each entry in rows
        if type(entry) = "roAssociativeArray" then
            t = entry.team
            if type(t) <> "roAssociativeArray" then t = entry
            name = Str_Of(t.shortDisplayName)
            if name = "" then name = Str_Of(t.displayName)
            logo = ""
            if type(t.logos) = "roArray" and t.logos.Count() > 0 and type(t.logos[0]) = "roAssociativeArray" then logo = Str_Of(t.logos[0].href)
            if Str_Of(t.id) <> "" and name <> "" then
                out.Push({ l: league, n: name, id: Str_Of(t.id), a: Str_Of(t.abbreviation), logo: logo, s: "", k: "" })
            end if
        end if
    end for
    return out
end function

' Live and upcoming games for the followed teams, read straight from ESPN.
function Rs_SportsGames() as object
    teams = Rs_SportsTeams()
    games = []
    if teams.Count() = 0 then return games
    leagues = {}
    order = []
    names = {}
    for each t in teams
        leagueId = Str_Of(t.l)
        if leagueId <> "" and not leagues.DoesExist(leagueId) then
            leagues[leagueId] = true
            order.Push(leagueId)
        end if
        names[leagueId + ":" + Str_Of(t.id)] = true
    end for
    for each league in order
        d = Rs_Espn(league, "scoreboard")
        if type(d) = "roAssociativeArray" and type(d.events) = "roArray" then
            for each e in d.events
                if type(e) = "roAssociativeArray" and type(e.competitions) = "roArray" and e.competitions.Count() > 0 then
                    games.Push(Rs_GameOf(e, league, names))
                end if
                if games.Count() >= 40 then exit for
            end for
        end if
    end for
    return games
end function

function Rs_GameOf(e as object, league as string, names as object) as dynamic
    c = e.competitions[0]
    if type(c) <> "roAssociativeArray" then return invalid
    sides = []
    if type(c.competitors) = "roArray" then
        for each comp in c.competitors
            if type(comp) = "roAssociativeArray" then
                t = comp.team
                if type(t) <> "roAssociativeArray" then t = {}
                sides.Push({ id: Str_Of(t.id), n: Str_Of(t.shortDisplayName), score: Str_Of(comp.score), home: comp.homeAway = "home", logo: "" })
            end if
        end for
    end if
    if sides.Count() < 2 then return invalid
    state = "pre"
    status = ""
    if type(e.status) = "roAssociativeArray" and type(e.status.type) = "roAssociativeArray" then
        state = Str_Of(e.status.type.state)
        status = Str_Of(e.status.type.shortDetail)
    end if
    home = sides[0]
    away = sides[1]
    for each s in sides
        if Bool_Of(s.home, false) then home = s else away = s
    end for
    title = Str_Of(away.n) + " at " + Str_Of(home.n)
    start = Str_Of(e.date)
    return { id: Str_Of(e.id), league: league, title: title, start: start, state: state, status: status, home: home, away: away, watch: Rs_FollowedIn(names, league, home.id) or Rs_FollowedIn(names, league, away.id) }
end function

function Rs_FollowedIn(names as object, league as string, id as string) as boolean
    return names.DoesExist(league + ":" + id)
end function

function Rs_GameWhen(g as object) as string
    state = Str_Of(g.state)
    if state = "in" then
        if Str_Of(g.status) <> "" then return Str_Of(g.status)
        return "Live"
    end if
    if state = "post" then return "Final"
    iso = Str_Of(g.start)
    if iso <> "" then
        dt = CreateObject("roDateTime")
        dt.FromISO8601String(iso)
        dt.ToLocalTime()
        return dt.AsDateString("short-weekday") + " " + Left(dt.AsTimeString(), 5)
    end if
    return Str_Of(g.status)
end function

function Rs_SignInHint() as string
    return Config_RoosterPortal() + "/link"
end function
