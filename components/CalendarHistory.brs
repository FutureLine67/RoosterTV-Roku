' Authenticated history stays on the account backend, one bounded reply at a
' time. No account header is sent to TVmaze, ESPN or artwork hosts.
function CalSeen_Rpc(name as string,body as object,p as object) as object
    if not CalPrefs_Owned(p) then return {ok:false,rows:[]}
    port=CreateObject("roMessagePort") : transfer=Http_Transfer(Rs_Base()+"/rest/v1/rpc/"+name,port)
    headers=Rs_Headers(true)
    for each key in headers
        transfer.AddHeader(key,headers[key])
    end for
    transfer.AddHeader("Content-Type","application/json")
    ' The scene runs one history worker at a time. Reuse these two paths so a
    ' stopped task cannot leave a new pair of temporary files on every visit.
    input="tmp:/calendar-history-request.json" : output="tmp:/calendar-history-reply.json" : fs=CreateObject("roFileSystem")
    fs.Delete(input) : fs.Delete(output)
    if not WriteAsciiFile(input,FormatJson(body)) then return {ok:false,rows:[]}
    started=transfer.AsyncPostFromFileToFile(input,output)
    clock=CreateObject("roTimespan") : code=0
    if started
        while clock.TotalMilliseconds()<15000 and CalPrefs_Owned(p)
            event=wait(100,port) : info=fs.Stat(output)
            if type(info)="roAssociativeArray" and Cal_Integer(info.size,0)>2097152 then exit while
            if type(event)="roUrlEvent" then code=event.GetResponseCode() : exit while
        end while
    end if
    transfer.AsyncCancel() : rows=invalid : info=fs.Stat(output)
    if code=200 and CalPrefs_Owned(p) and type(info)="roAssociativeArray" and Cal_Integer(info.size,0)<=2097152 then rows=ParseJson(ReadAsciiFile(output))
    fs.Delete(input) : fs.Delete(output)
    return {ok:type(rows)="roArray",rows:rows}
end function

function CalSeen_Read(p as object) as object
    state=CalSeen_Local(St_Progress(),St_Watched())
    if not Rs_SignedIn() then return {ok:true,state:state}
    deleted=CalSeen_Empty() : deletedProgress=CalSeen_Empty()
    ops=St_ReadFile("watchops_"+p.profile)
    if type(ops)="roArray"
        for each op in ops
            if op.op="del" then deleted[St_WatchedKey(op.id,op.season,op.episode)]=true
        end for
    end if
    drops=St_ReadFile("progdel_"+p.profile)
    if type(drops)="roArray"
        for each id in drops
            deletedProgress[id]=true
        end for
    end if
    profile=Rs_ProfileIndex()
    reply=CalSeen_Rpc("sync_pull_watch_progress",{p_profile_id:profile},p)
    if not reply.ok then return {ok:false,state:invalid}
    if reply.rows.Count()>5000 then return {ok:false,state:invalid}
    for each row in reply.rows
        if type(row)="roAssociativeArray" and not deletedProgress.DoesExist(Cal_String(row.content_id))
            if row.profile_id=invalid or Cal_Integer(row.profile_id,0)=profile then CalSeen_Note(state,row,CalSeen_Completed(row))
        end if
    end for
    reply=invalid
    for page=1 to 6
        reply=CalSeen_Rpc("sync_pull_watched_items",{p_profile_id:profile,p_page:page,p_page_size:900},p)
        if not reply.ok then return {ok:false,state:invalid}
        for each row in reply.rows
            if type(row)="roAssociativeArray" and not deleted.DoesExist(St_WatchedKey(Cal_String(row.content_id),row.season,row.episode))
                if row.profile_id=invalid or Cal_Integer(row.profile_id,0)=profile then CalSeen_Note(state,row,true)
            end if
        end for
        count=reply.rows.Count() : reply=invalid
        if count<900 then return {ok:true,state:state}
    end for
    return {ok:false,state:invalid}
end function
