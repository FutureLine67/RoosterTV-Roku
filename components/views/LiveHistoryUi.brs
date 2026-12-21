' Keep history IO off the UI thread. Only compact keys are queued, never lineups.
sub Live_AccountHistoryRequest(key="" as string,addToRecent=true as boolean)
    scope=Rs_PrefScope()
    if not Rs_SignedIn() or scope="" or Bool_Of(m.lazy,false) then return
    if m.historyScope<>scope
        if m.historyTask<>invalid then m.historyTask.unobserveField("result") : m.historyTask.control="STOP"
        m.historyTask=invalid : m.historyQueue=[] : m.historyRemote=invalid : m.historyMapped=invalid
        m.historyScope=scope
    end if
    if key="" and (m.historyRemote<>invalid or m.historyTask<>invalid) then return
    if type(m.historyQueue)<>"roArray" then m.historyQueue=[]
    if m.historyQueue.Count()>=30 then m.historyQueue.Shift()
    m.historyQueue.Push({profile:Iptv_Pid(),scope:scope,key:key,addToRecent:addToRecent})
    Live_AccountHistoryNext()
end sub

sub Live_AccountHistoryNext()
    if m.historyTask<>invalid or type(m.historyQueue)<>"roArray" then return
    if m.historyQueue.Count()=0 then return
    request=m.historyQueue.Shift()
    if request.profile<>Iptv_Pid() or request.scope<>Rs_PrefScope()
        m.historyQueue=[] : m.historyRemote=invalid : m.historyMapped=invalid
        return
    end if
    task=CreateObject("roSGNode","IptvTask")
    task.mode="liveHistory" : task.params=request
    task.observeField("result","Live_AccountHistoryReady")
    m.historyTask=task : task.control="RUN"
end sub

sub Live_AccountHistoryReady(event as object)
    task=event.GetRoSGNode()
    if m.historyTask=invalid then return
    if not task.isSameNode(m.historyTask) then return
    result=task.result : task.unobserveField("result") : m.historyTask=invalid
    if result.profile<>Iptv_Pid() or result.scope<>Rs_PrefScope()
        m.historyQueue=[] : m.historyRemote=invalid : m.historyMapped=invalid
        return
    end if
    if result.ok
        m.historyRemote=result.recent
        Live_AccountHistoryMap()
        if m.loaded and m.top.active and m.mode="guide"
            Live_BuildGroups() : Live_ApplyGroup(false)
        end if
    else if Str_Of(task.params.key)<>""
        ' A later genuine playing event may retry; never spin a network loop.
        m.historyRecordedKey=""
    end if
    Live_AccountHistoryNext()
end sub

sub Live_AccountHistoryMap()
    if m.historyScope<>Rs_PrefScope() or type(m.historyRemote)<>"roArray" or type(m.all)<>"roArray" or Bool_Of(m.lazy,false) then return
    if type(m.historySources)<>"roArray" then return
    ' Pair identities with the loaded rows. An asynchronous setup task can
    ' refresh registry contents independently of this channel snapshot.
    mapped=GuideCalendar_MapKeys(m.all,m.historySources,m.historyRemote)
    m.historyMapped=mapped
end sub

sub Live_AccountHistoryWatched(channel as object,addToRecent as boolean)
    ' A category-only Xtream page cannot establish Android's global duplicate
    ' suffix. Do not publish a guessed canonical identity from such a page.
    if Bool_Of(m.lazy,false) or not Rs_SignedIn() then return
    if type(m.historySources)<>"roArray" then return
    lists=m.historySources : source=GuideCalendar_Source(channel.k,lists)
    accountSource=false
    for each playlist in lists
        if Str_Of(playlist.acct)<>"" and Str_Of(playlist.acct)=source then accountSource=true
    end for
    if not accountSource then return
    hint={source:source,guide:Str_Of(channel.e)}
    found=GuideCalendar_Find(m.all,lists,channel.k,"",hint)
    if found.canonical<>"" then Live_AccountHistoryRequest(found.canonical,addToRecent)
end sub
