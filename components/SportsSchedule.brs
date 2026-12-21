' Compact Android-compatible regional schedule models. No SceneGraph nodes here.
function Rs_EventCatalog() as object
    if type(m.rsEventCatalog) <> "roArray" then m.rsEventCatalog = ParseJson(ReadAsciiFile("pkg:/assets/sports-leagues.json"))
    if type(m.rsEventCatalog) <> "roArray" then return []
    return m.rsEventCatalog
end function

function Rs_EventContains(list as object, value as string) as boolean
    for each item in list
        if item = value then return true
    end for
    return false
end function

function Rs_EventRegion(locale as string) as string
    parts = UCase(locale.Replace("-", "_")).Split("_")
    country = parts[parts.Count() - 1]
    if country = "GB" then country = "UK"
    if country = "NZ" then country = "AU"
    if country = "PR" then country = "US"
    if Rs_EventContains(["US", "UK", "IE", "CA", "AU"], country) then return country
    return "OTHER"
end function

function Rs_EventSettings() as object
    saved = St_Get("sportsEventSettings_" + Rs_EventPreferenceScope(), invalid)
    if type(saved) <> "roAssociativeArray" then saved = {}
    if not Rs_EventContains(["US", "UK", "IE", "CA", "AU", "OTHER"], Str_Of(saved.region))
        saved.region = Rs_EventRegion(CreateObject("roDeviceInfo").GetCurrentLocale())
    end if
    if type(saved.hiddenLeagues) <> "roArray" then saved.hiddenLeagues = []
    return saved
end function

function Rs_EventPreferenceScope() as string
    scope = Rs_PrefScope()
    if scope <> "" then return scope
    return "guest_" + Iptv_Pid()
end function

function Rs_EventShown(league as object, settings as object) as boolean
    if Rs_EventContains(league.regions, settings.region) then return not Rs_EventContains(settings.hiddenLeagues, league.id)
    return Rs_EventContains(settings.hiddenLeagues, "+" + league.id)
end function

function Rs_EventSetShown(league as object, settings as object, on as boolean) as object
    hidden = []
    for each id in settings.hiddenLeagues
        if id <> league.id and id <> "+" + league.id then hidden.Push(id)
    end for
    regional = Rs_EventContains(league.regions, settings.region)
    if not on and regional then hidden.Push(league.id)
    if on and not regional then hidden.Push("+" + league.id)
    return {region:settings.region, hiddenLeagues:hidden}
end function

function Rs_EventFollowed(teams as object) as object
    followed = {}
    for each team in teams
        id = Str_Of(team.l)
        if id <> "" then followed[id] = true
    end for
    return followed
end function

function Rs_EventActive(catalog as object, settings as object, followed as object) as object
    out = []
    for each league in catalog
        if followed.DoesExist(league.id) or Rs_EventShown(league, settings) then out.Push(league)
    end for
    return out
end function

function Rs_EventStamp(now as integer, day as integer) as string
    target = Cal_OffsetDate(now, day)
    return target.year.ToStr() + Cal_Pad(target.month) + Cal_Pad(target.day)
end function

function Rs_EventFeed(league as object, stamp as string) as object
    games = []
    if Str_Of(league.espnPath) = "" then return {games:games, error:""}
    feed = Rs_Espn(league.espnPath, "scoreboard?dates=" + stamp + "&limit=1000" + Str_Of(league.query))
    if type(feed) <> "roAssociativeArray" or type(feed.events) <> "roArray" then return {games:games, error:"Events could not load."}
    leagueLogo=""
    if type(feed.leagues)="roArray" and feed.leagues.Count()>0 and type(feed.leagues[0])="roAssociativeArray"
        logos=feed.leagues[0].logos
        if type(logos)="roArray" and logos.Count()>0 and type(logos[0])="roAssociativeArray" then leagueLogo=Str_Of(logos[0].href)
    end if
    if Left(LCase(leagueLogo),8)<>"https://" then leagueLogo=""
    for each event in feed.events
        if type(event) = "roAssociativeArray" and type(event.competitions) = "roArray" and event.competitions.Count() > 0
            game = Rs_EventGame(event, league)
            if game <> invalid then game.leagueLogo=leagueLogo : games.Push(game)
        end if
    end for
    return {games:games, error:""}
end function

function Rs_EventGame(event as object, league as object) as dynamic
    comp = event.competitions[0]
    if type(comp) <> "roAssociativeArray" then return invalid
    if type(comp.competitors) = "roArray" and comp.competitors.Count() = 2
        game = Rs_GameOf(event, league.id, {})
    else
        game = {id:Str_Of(event.id), league:league.id, title:Str_Of(event.name), start:Str_Of(event.date), state:"pre", status:"", home:{}, away:{}, networks:[], watch:false}
        if type(comp.broadcasts) = "roArray"
            for each broadcast in comp.broadcasts
                if type(broadcast) = "roAssociativeArray" and type(broadcast.names) = "roArray" then game.networks.Append(broadcast.names)
            end for
        end if
        eventStatus=event.status
        if type(eventStatus)<>"roAssociativeArray" or type(eventStatus.type)<>"roAssociativeArray" then eventStatus=comp.status
        if type(eventStatus)="roAssociativeArray" and type(eventStatus.type)="roAssociativeArray"
            game.state=Str_Of(eventStatus.type.state)
            game.status=Str_Of(eventStatus.type.shortDetail)
        end if
    end if
    if game = invalid then return invalid
    if game.title = "" or Str_Of(game.home.n) = "" or Str_Of(game.away.n) = "" then game.title = Str_Of(event.name)
    game.sport = league.sport
    game.leagueName = league.name
    game.leagueShort = league.short
    game.eventKey = league.id + ":" + game.id
    rank = "3"
    if game.state = "in" then rank = "0"
    if game.state = "pre" then rank = "1"
    if game.state = "post" then rank = "2"
    game.sortKey = rank + game.start + game.eventKey
    return game
end function

function Rs_EventPage(games as object, sport as string, league as string, page as integer, focusKey = "" as string) as object
    filtered = []
    counts = {}
    for each game in games
        if (sport = "all" or game.sport = sport) and (league = "all" or game.league = league)
            filtered.Push(game)
            phase=Str_Of(game.state)
            if not counts.DoesExist(phase) then counts[phase]=0
            counts[phase]++
        end if
    end for
    filtered.SortBy("sortKey")
    if Left(focusKey,6)="event:"
        for i=0 to filtered.Count()-1
            if "event:"+filtered[i].eventKey=focusKey then page=Fix(i/30) : exit for
        end for
    end if
    pages = Fix((filtered.Count() + 29) / 30)
    if page >= pages then page = pages - 1
    if page < 0 then page = 0
    first = page * 30
    items = []
    for i = first to first + 29
        if i >= filtered.Count() then exit for
        items.Push(filtered[i])
    end for
    return {items:items, total:filtered.Count(), first:first, page:page,counts:counts}
end function

function Rs_EventDue(leagues as object, games as object, checked as object, now as integer) as object
    fast={}
    for each game in games
        near=false
        if game.state="pre" and Str_Of(game.start)<>""
            clock=CreateObject("roDateTime") : clock.FromISO8601String(game.start)
            start=clock.AsSeconds()
            near=start>=now-900 and start<=now+600
        end if
        if game.state="in" or near then fast[game.league]=true
    end for
    due=[]
    for each league in leagues
        interval=300
        if fast.DoesExist(league.id) then interval=30
        last=0
        if checked.DoesExist(league.id) then last=checked[league.id]
        if Str_Of(league.espnPath)<>"" and now-last>=interval then due.Push(league)
    end for
    return due
end function

function Rs_EventReplace(games as object, league as string, replacement as object) as object
    out=[]
    for each game in games
        if game.league<>league then out.Push(game)
    end for
    out.Append(replacement)
    return out
end function

function Rs_EventCache() as object
    return {entries:{}, order:[], count:0}
end function

function Rs_EventCacheGet(cache as object, key as string, now as integer) as dynamic
    entry = cache.entries[key]
    if type(entry) = "roAssociativeArray" and entry.expires > now then return entry.games
    return invalid
end function

sub Rs_EventCachePut(cache as object, key as string, games as object, now as integer)
    order = []
    for each id in cache.order
        if id <> key then order.Push(id)
    end for
    if cache.entries.DoesExist(key) then cache.count -= cache.entries[key].games.Count()
    cache.entries[key] = {games:games, expires:now + 120}
    cache.count += games.Count()
    order.Push(key)
    while order.Count() > 96 or (cache.count > 1500 and order.Count() > 1)
        id = order.Shift()
        cache.count -= cache.entries[id].games.Count()
        cache.entries.Delete(id)
    end while
    cache.order = order
end sub
