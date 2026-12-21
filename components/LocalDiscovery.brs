' Task-only category discovery. Keep compact ranked hits, never a second lineup.
function LocalDiscovery_Owned(p as object) as boolean
    return p.profile=Iptv_Pid() and p.scope=Rs_PrefScope()
end function

function LocalDiscovery_Map() as object
    value=CreateObject("roAssociativeArray") : value.SetModeCaseSensitive()
    return value
end function

function LocalDiscovery_New(p as object) as object
    state={query:UCase(Str_Of(p.query).Trim()),rules:[],matches:[],seen:[],counts:[],search:[],searchSeen:LocalDiscovery_Map(),priorities:LocalDiscovery_Map(),words:CreateObject("roRegex","[^A-Z0-9]+",""),total:0,index:0,limited:false}
    for each station in p.stations
        state.rules.Push(Stn_Rule(station)) : state.matches.Push([]) : state.seen.Push(LocalDiscovery_Map()) : state.counts.Push(0)
    end for
    if type(p.sportsGame)="roAssociativeArray" then state.sports=SportsDiscovery_New(p.sportsGame)
    if type(p.calendarTarget)="roAssociativeArray" then state.calendar=CalendarChannelDiscovery_New(p.calendarTarget)
    return state
end function

sub LocalDiscovery_Keep(state as object,c as object,category as object,p as object)
    state.index++
    key=Str_Of(c.k) : group=Str_Of(c.g)
    if key="" or Len(key)>2048 then state.limited=true : return
    if p.hidden.DoesExist(key) or p.hiddenGroups.DoesExist(group) or p.blocked.DoesExist(group) then return
    if type(state.calendar)="roAssociativeArray"
        CalendarChannelDiscovery_Keep(state,c,category) : state.total=state.calendar.hits.Count() : return
    end if
    if type(state.sports)="roAssociativeArray"
        SportsDiscovery_Keep(state.sports,c,category) : state.total=state.sports.rows.Count() : return
    end if
    name=Left(Str_Of(c.n),200) : logo=Left(Str_Of(c.l),1024)
    label=name+" "+Left(Str_Of(c.e),240)+" "+Left(group,240)
    hit={key:key,name:name,logo:logo,category:category}
    if state.query<>""
        if Instr(1,UCase(label),state.query)>0 and not state.searchSeen.DoesExist(key)
            if state.search.Count()<150
                state.search.Push(hit) : state.searchSeen[key]=true
                if state.search.Count()>=150 then state.limited=true
            else
                state.limited=true
            end if
        end if
        return
    end if
    text=Stn_Normalize(label,state.words)
    for i=0 to state.rules.Count()-1
        score=Stn_ScoreWords(state.rules[i],text)
        if score>0 and not state.seen[i].DoesExist(key)
            if state.priorities.Count()<128 then state.priorities[FormatJson([category.lid,category.cat])]=true
            if state.total>=3000 and state.matches[i].Count()<150
                state.limited=true
            else
                row={key:key,name:name,logo:logo,category:category,sortkey:Right("000"+(1000-score).ToStr(),3)+Right("00000000"+state.index.ToStr(),8)}
                state.matches[i].Push(row) : state.seen[i][key]=true : state.total++
                if state.matches[i].Count()>150
                    state.matches[i].SortBy("sortkey") : removed=state.matches[i].Pop()
                    state.seen[i].Delete(removed.key) : state.total-- : state.limited=true
                end if
            end if
            state.counts[i]=state.matches[i].Count()
        end if
    end for
end sub

function LocalDiscovery_Done(state as object) as boolean
    if type(state.calendar)="roAssociativeArray" then return not state.calendar.valid or state.calendar.resolved<>invalid or state.calendar.limited
    if type(state.sports)="roAssociativeArray" then return state.sports.start=0 or state.sports.rules.Count()=0
    return state.query<>"" and state.search.Count()>=150
end function

' A fixed path also bounds files left by a stopped Task. Authentication is only
' attached to the account backend, never to a provider URL.
function LocalDiscovery_Fetch(url as string,account as boolean,p as object) as object
    path="tmp:/rooster-local-discovery.reply" : fs=CreateObject("roFileSystem") : fs.Delete(path)
    if not LocalDiscovery_Owned(p) then return {ok:false,path:path,code:0}
    port=CreateObject("roMessagePort") : transfer=Http_Transfer(url,port,"VLC/3.0.20 LibVLC/3.0.20")
    if account
        headers=Rs_Headers(true)
        for each key in headers
            transfer.AddHeader(key,headers[key])
        end for
    end if
    clock=CreateObject("roTimespan") : code=0
    if transfer.AsyncGetToFile(path)
        while clock.TotalMilliseconds()<20000 and LocalDiscovery_Owned(p)
            event=wait(100,port) : info=fs.Stat(path)
            if type(info)="roAssociativeArray" and ToInt(info.size,0)>4194304 then exit while
            if type(event)="roUrlEvent" then code=event.GetResponseCode() : exit while
        end while
    end if
    transfer.AsyncCancel() : info=fs.Stat(path)
    ok=code>=200 and code<300 and LocalDiscovery_Owned(p) and type(info)="roAssociativeArray"
    if ok then ok=ToInt(info.size,0)<=4194304
    if not ok then fs.Delete(path)
    return {ok:ok,path:path,code:code}
end function

function LocalDiscovery_Request(lst as object,action as string,category as string,p as object) as object
    account=Str_Of(lst.acct)<>"" and (Str_Of(lst.server)="" or Str_Of(lst.type)<>"xtream")
    if account
        kind="live"
        if Str_Of(lst.type)<>"xtream" then kind="m3u"
        url=Rs_Base()+"/functions/v1/livetv-cloud/v1/catalog?playlistId="+Str_Of(lst.acct).EncodeUriComponent()+"&kind="+kind
        if action<>"" then url+="&action="+action.EncodeUriComponent()
    else if Str_Of(lst.type)="xtream"
        url=Iptv_Api(lst)+"&action="+action.EncodeUriComponent()
    else
        url=Iptv_RawUrl(Str_Of(lst.url))
    end if
    if category<>"" then url+="&category_id="+category.EncodeUriComponent()
    result=LocalDiscovery_Fetch(url,account,p)
    if account and result.code=401 and LocalDiscovery_Owned(p) and Rs_Refresh() then result=LocalDiscovery_Fetch(url,true,p)
    return result
end function

function LocalDiscovery_Json(lst as object,action as string,category as string,p as object) as object
    reply=LocalDiscovery_Request(lst,action,category,p) : data=invalid
    if reply.ok then data=ParseJson(ReadAsciiFile(reply.path))
    DeleteFile(reply.path)
    return {ok:reply.ok and type(data)="roArray",rows:data}
end function

function LocalDiscovery_M3u(lst as object,meta as object,p as object,state as object) as boolean
    reply=LocalDiscovery_Request(lst,"","",p)
    if not reply.ok then return false
    if Str_Of(lst.acct)<>""
        body=ReadAsciiFile(reply.path) : text=Rs_CatalogBody("m3u",{body:body})
        if not WriteAsciiFile(reply.path,text) then DeleteFile(reply.path) : return false
        body=invalid : text=invalid
    end if
    fs=CreateObject("roFileSystem") : info=fs.Stat(reply.path)
    parser={pending:invalid,count:0,seen:false,lid:Str_Of(lst.id),group:meta.label}
    offset=0 : ba=CreateObject("roByteArray") : epgs=[]
    while offset<info.size and parser.count<Iptv_MaxChannels() and LocalDiscovery_Owned(p) and not LocalDiscovery_Done(state)
        want=65536
        if offset+want>info.size then want=info.size-offset
        ba.ReadFile(reply.path,offset,want) : size=ba.Count()
        if size=0 then exit while
        cut=size
        if offset+size<info.size
            while cut>0 and ba[cut-1]<>10
                cut--
            end while
            if cut=0 then cut=size
        end if
        if cut<size then ba.ReadFile(reply.path,offset,cut)
        offset+=cut : batch=[]
        Iptv_M3uLines(ba.ToAsciiString().Split(Chr(10)),parser,batch,epgs)
        for each channel in batch
            LocalDiscovery_Keep(state,channel,meta,p)
            if LocalDiscovery_Done(state) then exit for
        end for
        sleep(5)
    end while
    DeleteFile(reply.path)
    return parser.seen and LocalDiscovery_Owned(p)
end function

function LocalDiscovery_Run(p as object) as object
    if type(p.priorities)<>"roAssociativeArray" then p.priorities={}
    state=LocalDiscovery_New(p) : failures=0 : completed=0
    lists=Iptv_Lists()
    ' Sports and Local TV can be opened before Guide has initialized sources.
    ' Fetch account playlist metadata here, without preloading a channel lineup.
    if lists.Count()=0 and Rs_SignedIn()
        sync=Rs_SyncPlaylists({profile:p.profile,scope:p.scope})
        if not LocalDiscovery_Owned(p) then return {ok:false,profile:p.profile,scope:p.scope}
        if sync.ok then lists=Iptv_Lists() else failures++
    end if
    for each lst in lists
        if not LocalDiscovery_Owned(p) or LocalDiscovery_Done(state) then exit for
        if lst.on<>false and CalendarChannelDiscovery_SourceAllowed(state,lst)
            meta={lid:Str_Of(lst.id),acct:Str_Of(lst.acct),cat:"",label:Left(Str_Of(lst.name),240),m3u:Str_Of(lst.type)<>"xtream"}
            if meta.m3u
                if not p.hiddenGroups.DoesExist(Str_Of(lst.name)) and not p.blocked.DoesExist(Str_Of(lst.name))
                    if not LocalDiscovery_M3u(lst,meta,p,state) then failures++
                end if
            else
                categories=LocalDiscovery_Json(lst,"get_live_categories","",p)
                if not categories.ok
                    failures++
                else
                    seen=LocalDiscovery_Map()
                    ordered=[]
                    for pass=0 to 1
                        for each category in categories.rows
                            if type(category)="roAssociativeArray"
                                priority=state.query<>"" and p.priorities.DoesExist(FormatJson([meta.lid,Str_Any(category.category_id)]))
                                if (pass=0 and priority) or (pass=1 and not priority) then ordered.Push(category)
                            end if
                        end for
                    end for
                    for each category in ordered
                        if not LocalDiscovery_Owned(p) or LocalDiscovery_Done(state) then exit for
                        if type(category)="roAssociativeArray"
                            id=Str_Any(category.category_id) : label=Str_Of(category.category_name)
                            if id<>"" and Len(id)<=1024 and not seen.DoesExist(id) and not p.hiddenGroups.DoesExist(label) and not p.blocked.DoesExist(label)
                                seen[id]=true
                                group={lid:meta.lid,acct:meta.acct,cat:id,label:Left(label,240),m3u:false}
                                streams=LocalDiscovery_Json(lst,"get_live_streams",id,p)
                                if not streams.ok
                                    failures++
                                else
                                    visited=0
                                    for each stream in streams.rows
                                        visited++
                                        if LocalDiscovery_Done(state) then exit for
                                        if visited mod 100=0 and not LocalDiscovery_Owned(p) then exit for
                                        if type(stream)="roAssociativeArray"
                                            own=Str_Any(stream.category_id)
                                            sid=Str_Any(stream.stream_id)
                                            if sid<>"" and (own="" or own=id)
                                                channel={k:meta.lid+":"+sid,n:Str_Of(stream.name),l:Str_Of(stream.stream_icon),e:Str_Of(stream.epg_channel_id),g:label}
                                                LocalDiscovery_Keep(state,channel,group,p)
                                            end if
                                        end if
                                    end for
                                end if
                                streams=invalid : completed++
                                m.top.progress={completed:completed,retained:state.total,profile:p.profile,scope:p.scope}
                            end if
                        end if
                    end for
                end if
                categories=invalid
            end if
        end if
    end for
    if not LocalDiscovery_Owned(p) then return {ok:false,profile:p.profile,scope:p.scope}
    for each matches in state.matches
        matches.SortBy("sortkey")
    end for
    sportsMatches=[]
    if type(state.sports)="roAssociativeArray" then sportsMatches=state.sports.rows
    calendarChannel=invalid
    if type(state.calendar)="roAssociativeArray"
        calendarChannel=state.calendar.resolved
        if failures>0 and type(calendarChannel)="roAssociativeArray"
            if calendarChannel.key<>state.calendar.key then calendarChannel=invalid
        end if
    end if
    return {ok:true,matches:state.matches,sportsMatches:sportsMatches,calendarChannel:calendarChannel,counts:state.counts,search:state.search,priorities:state.priorities,limited:state.limited,failures:failures,query:Str_Of(p.query),profile:p.profile,scope:p.scope}
end function
