' One metadata worker at a time; UI remains interactive between requests.
sub CalendarFeedBegin(targets as dynamic)
    if type(targets) <> "roArray" then targets = []
    owner = Rs_PrefScope()
    if m.calendarFeedOwner <> owner or type(m.calendarFeedCache) <> "roAssociativeArray"
        m.calendarFeedCache = {} : m.calendarFeedOrder = []
    end if
    m.calendarFeedOwner = owner
    m.calendarFeed = {scope:owner, profile:Iptv_Pid(), targets:targets, next:0, failures:0, warning:Str_Of(m.calendar.status)}
    m.calendar.following = targets
    if m.calendarFeedTimer = invalid
        m.calendarFeedTimer = CreateObject("roSGNode", "Timer")
        m.calendarFeedTimer.duration = 0.52
        m.calendarFeedTimer.observeField("fire", "CalendarFeedNext")
        m.top.appendChild(m.calendarFeedTimer)
    end if
    if m.calendar.tab = "airing" then onCalendarTab() else CalendarFeedNext()
end sub

sub CalendarFeedNext()
    state = m.calendarFeed
    if type(state) <> "roAssociativeArray" or m.calendar = invalid then return
    if m.calendarEpisodeTask <> invalid or not m.calendar.visible then return
    if state.scope <> Rs_PrefScope() or state.profile <> Iptv_Pid() or m.nav.chosen <> "calendar" then CalendarFeedCancel() : return
    now = CreateObject("roDateTime").AsSeconds()
    while state.next < state.targets.Count()
        seed = state.targets[state.next] : state.next++
        if seed.type = "game" or (seed.type = "series" and CreateObject("roRegex", "^tt[0-9]+$", "").IsMatch(seed.id))
            cached = m.calendarFeedCache[seed.id]
            if type(cached) = "roAssociativeArray" and now-cached.at < cached.ttl
                CalendarFeedAppend(cached.entries)
            else
                task = CreateObject("roSGNode", "IptvTask")
                task.mode = "calendarEpisodes"
                if seed.type="game" then task.mode="calendarSports"
                task.params = {seed:seed, profile:state.profile, scope:state.scope}
                task.observeField("result", "CalendarFeedReady")
                m.calendarEpisodeTask = task
                m.calendar.status = "Calendar dates · " + state.next.ToStr() + " of " + state.targets.Count().ToStr()
                task.control = "RUN"
                return
            end if
        end if
    end while
    m.calendar.status = state.warning
    if state.failures > 0 then m.calendar.status = "Some calendar dates could not load. Refresh to try again."
end sub

sub CalendarFeedReady(event as object)
    task = event.GetRoSGNode()
    if m.calendarEpisodeTask = invalid then return
    if not task.isSameNode(m.calendarEpisodeTask) then return
    result = task.result
    task.unobserveField("result")
    m.calendarEpisodeTask = invalid
    state = m.calendarFeed
    if type(state) <> "roAssociativeArray" or m.calendar = invalid then return
    if result.scope <> state.scope or state.scope <> Rs_PrefScope() or result.profile <> Iptv_Pid() or m.nav.chosen <> "calendar" then return
    ttl = 10800
    if result.kind="game" then ttl=600
    if not result.ok then ttl = 120 : state.failures++
    m.calendarFeedCache[result.id] = {entries:result.entries, at:CreateObject("roDateTime").AsSeconds(), ttl:ttl}
    order = []
    for each id in m.calendarFeedOrder
        if id <> result.id then order.Push(id)
    end for
    order.Push(result.id)
    while order.Count() > 150
        m.calendarFeedCache.Delete(order.Shift())
    end while
    m.calendarFeedOrder = order
    CalendarFeedAppend(result.entries)
    m.calendarFeedTimer.control = "START"
end sub

sub CalendarFeedAppend(entries as dynamic)
    if type(entries) <> "roArray" or m.calendar = invalid then return
    seen = {}
    for each row in m.calendarEntries
        id = Str_Of(row.id)
        if id <> "" then seen[id] = true
    end for
    for each row in entries
        if not seen.DoesExist(row.id) then m.calendarEntries.Push(row) : seen[row.id] = true
    end for
    m.calendarEntries.SortBy("time")
    kept=[] : games=0
    for each row in m.calendarEntries
        if row.type="game" then games++
        if row.type<>"game" or games<=500 then kept.Push(row)
    end for
    m.calendarEntries=kept
    m.calendar.entries = m.calendarEntries
end sub

sub CalendarFeedCancel()
    CalendarPreferenceCancel()
    CalendarDailyCancel()
    if m.calendarCandidateTask <> invalid
        m.calendarCandidateTask.unobserveField("result")
        m.calendarCandidateTask.control = "STOP"
        m.calendarCandidateTask = invalid
    end if
    if m.calendarEpisodeTask <> invalid
        m.calendarEpisodeTask.unobserveField("result")
        m.calendarEpisodeTask.control = "STOP"
        m.calendarEpisodeTask = invalid
    end if
    if m.calendarFeedTimer <> invalid then m.calendarFeedTimer.control = "STOP"
    m.calendarFeed = invalid
end sub

sub onCalendarFollowingSelected()
    index = m.calendar.followingIndex
    seeds = m.calendar.following
    if type(seeds) <> "roArray" or index < 0 or index >= seeds.Count() then return
    seed = seeds[index]
    if seed.type="game" then Rs_GamesSheet() : return
    CalendarOpenDetails(seed.id, seed.type, seed.name, seed.poster, seed.background, "", "", "")
end sub

sub CalendarOpenDetails(id as string,kind as string,name as string,poster as string,background as string,summary as string,video as string,episodeLabel as string)
    parent = CreateObject("roSGNode", "ContentNode")
    item = Content_Item(parent, {metaId:id, kind:kind, title:name, poster:poster, background:background, description:summary, videoId:video, episodeLabel:episodeLabel})
    openDetails(item)
    if video <> ""
        m.ctx.calendarVideo = video
        m.ctx.calendarLabel = episodeLabel
    end if
end sub

function CalendarPlaySelection() as boolean
    video=Str_Of(m.ctx.calendarVideo)
    if video="" then return false
    parts=video.Split(":")
    if parts.Count()<3 then return false
    season=ToInt(parts[parts.Count()-2],0) : episode=ToInt(parts[parts.Count()-1],0)
    if season<=0 or episode<=0 then return false
    if type(m.ctx.seasons)="roArray"
        for each group in m.ctx.seasons
            for each row in group.episodes
                if ToInt(row.season,0)=season and ToInt(row.episode,0)=episode
                    pickEpisodeVideo(group,row)
                    m.ctx.calendarVideo=video
                    return true
                end if
            end for
        end for
    end if
    setVideo(video,[])
    m.ctx.epSeason=season : m.ctx.epEpisode=episode
    m.ctx.episodeLabel=Str_Of(m.ctx.calendarLabel)
    fetchStreams()
    return true
end function

sub CalendarEpisodeDetails(entry as object)
    entry=CalSeen_Private(entry,m.calendarSeen,Bool_Of(m.calendarPreferences.hideSpoilers,true))
    label = "S"+Str_Any(entry.season)+" · E"+Str_Any(entry.episode)+" · "+Str_Of(entry.episodeTitle)
    Sheet_Open({title:entry.name,subtitle:label+Chr(10)+Cal_LocalDay(entry.time)+" · "+Str_Of(entry.channel),body:Str_Of(entry.summary),items:[{id:"sources",label:"Find in my enabled sources"},{id:"details",label:"Show details"}]},"calendarEpisode",{entry:entry})
end sub

sub CalendarEpisodeAction(choice as string,data as object)
    entry = data.entry
    if choice = "details"
        CalendarOpenDetails(entry.content,"series",entry.name,entry.poster,entry.background,entry.summary,entry.content+":"+Str_Any(entry.season)+":"+Str_Any(entry.episode),Str_Of(entry.episodeTitle))
    else if choice = "sources"
        if m.calendarCandidateTask <> invalid then return
        task = CreateObject("roSGNode", "IptvTask")
        task.mode = "calendarCandidates"
        task.params = {name:entry.name,kind:"series",profile:Iptv_Pid(),scope:Rs_PrefScope()}
        m.calendarCandidateEntry = entry
        task.observeField("result", "CalendarCandidatesReady")
        m.calendarCandidateTask = task
        task.control = "RUN"
    end if
end sub

sub CalendarCandidatesReady(event as object)
    task = event.GetRoSGNode()
    if m.calendarCandidateTask = invalid then return
    if not task.isSameNode(m.calendarCandidateTask) then return
    result = task.result
    task.unobserveField("result") : m.calendarCandidateTask = invalid
    if result.profile <> Iptv_Pid() or result.scope <> Rs_PrefScope() or m.nav.chosen <> "calendar" then return
    items = []
    for i = 0 to result.rows.Count()-1
        items.Push({id:i.ToStr(),label:result.rows[i].name})
    end for
    if items.Count() = 0 then Toast_Show("No matching show in your loaded sources.") : return
    Sheet_Open({title:"Choose a source",items:items},"calendarCandidate",{rows:result.rows,entry:m.calendarCandidateEntry})
end sub

sub CalendarCandidateAction(choice as string,data as object)
    index = ToInt(choice,-1)
    if index < 0 or index >= data.rows.Count() then return
    hit = data.rows[index] : entry = data.entry
    video = hit.id+":"+Str_Any(entry.season)+":"+Str_Any(entry.episode)
    CalendarOpenDetails(hit.id,"series",hit.name,hit.poster,entry.background,entry.summary,video,entry.episodeTitle)
end sub

sub CalendarFeedReset()
    CalendarFeedCancel()
    m.calendarFeedCache = invalid
    m.calendarFeedOrder = []
    m.calendarFeedOwner = ""
    m.calendarDailyCache = invalid
end sub

sub onCalendarRefresh()
    m.calendarFeedCache = {}
    m.calendarFeedOrder = []
    m.calendarDailyCache = invalid
    OpenProgrammeCalendar()
end sub

sub CalendarDailyCancel()
    if m.calendarDailyTask <> invalid
        m.calendarDailyTask.unobserveField("result")
        m.calendarDailyTask.control = "STOP"
        m.calendarDailyTask = invalid
    end if
end sub

sub onCalendarTab()
    if m.calendar = invalid or not m.calendar.visible then return
    CalendarDailyCancel()
    if m.calendar.tab <> "airing" then CalendarFeedNext() : return
    if m.calendarEpisodeTask <> invalid
        m.calendarEpisodeTask.unobserveField("result")
        m.calendarEpisodeTask.control = "STOP"
        m.calendarEpisodeTask = invalid
        if type(m.calendarFeed) = "roAssociativeArray" then m.calendarFeed.next -= 1
    end if
    if m.calendarFeedTimer <> invalid then m.calendarFeedTimer.control = "STOP"
    now=CreateObject("roDateTime").AsSeconds() : day=Cal_LocalDay(now)
    saved=m.calendarDailyCache
    if type(saved)="roAssociativeArray"
        if saved.scope=Rs_PrefScope() and saved.day=day and now-saved.at<7200
            m.calendar.daily=saved.entries : m.calendar.status=""
            return
        end if
    end if
    task=CreateObject("roSGNode","IptvTask")
    task.mode="calendarAiring"
    task.params={profile:Iptv_Pid(),scope:Rs_PrefScope(),day:day}
    task.observeField("result","CalendarDailyReady")
    m.calendarDailyTask=task
    m.calendar.status="Loading today’s TV and streaming episodes..."
    task.control="RUN"
end sub

sub CalendarDailyReady(event as object)
    task=event.GetRoSGNode()
    if m.calendarDailyTask=invalid then return
    if not task.isSameNode(m.calendarDailyTask) then return
    result=task.result
    task.unobserveField("result") : m.calendarDailyTask=invalid
    if m.calendar=invalid or result.scope<>Rs_PrefScope() or result.profile<>Iptv_Pid() or m.nav.chosen<>"calendar" or m.calendar.tab<>"airing" then return
    m.calendar.daily=result.entries
    m.calendar.status=""
    if result.ok
        m.calendarDailyCache={scope:result.scope,day:result.day,at:CreateObject("roDateTime").AsSeconds(),entries:result.entries}
    else
        m.calendar.status="Some broadcasts could not load. Refresh to try again."
    end if
end sub
