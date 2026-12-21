' At most sixteen completed eight-channel results. Never retain a provider lineup.
sub SportsChannels_Cancel(clearCache=false as boolean)
    if m.sportsChannelTask<>invalid
        m.sportsChannelTask.unobserveField("result") : m.sportsChannelTask.unobserveField("progress")
        m.sportsChannelTask.control="STOP" : m.sportsChannelTask=invalid
    end if
    m.sportsChannelRequest=invalid
    if clearCache then m.sportsChannelCache=[]
end sub

sub SportsChannels_Reset()
    SportsChannels_Cancel(true)
    if Bool_Of(m.sportsChannelPending,false) and m.livePage<>invalid then m.livePage.command={action:"cancelCategoryPlay",client:"sports"}
    if Bool_Of(m.sportsChannelPending,false)
        m.rsEventReturn=false : m.rsEventPlayed=false : m.calendarReturn=false : m.calendarPlayed=false
    end if
    m.sportsChannelPending=false : m.sportsGameReturn=invalid
end sub

function SportsChannels_Owned(state as dynamic) as boolean
    if type(state)<>"roAssociativeArray" then return false
    return state.profile=Iptv_Pid() and state.scope=Rs_PrefScope()
end function

sub SportsChannels_Start(idx as integer,game as object,autoPlay as boolean,force=false as boolean)
    SportsChannels_Cancel()
    if m.livePage=invalid then Rs_GameRender(idx,{matches:[]},false,"Add a Live TV source to find broadcasts.") : return
    info=m.livePage.callFunc("Live_LocalDiscoveryInfo")
    id=Str_Of(game.id)
    cacheKey=FormatJson([Iptv_Pid(),Rs_PrefScope(),info.signature,info.hidden,info.hiddenGroups,info.blocked,game,St_Get("rsSportPick_"+id,""),St_Get("rsSportBlock_"+id,{})])
    if type(m.sportsChannelCache)<>"roArray" then m.sportsChannelCache=[]
    now=CreateObject("roDateTime").AsSeconds()
    if not force
        for each cached in m.sportsChannelCache
            if cached.key=cacheKey and cached.expires>now
                Rs_GameRender(idx,{matches:cached.rows},autoPlay) : return
            end if
        end for
    end if
    m.sportsChannelRequest={idx:idx,game:game,autoPlay:autoPlay,key:cacheKey,profile:Iptv_Pid(),scope:Rs_PrefScope(),clock:CreateObject("roTimespan")}
    Sheet_Open({title:Str_Of(game.title),subtitle:"Finding broadcasts in your channel categories...",items:[{id:"close",label:L("Cerrar")}]},"rstvGameLoading",{})
    m.sportsChannelTask=CreateObject("roSGNode","IptvTask")
    m.sportsChannelTask.mode="localDiscovery"
    m.sportsChannelTask.params={profile:Iptv_Pid(),scope:Rs_PrefScope(),stations:[],query:"",sportsGame:game,hidden:info.hidden,hiddenGroups:info.hiddenGroups,blocked:info.blocked}
    m.sportsChannelTask.observeField("result","onSportsChannelsReady")
    m.sportsChannelTask.observeField("progress","onSportsChannelsProgress")
    m.sportsChannelTask.control="RUN"
end sub

sub onSportsChannelsProgress(event as object)
    if m.sportsChannelTask=invalid or not event.getRoSGNode().isSameNode(m.sportsChannelTask) then return
    state=m.sportsChannelRequest
    if not SportsChannels_Owned(state) or m.sheetHandler<>"rstvGameLoading" then return
    if state.clock.TotalMilliseconds()<500 then return
    state.clock.Mark() : progress=m.sportsChannelTask.progress
    Sheet_Open({title:Str_Of(state.game.title),subtitle:"Checked "+ToInt(progress.completed,0).ToStr()+" channel categories...",items:[{id:"close",label:L("Cerrar")}]},"rstvGameLoading",{})
end sub

sub onSportsChannelsReady(event as object)
    task=event.getRoSGNode()
    if m.sportsChannelTask=invalid or not task.isSameNode(m.sportsChannelTask) then return
    state=m.sportsChannelRequest : result=task.result
    SportsChannels_Cancel()
    if not SportsChannels_Owned(state) or m.sheetHandler<>"rstvGameLoading" then return
    if Str_Of(result.profile)<>state.profile or Str_Of(result.scope)<>state.scope then return
    status=""
    if not Bool_Of(result.ok,false) or ToInt(result.failures,0)>0
        status="Some channel categories could not load. Retry to check them."
    else
        m.sportsChannelCache.Push({key:state.key,expires:CreateObject("roDateTime").AsSeconds()+120,rows:result.sportsMatches})
        while m.sportsChannelCache.Count()>16
            m.sportsChannelCache.Shift()
        end while
    end if
    rows=result.sportsMatches
    if type(rows)<>"roArray" then rows=[]
    Rs_GameRender(state.idx,{matches:rows},state.autoPlay,status)
end sub

sub SportsChannels_Unavailable()
    m.sportsChannelPending=false
    if Bool_Of(m.calendarReturn,false)
        m.calendarReturn=false : m.calendarPlayed=false
        if m.calendar<>invalid then m.calendar.visible=true : m.calendar.setFocus(true)
    else if Bool_Of(m.rsEventReturn,false)
        m.rsEventReturn=false : m.rsEventPlayed=false
        if Rs_EventsActive() then Rs_EventsShow()
    end if
    state=m.sportsGameReturn
    if SportsChannels_Owned(state)
        m.rstvGames=state.games
        Rs_GameRender(state.idx,{matches:state.rows},false,"Channel unavailable. Retry or choose another feed.")
    end if
end sub
