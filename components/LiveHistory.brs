' Android history is private to the watching profile, even when favorites match.
function LiveHistory_Slot(name as string,index as integer) as string
    if index>1 then return name+"_p"+index.ToStr()
    return name
end function

function LiveHistory_Value(data as object,name as string,index as integer) as dynamic
    value=data[LiveHistory_Slot(name,index)]
    if type(value)="roAssociativeArray" then return value.v
    return value
end function

function LiveHistory_State(data as object,index as integer) as object
    raw=LiveHistory_Value(data,"recent",index)
    if IsStr(raw)
        if raw="" then raw="[]"
        raw=ParseJson(raw)
        if raw=invalid then return {ok:false,error:"Could not read channel history."}
    end if
    if raw=invalid then raw=[]
    if type(raw)<>"roArray" then return {ok:false,error:"Could not read channel history."}
    recent=[] : seen={} : seen.SetModeCaseSensitive()
    for each key in raw
        if IsStr(key) and key<>"" and not seen.DoesExist(key) and recent.Count()<30
            recent.Push(key) : seen[key]=true
        end if
    end for
    return {ok:true,recent:recent,last:Str_Of(LiveHistory_Value(data,"last_channel",index)),previous:Str_Of(LiveHistory_Value(data,"previous_channel",index))}
end function

function LiveHistory_Change(data as object,index as integer,key as string,addToRecent as boolean) as object
    if key="" or Len(key)>4096 or index<1 then return {ok:false,error:"Invalid channel history."}
    ' A channel placed in another group still records its original identity.
    copyAt=Instr(1,key,Chr(10))
    if copyAt>0 and Mid(key,copyAt+1,5)="copy:" then key=Left(key,copyAt-1)
    state=LiveHistory_State(data,index)
    if not state.ok then return state
    result={} : result.SetModeCaseSensitive()
    for each field in data
        result[field]=data[field]
    end for
    if state.last<>"" and state.last<>key then result[LiveHistory_Slot("previous_channel",index)]={t:"str",v:state.last}
    result[LiveHistory_Slot("last_channel",index)]={t:"str",v:key}
    if addToRecent
        recent=[key]
        for each previous in state.recent
            if previous<>key and recent.Count()<30 then recent.Push(previous)
        end for
        result[LiveHistory_Slot("recent",index)]={t:"str",v:FormatJson(recent)}
    end if
    return {ok:true,data:result,history:LiveHistory_State(result,index)}
end function

function LiveHistory_Owned(p as object) as boolean
    return Rs_SignedIn() and p.profile=Iptv_Pid() and p.scope<>"" and p.scope=Rs_PrefScope()
end function

function LiveHistory_Run(p as object) as object
    if not LiveHistory_Owned(p) then return {ok:false,error:"Profile changed."}
    index=Rs_ProfileIndex()
    for attempt=0 to 1
        setup=Rs_SetupGet()
        if not LiveHistory_Owned(p) then return {ok:false,error:"Profile changed."}
        if not setup.ok then return setup
        if Str_Of(p.key)="" then return LiveHistory_State(setup.data,index)
        edited=LiveHistory_Change(setup.data,index,p.key,Bool_Of(p.addToRecent,true))
        if not edited.ok then return edited
        headers=Rs_Headers(true) : base=Rs_Base()
        if not LiveHistory_Owned(p) then return {ok:false,error:"Profile changed."}
        response=Http_Request("PUT",base+"/functions/v1/livetv-cloud/v1/setup",headers,{data:edited.data,baseRevision:setup.revision,device:"roku",deviceId:Rs_DeviceId()},20000)
        if not LiveHistory_Owned(p) then return {ok:false,error:"Profile changed."}
        if response.code>=200 and response.code<300 then return edited.history
        if response.code<>409 then return {ok:false,error:Rs_Error(response,"Could not save channel history.")}
    end for
    return {ok:false,error:"Channel history changed on another device. Try again."}
end function
