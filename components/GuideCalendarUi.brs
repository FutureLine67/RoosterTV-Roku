sub GuideCalendarSave(airing as dynamic,remove=false as boolean)
    if type(airing)<>"roAssociativeArray" then return
    if m.guideCalendarTask<>invalid then Toast_Show("Saving to Calendar...") : return
    task=CreateObject("roSGNode","IptvTask")
    task.mode="calendarEdit"
    action="airing"
    if remove then action="removeAiring"
    task.params={profile:Iptv_Pid(),scope:Rs_PrefScope(),action:action,target:airing}
    task.observeField("result","GuideCalendarSaved")
    m.guideCalendarTask=task : task.control="RUN"
    Toast_Show("Saving to Calendar...")
end sub

sub GuideCalendarSaved(event as object)
    task=event.GetRoSGNode()
    if m.guideCalendarTask=invalid then return
    if not task.isSameNode(m.guideCalendarTask) then return
    result=task.result : task.unobserveField("result") : m.guideCalendarTask=invalid
    if result.profile<>Iptv_Pid() or result.scope<>Rs_PrefScope() then return
    if result.ok
        m.calendarPreferences=result.preferences : m.calendarPreferencesOwner=result.scope
        if task.params.action="removeAiring" then Toast_Show("Removed from Calendar.") else Toast_Show("Saved to Calendar.")
        if ProgrammeCalendarVisible() then OpenProgrammeCalendar()
    else
        message=Str_Of(result.error)
        if message="" then message="Could not save to Calendar. Try again."
        Toast_Show(message)
    end if
end sub

sub GuideCalendarCancel()
    m.guideCalendarRequest=invalid
    if m.guideCalendarTask<>invalid
        m.guideCalendarTask.unobserveField("result")
        m.guideCalendarTask.control="STOP"
        m.guideCalendarTask=invalid
    end if
end sub

function GuideCalendarHasAiring(preferences as dynamic,airing as object) as boolean
    if type(preferences)<>"roAssociativeArray" then return false
    if type(preferences.follows)<>"roArray" then return false
    for each row in preferences.follows
        if type(row)="roAssociativeArray"
            if Str_Of(row.id)=Str_Of(airing.id) and Str_Of(row.type)="airing" then return true
        end if
    end for
    return false
end function

function GuideCalendarLabel(ev as object) as string
    if Str_Of(ev.calendarError)<>"" then return "Retry Calendar"
    if Bool_Of(ev.calendarSaved,false) then return "Remove from Calendar"
    return "Add to Calendar"
end function

sub GuideCalendarLoad(ev as object,kind as string)
    ' A menu read must not cancel a write that may already be committing.
    if m.guideCalendarTask<>invalid
        if m.guideCalendarTask.mode="calendarEdit" then Toast_Show("Saving to Calendar...") : return
    end if
    GuideCalendarCancel()
    m.guideCalendarRequest={event:ev,kind:kind,profile:Iptv_Pid(),scope:Rs_PrefScope()}
    task=CreateObject("roSGNode","IptvTask")
    task.mode="calendarPreferences"
    task.params={profile:Iptv_Pid(),scope:Rs_PrefScope()}
    task.observeField("result","GuideCalendarLoaded")
    m.guideCalendarTask=task
    Sheet_Open({title:"Calendar",body:"Loading Calendar...",items:[{id:"cancel",label:"Cancel"}]},"guideCalendarLoading",{})
    task.control="RUN"
end sub

sub GuideCalendarLoaded(event as object)
    task=event.GetRoSGNode()
    if m.guideCalendarTask=invalid then return
    if not task.isSameNode(m.guideCalendarTask) then return
    result=task.result : task.unobserveField("result") : m.guideCalendarTask=invalid
    request=m.guideCalendarRequest : m.guideCalendarRequest=invalid
    if type(request)<>"roAssociativeArray" then return
    if request.profile<>Iptv_Pid() or request.scope<>Rs_PrefScope() then return
    if m.sheetHandler<>"guideCalendarLoading" then return
    ev=request.event : ev.calendarLoaded=true : ev.calendarError="" : ev.calendarSaved=false
    if result.ok
        ev.calendarSaved=GuideCalendarHasAiring(result.preferences,ev.airing)
    else
        ev.calendarError=Str_Of(result.error)
        if ev.calendarError="" then ev.calendarError="Could not load Calendar. Try again."
    end if
    if request.kind="options" then Live_OptionsSheet(ev) else Live_RemindSheet(ev)
end sub

sub GuideCalendarChoose(ev as object,kind as string)
    if Str_Of(ev.calendarError)<>""
        GuideCalendarLoad(ev,kind)
        return
    end if
    GuideCalendarSave(ev.airing,Bool_Of(ev.calendarSaved,false))
    Live_FocusBack()
end sub
