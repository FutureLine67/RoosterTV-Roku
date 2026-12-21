sub CalendarPreferenceOpen()
    if not ProgrammeCalendarVisible() then return
    request=m.calendar.optionsRequest
    CalendarFeedCancel()
    if m.calendarTask<>invalid
        m.calendarTask.unobserveField("result") : m.calendarTask.control="STOP" : m.calendarTask=invalid
    end if
    target={}
    if type(request.target)="roAssociativeArray" then target=request.target
    m.calendarPreference={target:target,identity:Str_Of(request.identity),profile:Iptv_Pid(),scope:Rs_PrefScope(),loaded:false,hidden:false,page:0,error:""}
    if m.calendarPreferencesOwner=Rs_PrefScope() and type(m.calendarPreferences)="roAssociativeArray"
        m.calendarPreference.loaded=true : m.calendarPreference.value=m.calendarPreferences
    end if
    CalendarPreferenceRender()
    if not m.calendarPreference.loaded then CalendarPreferenceTask("",{})
end sub

sub CalendarPreferenceTask(action as string,target as object)
    state=m.calendarPreference
    if type(state)<>"roAssociativeArray" or m.calendarPreferenceTask<>invalid then return
    task=CreateObject("roSGNode","IptvTask")
    task.mode="calendarPreferences"
    if action<>"" then task.mode="calendarEdit"
    task.params={profile:state.profile,scope:state.scope,action:action,target:target}
    task.observeField("result","CalendarPreferenceReady")
    m.calendarPreferenceTask=task : state.error=""
    CalendarPreferenceRender()
    task.control="RUN"
end sub

sub CalendarPreferenceReady(event as object)
    task=event.GetRoSGNode()
    if m.calendarPreferenceTask=invalid then return
    if not task.isSameNode(m.calendarPreferenceTask) then return
    result=task.result : task.unobserveField("result") : m.calendarPreferenceTask=invalid
    state=m.calendarPreference
    if type(state)<>"roAssociativeArray" or not ProgrammeCalendarVisible() then return
    if result.profile<>Iptv_Pid() or result.scope<>Rs_PrefScope() or state.profile<>Iptv_Pid() or state.scope<>Rs_PrefScope() or m.nav.chosen<>"calendar" then return
    if result.ok
        state.value=result.preferences : state.loaded=true
        m.calendarPreferences=result.preferences : m.calendarPreferencesOwner=state.scope
        m.calendar.hideSpoilers=result.preferences.hideSpoilers : m.calendar.hideWatched=result.preferences.hideWatched
        if task.mode="calendarEdit"
            if task.params.action="hide" then state.hidden=true
            m.calendarEntries=CalPrefs_Filter(m.calendarEntries,result.preferences.hidden)
            m.calendar.entries=m.calendarEntries
            m.calendar.following=CalPrefs_Filter(m.calendar.following,result.preferences.hidden)
        end if
    else
        state.error=Str_Of(result.error)
        if state.error="" then state.error="Could not save Calendar preferences. Try again."
    end if
    CalendarPreferenceRender()
end sub

sub CalendarPreferenceRender()
    state=m.calendarPreference
    if type(state)<>"roAssociativeArray" then return
    title="Calendar options" : subtitle=Str_Of(state.target.name) : items=[]
    if m.calendarPreferenceTask<>invalid
        subtitle="Loading Calendar preferences..."
        if state.loaded then subtitle="Saving..."
    else if not state.loaded
        items.Push({id:"retry",label:"Try again"})
    else if state.hidden
        title="Hidden from Calendar"
        rows=state.value.hidden : pages=Fix((rows.Count()+19)/20)
        if pages<1 then pages=1
        if state.page>=pages then state.page=pages-1
        start=state.page*20
        for i=start to start+19
            if i>=rows.Count() then exit for
            name=Str_Of(rows[i].name)
            if name="" then name=Str_Of(rows[i].id)
            items.Push({id:"unhide:"+i.ToStr(),label:"Unhide · "+name})
        end for
        subtitle="No hidden shows or movies."
        if rows.Count()>0 then subtitle=rows.Count().ToStr()+" hidden · "+(state.page+1).ToStr()+" / "+pages.ToStr()
        if state.page>0 then items.Push({id:"previous",label:"Previous"})
        if state.page<pages-1 then items.Push({id:"next",label:"More hidden items"})
        items.Push({id:"options",label:"Calendar options"})
    else
        target=state.target
        if Str_Of(target.id)<>"" and target.type="airing"
            if CalPrefs_Has(state.value.follows,target.id) then items.Push({id:"removeAiring",label:"Remove from Calendar"})
        else if Str_Of(target.id)<>"" and (target.type="series" or target.type="movie")
            label="Ring bell"
            if CalPrefs_Has(state.value.follows,target.id) then label="Remove bell"
            items.Push({id:"bell",label:label})
            items.Push({id:"hide",label:"Hide from Calendar"})
        end if
        items.Push({id:"hidden",label:"Hidden shows and movies · "+state.value.hidden.Count().ToStr()})
        spoilers="Off" : unwatched="Off"
        if state.value.hideSpoilers then spoilers="On"
        if state.value.hideWatched then unwatched="On"
        items.Push({id:"hideSpoilers",label:"Hide spoilers · "+spoilers})
        items.Push({id:"hideWatched",label:"Unwatched only · "+unwatched})
    end if
    items.Push({id:"close",label:"Close"})
    Sheet_Open({title:title,subtitle:subtitle,body:state.error,items:items},"calendarPreferences",{})
end sub

sub CalendarPreferenceChoice(choice as string)
    state=m.calendarPreference
    if type(state)<>"roAssociativeArray" then return
    if choice="close" then CalendarPreferenceClose() : return
    if m.calendarPreferenceTask<>invalid then CalendarPreferenceRender() : return
    if choice="retry" then CalendarPreferenceTask("",{}) : return
    if not state.loaded then CalendarPreferenceRender() : return
    if choice="hidden" then state.hidden=true : state.page=0
    if choice="options" then state.hidden=false
    if choice="previous" then state.page=state.page-1
    if choice="next" then state.page=state.page+1
    if choice="bell" or choice="hide" or choice="removeAiring" then CalendarPreferenceTask(choice,state.target) : return
    if choice="hideSpoilers" or choice="hideWatched" then CalendarPreferenceTask(choice,{value:not state.value[choice]}) : return
    if Left(choice,7)="unhide:"
        index=ToInt(Mid(choice,8),-1)
        if index>=0 and index<state.value.hidden.Count() then CalendarPreferenceTask("unhide",state.value.hidden[index]) : return
    end if
    CalendarPreferenceRender()
end sub

sub CalendarPreferenceClose()
    identity=""
    if type(m.calendarPreference)="roAssociativeArray" then identity=m.calendarPreference.identity
    CalendarPreferenceCancel()
    Sheet_Close()
    if ProgrammeCalendarVisible()
        m.calendar.restoreIdentity=identity
        OpenProgrammeCalendar(true)
    end if
end sub

sub CalendarPreferenceCancel()
    if m.calendarPreferenceTask<>invalid
        m.calendarPreferenceTask.unobserveField("result")
        m.calendarPreferenceTask.control="STOP"
        m.calendarPreferenceTask=invalid
    end if
    m.calendarPreference=invalid
    if m.sheetHandler="calendarPreferences"
        m.sheet.visible=false : m.sheet.setFocus(false) : m.sheetHandler=""
    end if
end sub
