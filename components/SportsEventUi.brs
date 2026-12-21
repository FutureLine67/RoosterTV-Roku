' One compact feed Task at a time. The UI owns the bounded per-profile cache.
sub Rs_EventsOpen()
    Rs_EventsCancel()
    scope = Rs_PrefScope()
    preferenceScope = Rs_EventPreferenceScope()
    if m.rsEventOwner <> preferenceScope or type(m.rsEventCache) <> "roAssociativeArray" then m.rsEventCache = Rs_EventCache()
    m.rsEventOwner = preferenceScope
    m.rsEvents = {active:true, ready:false, day:0, page:0, sport:"all", league:"all", settings:Rs_EventSettings(), followed:{}, feeds:[], games:[], next:0, failures:0, force:false, profile:Iptv_Pid(), scope:scope, preferenceScope:preferenceScope, navigation:Str_Of(m.nav.chosen), focusKey:""}
    Rs_EventsShow()
    SportsTask("sportsEventFollows", {})
end sub

function Rs_EventsActive() as boolean
    return type(m.rsEvents) = "roAssociativeArray" and m.rsEvents.active = true
end function

sub Rs_EventsCancel()
    Rs_MySportsCancel()
    if m.gamesTask <> invalid and (m.gamesTask.mode = "sportsEventFeed" or m.gamesTask.mode = "sportsEventFollows")
        m.gamesTask.unobserveField("result")
        m.gamesTask.control = "STOP"
        m.gamesTask = invalid
    end if
end sub

sub Rs_EventsReset()
    Rs_EventsCancel()
    if Rs_EventsActive() and (Left(Str_Of(m.sheetHandler),7) = "rsEvent" or m.sheetHandler = "rstvGame")
        m.sheet.visible = false
        m.sheetHandler = ""
    end if
    m.rsEvents = invalid
    m.rsEventCache = invalid
    m.rsEventOwner = ""
    m.rsEventReturn = false
    m.rsEventPlayed = false
    m.rstvGames = []
    Rs_EventsViewRelease()
end sub

sub Rs_EventsLoad(force = false as boolean)
    if not Rs_EventsActive() then return
    Rs_EventsCancel()
    state = m.rsEvents
    state.force = force
    state.polling = false
    state.checked = {}
    state.page = 0
    state.games = []
    state.failures = 0
    state.next = 0
    state.feeds = []
    state.activeLeagues = Rs_EventActive(Rs_EventCatalog(), state.settings, state.followed)
    for each league in state.activeLeagues
        if Str_Of(league.espnPath) <> "" then state.feeds.Push(league)
    end for
    state.allFeeds=state.feeds
    state.stamp = Rs_EventStamp(CreateObject("roDateTime").AsSeconds(), state.day)
    Rs_EventsShow()
    Rs_EventsNext()
end sub

sub Rs_EventsNext()
    if not Rs_EventsActive() or m.gamesTask <> invalid then return
    state = m.rsEvents
    if state.mySports=true then return
    if state.profile <> Iptv_Pid() or state.scope <> Rs_PrefScope() or state.navigation <> Str_Of(m.nav.chosen) then return
    now = CreateObject("roDateTime").AsSeconds()
    while state.next < state.feeds.Count()
        league = state.feeds[state.next]
        key = state.stamp + ":" + league.id
        games = invalid
        if not state.force then games = Rs_EventCacheGet(m.rsEventCache, key, now)
        if type(games) = "roArray"
            state.games.Append(games)
            state.checked[league.id]=m.rsEventCache.entries[key].expires-120
            state.next += 1
        else
            SportsTask("sportsEventFeed", {league:league, stamp:state.stamp})
            return
        end if
    end while
    if state.polling=true
        state.polling=false : state.feeds=state.allFeeds : state.next=state.feeds.Count()
    end if
    if m.sheetHandler = "rsEvents" then Rs_EventsShow(true)
end sub

sub onSportsEventsPoll(event as object)
    if m.rsEventView=invalid or not event.getRoSGNode().isSameNode(m.rsEventView) then return
    if not Rs_EventsActive() or m.gamesTask<>invalid or m.sheetHandler<>"rsEvents" then return
    if not m.rsEventView.visible or not m.rsEventView.isInFocusChain() then return
    state=m.rsEvents
    if state.mySports=true then return
    if state.ready<>true or state.polling=true or state.next<state.feeds.Count() then return
    if state.profile<>Iptv_Pid() or state.scope<>Rs_PrefScope() or state.navigation<>Str_Of(m.nav.chosen) then return
    now=CreateObject("roDateTime").AsSeconds()
    if Rs_EventStamp(now,state.day)<>state.stamp then Rs_EventsLoad() : return
    due=Rs_EventDue(state.allFeeds,state.games,state.checked,now)
    if due.Count()=0 then return
    state.polling=true : state.feeds=due : state.next=0 : state.force=true : state.failures=0
    Rs_EventsNext()
end sub

sub Rs_EventsResult(task as object, result as object)
    if not Rs_EventsActive() then return
    if task.mode = "sportsEventFollows"
        m.rsEvents.followed = Rs_EventFollowed(result.teams)
        m.rsEvents.ready = true
        Rs_EventsLoad()
        return
    end if
    state = m.rsEvents
    if task.params.stamp <> state.stamp then return
    state.checked[task.params.league.id]=CreateObject("roDateTime").AsSeconds()
    if Str_Of(result.error) <> ""
        state.failures += 1
    else
        Rs_EventCachePut(m.rsEventCache, state.stamp + ":" + task.params.league.id, result.games, CreateObject("roDateTime").AsSeconds())
        if state.polling=true then state.games=Rs_EventReplace(state.games,task.params.league.id,result.games) else state.games.Append(result.games)
    end if
    state.next += 1
    if m.sheetHandler = "rsEvents" then Rs_EventsShow(true)
    Rs_EventsNext()
end sub

sub Rs_EventsShow(preserve = false as boolean)
    if not Rs_EventsActive() then return
    state = m.rsEvents
    if state.mySports=true then Rs_MySportsDisplay() : return
    if state.ready <> true
        Rs_EventsDisplay({title:"All Events",subtitle:"Loading followed leagues…",items:[{id:"none",label:"Loading schedules…"},{id:"close",label:"Close"}],day:state.day,sport:state.sport,leagueCount:"0",sports:[],focusId:"events",pageText:"Loading…",ready:false})
        return
    end if
    if preserve and m.rsEventView<>invalid and m.rsEventView.isInFocusChain() then state.focusKey=m.rsEventView.focusId
    anchor=""
    if preserve then anchor=Str_Of(state.focusKey)
    page = Rs_EventPage(state.games, state.sport, state.league, state.page,anchor)
    state.page = page.page
    selected = Str_Of(state.focusKey)
    if m.sheetHandler = "rsEvents" and m.rsEventView <> invalid then selected = m.rsEventView.focusId
    items = []
    for each game in page.items
        label = Str_Of(game.title)
        if game.state <> "pre" and not Bool_Of(St_Get("sportsHideScores_" + Rs_EventPreferenceScope(), false), false)
            score = Rs_GameScore(game)
            if score <> "" then label += "  " + score
        end if
        label += "  ·  " + game.leagueShort + "  ·  " + Rs_GameWhen(game)
        items.Push({id:"event:" + game.eventKey, label:label, game:game})
    end for
    if items.Count() = 0
        message = "No games scheduled for these filters."
        if state.next < state.feeds.Count() then message = "Loading schedules…"
        items.Push({id:"none", label:message})
    end if
    if page.first > 0 then items.Push({id:"previousGames", label:"Previous games"})
    if page.first + 30 < page.total then items.Push({id:"nextGames", label:"Next games"})
    items.Push({id:"previousDay", label:"Previous day"})
    items.Push({id:"nextDay", label:"Next day"})
    items.Push({id:"today", label:"Today"})
    items.Push({id:"sport", label:"Sport · " + state.sport})
    items.Push({id:"league", label:"League · " + state.league})
    items.Push({id:"edit", label:"Showing " + state.activeLeagues.Count().ToStr() + " leagues · Edit League List"})
    items.Push({id:"scores", label:"Show / Hide Scores"})
    items.Push({id:"refresh", label:"Refresh"})
    items.Push({id:"my", label:"My Sports"})
    items.Push({id:"close", label:"Close"})
    focus = 0
    for i = 0 to items.Count() - 1
        if items[i].id = selected then focus = i
    end for
    state.focusKey = selected
    message = page.first.ToStr() + "–" + (page.first + page.items.Count()).ToStr() + " of " + page.total.ToStr() + " games"
    if page.items.Count() > 0 then message = (page.first + 1).ToStr() + "–" + (page.first + page.items.Count()).ToStr() + " of " + page.total.ToStr() + " games"
    if state.feeds.Count() > 0 and state.polling<>true then message += " · " + state.next.ToStr() + "/" + state.feeds.Count().ToStr() + " leagues loaded"
    if state.failures > 0 then message += " · " + state.failures.ToStr() + " unavailable; Refresh to retry"
    title = "All Events"
    dayLabel = Cal_OffsetDate(CreateObject("roDateTime").AsSeconds(),state.day).key
    if state.day = 0 then dayLabel = "Today"
    if state.day = -1 then dayLabel = "Yesterday"
    if state.day = 1 then dayLabel = "Tomorrow"
    title += " · " + dayLabel
    sports = [] : seen = {}
    for each game in state.games
        seen[game.sport] = true
    end for
    added = {}
    for each league in state.activeLeagues
        if seen.DoesExist(league.sport) and not added.DoesExist(league.sport)
            sports.Push(league.sport) : added[league.sport] = true
        end if
    end for
    if state.sport<>"all" and not added.DoesExist(state.sport) then sports.Push(state.sport)
    leagueTitle = "All leagues"
    for each league in state.activeLeagues
        if league.id=state.league then leagueTitle=league.name
    end for
    pageText="0 games"
    if page.total>0 then pageText=(page.first+1).ToStr()+"–"+(page.first+page.items.Count()).ToStr()+" of "+page.total.ToStr()+" games"
    Rs_EventsDisplay({title:title,subtitle:message,items:items,focus:focus,focusId:selected,day:state.day,sport:state.sport,
        sports:sports,leagueTitle:leagueTitle,leagueCount:state.activeLeagues.Count().ToStr(),pageText:pageText,stateCounts:page.counts,
        ready:true,hideScores:Bool_Of(St_Get("sportsHideScores_"+Rs_EventPreferenceScope(),false),false)})
end sub

sub Rs_EventsFilter(kind as string)
    state = m.rsEvents
    items = [{id:"all", label:"All " + kind + "s"}]
    seen = {}
    active = Rs_EventActive(Rs_EventCatalog(), state.settings, state.followed)
    for each league in active
        id = league.id
        label = league.name
        if kind = "sport"
            id = league.sport
            label = id
        else if state.sport <> "all" and state.sport <> league.sport
            id = ""
        end if
        if id <> "" and not seen.DoesExist(id)
            items.Push({id:id, label:label})
            seen[id] = true
        end if
    end for
    Sheet_Open({title:"Filter " + kind, items:items}, "rsEventFilter", {kind:kind})
end sub

sub Rs_EventsEditor(page = 0 as integer, selected = "" as string)
    state = m.rsEvents
    items = [{id:"region",label:"Region · " + state.settings.region}, {id:"on",label:"Turn all on"}, {id:"off",label:"Turn all off"}]
    catalog = Rs_EventCatalog()
    for i = page * 30 to page * 30 + 29
        if i >= catalog.Count() then exit for
        league = catalog[i]
        locked = state.followed.DoesExist(league.id)
        shown = locked or Rs_EventShown(league,state.settings)
        suffix = "Off"
        if shown then suffix = "On"
        if locked then suffix = "Followed · On"
        items.Push({id:"toggle:" + i.ToStr(),label:league.name + " · " + suffix})
    end for
    if page > 0 then items.Push({id:"previous",label:"Previous leagues"})
    if (page + 1) * 30 < catalog.Count() then items.Push({id:"next",label:"More leagues"})
    items.Push({id:"done",label:"Done"})
    focus = 0
    for i = 0 to items.Count() - 1
        if items[i].id = selected then focus = i
    end for
    Sheet_Open({title:"Edit League List",subtitle:"Followed leagues always stay enabled.",items:items,focus:focus},"rsEventEditor",{page:page})
end sub

function Rs_EventsChoice(handler as string, choice as string, data as dynamic) as boolean
    if Rs_EventsActive() and m.rsEvents.mySports=true and handler="rsEvents" then return Rs_MySportsChoice(choice)
    if not Rs_EventsActive() then return false
    state = m.rsEvents
    if handler = "rsEvents"
        if state.ready<>true and choice<>"close" and choice<>"my"
            Rs_EventsShow()
            return true
        end if
        if Left(choice,4)="day:"
            state.focusKey=choice
            state.day=ToInt(Mid(choice,5),0)
            if state.day < -7 then state.day=-7
            if state.day > 7 then state.day=7
            Rs_EventsLoad()
            return true
        else if Left(choice,6)="sport:"
            state.focusKey=choice : state.sport=Mid(choice,7) : state.league="all" : state.page=0
            Rs_EventsShow() : Rs_EventsNext()
            return true
        else if choice="tables" or choice="networks"
            Rs_EventsCancel()
            if choice="networks"
                Rs_Networks()
            else
                leagues=Rs_SportsLeagues() : items=[]
                for i=0 to leagues.Count()-1
                    items.Push({id:"league:"+i.ToStr(),label:leagues[i].n})
                end for
                Sheet_Open({title:"Tables",items:items},"tableLeagues",{leagues:leagues})
            end if
            return true
        end if
        if choice = "close" or choice = "my"
            Rs_EventsCancel()
            state.active = false
            Rs_EventsViewRelease()
            if choice = "my" then Rs_GamesSheet() else focusCurrent()
        else if Left(choice,6) = "event:"
            Rs_EventsCancel()
            state.focusKey = choice
            key = Mid(choice,7)
            m.rstvGames = state.games
            for i = 0 to state.games.Count() - 1
                if state.games[i].eventKey = key then Rs_GameOpen(i)
            end for
        else if choice = "sport" or choice = "league"
            Rs_EventsFilter(choice)
        else if choice = "edit"
            Rs_EventsCancel()
            Rs_EventsEditor()
        else if choice = "nextGames" or choice = "previousGames"
            if choice = "nextGames" then state.page += 1 else state.page -= 1
            Rs_EventsShow()
        else if choice = "previousDay" or choice = "nextDay" or choice = "today"
            if choice = "previousDay" and state.day > -7 then state.day -= 1
            if choice = "nextDay" and state.day < 7 then state.day += 1
            if choice = "today" then state.day = 0
            Rs_EventsLoad()
        else if choice = "refresh"
            Rs_EventsLoad(true)
        else if choice = "scores"
            key = "sportsHideScores_" + Rs_EventPreferenceScope()
            St_Set(key,not Bool_Of(St_Get(key,false),false))
            Rs_EventsShow()
        else
            Rs_EventsShow()
        end if
        return true
    else if handler = "rsEventFilter"
        state[data.kind] = choice
        if data.kind = "sport" then state.league = "all"
        state.page = 0
        Rs_EventsShow()
        Rs_EventsNext()
        return true
    else if handler = "rsEventEditor"
        if choice = "done"
            Rs_EventsLoad()
        else if choice = "previous" or choice = "next"
            page = data.page
            if choice = "next" then page += 1 else page -= 1
            Rs_EventsEditor(page)
        else if choice = "region"
            items = []
            for each region in ["US","UK","IE","CA","AU","OTHER"]
                items.Push({id:region,label:region})
            end for
            Sheet_Open({title:"Sports region",items:items},"rsEventRegion",{})
        else
            catalog = Rs_EventCatalog()
            if Left(choice,7) = "toggle:"
                league = catalog[ToInt(Mid(choice,8),0)]
                if not state.followed.DoesExist(league.id) then state.settings = Rs_EventSetShown(league,state.settings,not Rs_EventShown(league,state.settings))
            else if choice = "on" or choice = "off"
                for each league in catalog
                    if not state.followed.DoesExist(league.id) then state.settings = Rs_EventSetShown(league,state.settings,choice = "on")
                end for
            end if
            St_Set("sportsEventSettings_" + state.preferenceScope,state.settings)
            state.sport = "all"
            state.league = "all"
            Rs_EventsEditor(data.page,choice)
        end if
        return true
    else if handler = "rsEventRegion"
        state.settings.region = choice
        St_Set("sportsEventSettings_" + state.preferenceScope,state.settings)
        state.sport = "all"
        state.league = "all"
        Rs_EventsEditor()
        return true
    end if
    return false
end function

function Rs_EventsClosed(handler as string) as boolean
    if not Rs_EventsActive() then return false
    if m.rsEvents.mySports=true and m.rsEvents.followsChanged=true and (handler="rstvSports" or handler="rstvTeam" or handler="rstvLeague")
        Rs_GamesSheet(m.rsEvents.teamPage,m.rsEvents.sport,m.rsEvents.schedulePage)
        return true
    end if
    if handler = "rsEvents"
        Rs_EventsCancel()
        m.rsEvents.active = false
        Rs_EventsViewRelease()
        return false
    else if handler = "rsEventEditor" or handler = "rsEventRegion"
        Rs_EventsLoad()
        return true
    else if handler = "rsEventFilter" or handler = "rstvGame" or handler="rstvGameLoading" or handler="leagueNetworks" or handler="roosterFeed" or handler="tableLeagues" or handler="tableGroups" or handler="tableRows" or handler="tableTeam" or handler="rstvSports" or handler="rstvLeague" or handler="rstvTeam"
        Rs_EventsShow()
        Rs_EventsNext()
        return true
    end if
    return false
end function

sub Rs_EventsDisplay(cfg as object)
    if m.rsEventView=invalid
        component="SportsEventsView"
        if cfg.mySports=true then component="MySportsView"
        m.rsEventView=CreateObject("roSGNode",component)
        m.rsEventView.visible=false
        m.top.findNode("sportsEventsHost").appendChild(m.rsEventView)
        m.rsEventView.observeField("chosen","onSportsEventsChosen")
        m.rsEventView.observeField("closed","onSportsEventsClosed")
        m.rsEventView.observeField("navRequested","onSportsEventsNav")
        m.rsEventView.observeField("watchRequested","onSportsEventsWatch")
        m.rsEventView.observeField("refreshRequested","onSportsEventsPoll")
    end if
    m.sheet.visible=false
    m.sheetHandler="rsEvents" : m.sheetData={}
    m.rsEventView.config=cfg
    m.rsEventView.visible=true : m.nav.active="sports"
    m.rsEventView.setFocus(true)
end sub

function Rs_EventsViewVisible() as boolean
    return m.rsEventView<>invalid and m.rsEventView.visible
end function

sub Rs_EventsViewRelease()
    if m.rsEventView=invalid then return
    m.rsEventView.visible=false
    m.rsEventView.unobserveField("chosen") : m.rsEventView.unobserveField("closed") : m.rsEventView.unobserveField("navRequested")
    m.rsEventView.unobserveField("watchRequested")
    m.rsEventView.unobserveField("refreshRequested")
    m.rsEventView.getParent().removeChild(m.rsEventView)
    m.rsEventView=invalid
    if not Rs_EventsActive()
        if type(m.rsEvents)="roAssociativeArray" then m.rsEvents.games=[]
        m.rstvGames=[]
    end if
end sub

sub onSportsEventsChosen(event as object)
    view=event.getRoSGNode()
    if m.rsEventView=invalid or not view.isSameNode(m.rsEventView) then return
    choice=view.chosen
    if Rs_EventsActive()
        m.rsEvents.focusKey=choice
        if m.rsEvents.mySports=true then m.rsEvents.focusKey=view.focusId
    end if
    m.sheetHandler=""
    Rs_EventsChoice("rsEvents",choice,{})
end sub

sub onSportsEventsClosed(event as object)
    if m.rsEventView=invalid or not event.getRoSGNode().isSameNode(m.rsEventView) then return
    Rs_EventsClosed("rsEvents")
    m.sheetHandler=""
    m.nav.setFocus(true)
end sub

sub onSportsEventsNav(event as object)
    if m.rsEventView=invalid or not event.getRoSGNode().isSameNode(m.rsEventView) then return
    Rs_EventsCancel()
    m.area="nav"
    m.nav.setFocus(true)
end sub

sub onSportsEventsWatch(event as object)
    view=event.getRoSGNode()
    if m.rsEventView=invalid or not view.isSameNode(m.rsEventView) or not Rs_EventsActive() then return
    key=view.watchRequested
    Rs_EventsCancel()
    m.rsEvents.focusKey=key
    if m.rsEvents.mySports=true then m.rsEvents.focusKey=view.focusId
    m.rstvGames=m.rsEvents.games
    for i=0 to m.rstvGames.Count()-1
        game=m.rstvGames[i]
        if "event:"+game.eventKey=key
            matches=invalid
            if m.livePage<>invalid then matches=m.livePage.callFunc("Live_MatchGame",game)
            if type(matches)="roAssociativeArray" and type(matches.matches)="roArray" and matches.matches.Count()>0
                Rs_PlayChannel(Str_Of(matches.matches[0].key))
            else
                Rs_GameOpen(i,true)
            end if
            return
        end if
    end for
end sub
