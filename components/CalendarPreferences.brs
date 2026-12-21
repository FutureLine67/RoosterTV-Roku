function CalPrefs_Slot(name as string,index as integer) as string
    if index>1 then return name+"_p"+index.ToStr()
    return name
end function

function CalPrefs_Rows(data as object,name as string,index as integer) as object
    slot=CalPrefs_Slot(name,index)
    if not data.DoesExist(slot) then return {ok:true,rows:[]}
    raw=data[slot]
    if type(raw)="roAssociativeArray" and raw.DoesExist("v") then raw=raw.v
    if IsStr(raw)
        if raw="" then return {ok:true,rows:[]}
        raw=ParseJson(raw)
    end if
    if type(raw)<>"roArray" then return {ok:false,error:"Could not read Calendar preferences."}
    rows=[]
    for each row in raw
        if type(row)="roAssociativeArray" and Str_Of(row.id)<>"" then rows.Push(row)
    end for
    return {ok:true,rows:rows}
end function

function CalPrefs_State(data as object,index as integer) as object
    follows=CalPrefs_Rows(data,"calendar_follows",index)
    hidden=CalPrefs_Rows(data,"calendar_hidden_shows",index)
    if not follows.ok then return follows
    if not hidden.ok then return hidden
    return {ok:true,follows:follows.rows,hidden:hidden.rows,hideSpoilers:CalPrefs_Flag(data,"calendar_hide_spoilers",index,true),hideWatched:CalPrefs_Flag(data,"calendar_hide_watched",index,false)}
end function

function CalPrefs_Flag(data as object,name as string,index as integer,fallback as boolean) as boolean
    slot=CalPrefs_Slot(name,index)
    if not data.DoesExist(slot) then return fallback
    raw=data[slot]
    if type(raw)="roAssociativeArray" then raw=raw.v
    if raw=invalid then return fallback
    if IsStr(raw)
        if raw="" then return fallback
        return raw="true" or raw="1"
    end if
    if GetInterface(raw,"ifBoolean")<>invalid then return raw
    return raw=1
end function

function CalPrefs_Has(rows as object,id as string) as boolean
    for each row in rows
        if Str_Of(row.id)=id then return true
    end for
    return false
end function

function CalPrefs_Without(rows as object,id as string) as object
    result=[]
    for each row in rows
        if Str_Of(row.id)<>id then result.Push(row)
    end for
    return result
end function

function CalPrefs_Change(state as object,action as string,target as object,now as integer) as object
    result={ok:true,follows:state.follows,hidden:state.hidden,fields:[],hideSpoilers:Bool_Of(state.hideSpoilers,true),hideWatched:Bool_Of(state.hideWatched,false)}
    if action="hideSpoilers" or action="hideWatched"
        result[action]=Bool_Of(target.value,false)
        field="calendar_hide_spoilers"
        if action="hideWatched" then field="calendar_hide_watched"
        result.fields=[field]
        return result
    end if
    id=Str_Of(target.id)
    if id="" or Len(id)>500 then return {ok:false,error:"This item cannot be changed in Calendar."}
    if action="removeAiring"
        if Str_Of(target.type)<>"airing" then return {ok:false,error:"This item is not a saved airing."}
        for each row in state.follows
            if Str_Of(row.id)=id and Str_Of(row.type)<>"airing" then return {ok:false,error:"This item is not a saved airing."}
        end for
        result.follows=CalPrefs_Without(state.follows,id)
        result.fields=["calendar_follows"]
    else if action="airing"
        if Str_Of(target.type)<>"airing" or Str_Of(target.ch)="" then return {ok:false,error:"This programme cannot be saved."}
        if target.start<=0 or target.stop<=target.start then return {ok:false,error:"This programme has no airing time."}
        result.follows=CalPrefs_Without(state.follows,id)
        result.follows.Push({id:id,type:"airing",name:Str_Of(target.name),ch:Str_Of(target.ch),chName:Str_Of(target.chName),start:target.start,stop:target.stop,poster:Str_Of(target.poster),at:now*1000#})
        result.fields=["calendar_follows"]
    else if action="bell"
        kind=Str_Of(target.type)
        if kind<>"series" and kind<>"movie" then return {ok:false,error:"This item cannot be followed here."}
        wasFollowing=CalPrefs_Has(state.follows,id)
        result.follows=CalPrefs_Without(state.follows,id)
        result.fields=["calendar_follows"]
        if not wasFollowing
            imdb=""
            if Left(id,2)="tt" then imdb=id
            result.follows.Push({id:id,type:kind,name:Str_Of(target.name),poster:Str_Of(target.poster),background:Str_Of(target.background),imdb:imdb,at:now*1000#})
            result.hidden=CalPrefs_Without(state.hidden,id)
            result.fields.Push("calendar_hidden_shows")
        end if
    else if action="hide"
        result.hidden=CalPrefs_Without(state.hidden,id)
        result.hidden.Push({id:id,name:Str_Of(target.name)})
        result.fields=["calendar_hidden_shows"]
    else if action="unhide"
        result.hidden=CalPrefs_Without(state.hidden,id)
        result.fields=["calendar_hidden_shows"]
    else
        return {ok:false,error:"Unknown Calendar action."}
    end if
    return result
end function

function CalPrefs_Encoded(data as object,state as object,index as integer) as object
    result={}
    result.SetModeCaseSensitive()
    for each key in data
        result[key]=data[key]
    end for
    for each field in state.fields
        if field="calendar_hide_spoilers" or field="calendar_hide_watched"
            value=state.hideSpoilers
            if field="calendar_hide_watched" then value=state.hideWatched
            result[CalPrefs_Slot(field,index)]={t:"b",v:value}
        else
            rows=state.hidden
            if field="calendar_follows" then rows=state.follows
            result[CalPrefs_Slot(field,index)]={t:"str",v:FormatJson(rows)}
        end if
    end for
    return result
end function

function CalPrefs_Filter(rows as object,hidden as object) as object
    result=[] : hiddenIDs={}
    hiddenIDs.SetModeCaseSensitive()
    for each row in hidden
        hiddenIDs[Str_Of(row.id)]=true
    end for
    for each row in rows
        if type(row)="roAssociativeArray"
            id=Str_Of(row.content)
            if id="" then id=Str_Of(row.metaId)
            if id="" then id=Str_Of(row.id)
            if not hiddenIDs.DoesExist(id) then result.Push(row)
        end if
    end for
    return result
end function

function CalPrefs_Owned(p as object) as boolean
    return p.profile=Iptv_Pid() and p.scope=Rs_PrefScope()
end function

function CalPrefs_Read(p as object) as object
    if not CalPrefs_Owned(p) then return {ok:false,error:"Profile changed."}
    index=Rs_ProfileIndex()
    setup={ok:true,data:{},revision:0}
    if Rs_SignedIn()
        setup=Rs_SetupGet()
        if not setup.ok then return setup
    else
        setup.data=St_Get("calendarPreferences_"+p.profile,{})
        if type(setup.data)<>"roAssociativeArray" then return {ok:false,error:"Could not read Calendar preferences."}
    end if
    if not CalPrefs_Owned(p) then return {ok:false,error:"Profile changed."}
    state=CalPrefs_State(setup.data,index)
    if not state.ok then return state
    return {ok:true,data:setup.data,revision:setup.revision,index:index,preferences:state}
end function

function CalPrefs_Edit(p as object) as object
    read=CalPrefs_Read(p)
    if not read.ok then return read
    edited=CalPrefs_Change(read.preferences,Str_Of(p.action),p.target,CreateObject("roDateTime").AsSeconds())
    if not edited.ok then return edited
    data=CalPrefs_Encoded(read.data,edited,read.index)
    if not Rs_SignedIn()
        if not CalPrefs_Owned(p) then return {ok:false,error:"Profile changed."}
        St_Set("calendarPreferences_"+p.profile,data)
        return {ok:true,preferences:edited}
    end if
    ' Bind this write to the account that supplied the document. A 401 is
    ' surfaced for retry; a write never refreshes into a different account.
    headers=Rs_Headers(true) : base=Rs_Base()
    if not CalPrefs_Owned(p) then return {ok:false,error:"Profile changed."}
    response=Http_Request("PUT",base+"/functions/v1/livetv-cloud/v1/setup",headers,{data:data,baseRevision:read.revision,device:"roku",deviceId:Rs_DeviceId()},20000)
    if not CalPrefs_Owned(p) then return {ok:false,error:"Profile changed."}
    if response.code<200 or response.code>=300 then return {ok:false,error:Rs_Error(response,"Could not save Calendar preferences. Try again.")}
    return {ok:true,preferences:edited}
end function
