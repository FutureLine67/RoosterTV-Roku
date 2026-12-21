sub CalendarChannelCancel()
    if m.calendarChannelTask<>invalid
        m.calendarChannelTask.unobserveField("result") : m.calendarChannelTask.control="STOP" : m.calendarChannelTask=invalid
    end if
    if Bool_Of(m.calendarChannelPending,false) and m.livePage<>invalid then m.livePage.command={action:"cancelCategoryPlay",client:"calendar"}
    if Bool_Of(m.calendarChannelPending,false) then m.calendarReturn=false : m.calendarPlayed=false
    m.calendarChannelPending=false : m.calendarChannelOwner=invalid
end sub

sub CalendarChannelPlay(entry as object)
    CalendarChannelCancel()
    if m.livePage=invalid then Toast_Show("Add a Live TV source to watch this programme.") : return
    loaded=m.livePage.callFunc("Live_CalendarChannel",entry)
    if type(loaded)="roAssociativeArray" and Str_Of(loaded.key)<>"" then Rs_PlayChannel(loaded.key) : return
    info=m.livePage.callFunc("Live_LocalDiscoveryInfo")
    m.calendarChannelOwner={profile:Iptv_Pid(),scope:Rs_PrefScope(),entry:entry}
    Sheet_Open({title:Str_Of(entry.title),subtitle:"Finding the saved channel in its source...",items:[{id:"close",label:L("Cerrar")}]},"calendarChannelLoading",{})
    m.calendarChannelTask=CreateObject("roSGNode","IptvTask")
    m.calendarChannelTask.mode="localDiscovery"
    m.calendarChannelTask.params={profile:Iptv_Pid(),scope:Rs_PrefScope(),stations:[],query:"",calendarTarget:entry,hidden:info.hidden,hiddenGroups:info.hiddenGroups,blocked:info.blocked}
    m.calendarChannelTask.observeField("result","onCalendarChannelReady")
    m.calendarChannelTask.control="RUN"
end sub

sub onCalendarChannelReady(event as object)
    task=event.getRoSGNode()
    if m.calendarChannelTask=invalid or not task.isSameNode(m.calendarChannelTask) then return
    owner=m.calendarChannelOwner : result=task.result
    CalendarChannelCancel()
    if not SportsChannels_Owned(owner) or m.sheetHandler<>"calendarChannelLoading" then return
    if Str_Of(result.profile)<>owner.profile or Str_Of(result.scope)<>owner.scope then return
    m.sheet.visible=false : m.sheet.setFocus(false) : m.sheetHandler=""
    if type(result.calendarChannel)<>"roAssociativeArray"
        CalendarChannelUnavailable() : return
    end if
    hit=result.calendarChannel
    m.calendarChannelPending=true
    Rs_PlayChannel(hit.key,hit.category,invalid,"calendar")
end sub

sub CalendarChannelUnavailable()
    m.calendarChannelPending=false : m.calendarReturn=false : m.calendarPlayed=false
    if m.calendar<>invalid
        m.calendar.visible=true : m.calendar.setFocus(true)
        m.nav.active="calendar"
    end if
    Toast_Show("Saved channel unavailable. Refresh your sources and select the programme to retry.")
end sub
