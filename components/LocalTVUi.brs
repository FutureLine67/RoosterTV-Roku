' Native Local rows share the already loaded compact lineup. Work yields every 100 channels.
sub RoosterLocalLoad(zip as string,force=false as boolean)
    if not Rs_SignedIn()
        Sheet_Open({title:"Local TV",subtitle:"Sign in to load your ZIP and stations.",items:[{id:"signin",label:"Sign in"},{id:"close",label:L("Cerrar")}]},"localSignIn",{})
        return
    end if
    Local_Reset()
    m.local={profile:Iptv_Pid(),scope:Rs_PrefScope(),stations:[],matches:[],seen:[],counts:[],priorities:{},forceDiscovery:force or zip<>"",selected:-1,query:"",search:[],scan:0,phase:"",focus:"",stationFocus:"",loading:true,status:"Loading stations...",area:"",zip:zip}
    Local_CreateView()
    Local_Show()
    m.localTask=CreateObject("roSGNode","IptvTask")
    m.localTask.mode="localStations"
    m.localTask.params={zip:zip,profile:Rs_ProfileIndex()}
    m.localTask.observeField("result","RoosterLocalReady")
    m.localTask.control="RUN"
end sub

sub Local_CreateView()
    if m.localView<>invalid then return
    m.localView=CreateObject("roSGNode","LocalStationsView") : m.localView.visible=false
    m.top.findNode("localStationsHost").appendChild(m.localView)
    m.localView.observeField("chosen","onLocalChosen")
    m.localView.observeField("closed","onLocalClosed")
    m.localView.observeField("navRequested","onLocalNav")
    m.localTimer=CreateObject("roSGNode","Timer") : m.localTimer.duration=0.01 : m.localTimer.repeat=true
    m.localTimer.observeField("fire","onLocalTick") : m.top.appendChild(m.localTimer)
end sub

function Local_Owned() as boolean
    if type(m.local)<>"roAssociativeArray" then return false
    return m.local.profile=Iptv_Pid() and m.local.scope=Rs_PrefScope()
end function

function Local_Visible() as boolean
    return m.localView<>invalid and m.localView.visible
end function

sub Local_Reset()
    Local_StopDiscovery()
    if Bool_Of(m.localReturn,false) and not Bool_Of(m.localPlayed,false) and m.livePage<>invalid then m.livePage.command={action:"cancelCategoryPlay",client:"local"}
    if type(m.localCache)="roAssociativeArray"
        if m.localCache.profile<>Iptv_Pid() or m.localCache.scope<>Rs_PrefScope() then m.localCache=invalid
    end if
    if m.localTask<>invalid
        m.localTask.unobserveField("result") : m.localTask.control="STOP" : m.localTask=invalid
    end if
    if m.localTimer<>invalid
        m.localTimer.control="stop" : m.localTimer.unobserveField("fire")
        m.top.removeChild(m.localTimer) : m.localTimer=invalid
    end if
    if m.localView<>invalid
        m.localView.visible=false : m.localView.unobserveField("chosen") : m.localView.unobserveField("closed") : m.localView.unobserveField("navRequested")
        m.localView.getParent().removeChild(m.localView) : m.localView=invalid
    end if
    m.local=invalid : m.localReturn=false : m.localPlayed=false
end sub

sub RoosterLocalReady(event as object)
    task=event.getRoSGNode()
    if m.localTask=invalid or not task.isSameNode(m.localTask) then return
    task.unobserveField("result") : m.localTask=invalid
    if not Local_Owned() then return
    market=task.result.market : m.local.loading=false
    if type(market)<>"roAssociativeArray" or not task.result.ok
        m.local.status="Could not load stations. Check your ZIP and sign-in." : Local_Show() : return
    end if
    if (market.DoesExist("saved") and not Bool_Of(market.saved,true)) or Str_Of(market.error)<>""
        m.local.status="ZIP was not saved. Try again." : Local_Show() : return
    end if
    m.local.zip=Str_Of(market.zip) : m.local.area=Str_Of(market.area)
    seen={}
    if type(market.stations)="roArray"
        for each row in market.stations
            call=Str_Of(row.callsign) : number=Str_Any(row.channel) : network=Str_Of(row.network)
            id=call+"|"+number+"|"+network
            if call.Trim()<>"" and not seen.DoesExist(id)
                seen[id]=true
                m.local.stations.Push({callsign:call,number:number,network:network,city:Str_Of(row.location),distance:Str_Of(row.distance),sub:Bool_Of(row.sub,false)})
                m.local.matches.Push([]) : m.local.seen.Push({}) : m.local.counts.Push(0)
            end if
        end for
    end if
    Local_MatchLineup()
end sub

sub Local_MatchLineup()
    if not Local_Owned() or m.local.loading then return
    if Bool_Of(m.local.discovery,false) then return
    if m.livePage<>invalid
        info=m.livePage.callFunc("Live_LocalDiscoveryInfo")
        if type(info)="roAssociativeArray" and Bool_Of(info.lazy,false)
            m.local.discovery=true : Local_StartDiscovery("") : return
        end if
    end if
    m.local.matches=[] : m.local.seen=[] : m.local.counts=[]
    for each station in m.local.stations
        m.local.matches.Push([]) : m.local.seen.Push({}) : m.local.counts.Push(0)
    end for
    m.local.status="Matching your channels..." : m.local.phase="stations" : m.local.scan=0
    if Local_Visible() then Local_Show()
    m.localTimer.control="start"
end sub

sub Local_StopDiscovery()
    if m.localScanTask<>invalid
        m.localScanTask.unobserveField("result") : m.localScanTask.unobserveField("progress")
        m.localScanTask.control="STOP" : m.localScanTask=invalid
    end if
end sub

sub Local_StartDiscovery(query as string)
    Local_StopDiscovery()
    if not Local_Owned() or m.livePage=invalid then return
    info=m.livePage.callFunc("Live_LocalDiscoveryInfo")
    cacheKey=FormatJson([info.signature,m.local.stations,info.hidden,info.hiddenGroups,info.blocked])
    m.local.cacheKey=cacheKey
    if query="" and not Bool_Of(m.local.forceDiscovery,false) and type(m.localCache)="roAssociativeArray"
        cached=m.localCache
        if cached.profile=m.local.profile and cached.scope=m.local.scope and cached.key=cacheKey and cached.expires>CreateObject("roDateTime").AsSeconds()
            m.local.matches=cached.matches : m.local.counts=cached.counts : m.local.priorities=cached.priorities
            m.local.loading=false : m.local.status=cached.status : Local_Show() : return
        end if
    end if
    m.local.phase="" : m.local.loading=query="" : m.local.status="Finding matching channel categories..."
    if query<>"" then m.local.status="Searching your channel categories..."
    m.local.progressClock=CreateObject("roTimespan")
    Local_Show()
    m.localScanTask=CreateObject("roSGNode","IptvTask")
    m.localScanTask.mode="localDiscovery"
    m.localScanTask.params={profile:m.local.profile,scope:m.local.scope,stations:m.local.stations,query:query,priorities:m.local.priorities,hidden:info.hidden,hiddenGroups:info.hiddenGroups,blocked:info.blocked}
    m.localScanTask.observeField("result","onLocalDiscoveryReady")
    m.localScanTask.observeField("progress","onLocalDiscoveryProgress")
    m.localScanTask.control="RUN"
end sub

sub onLocalDiscoveryProgress(event as object)
    if not Local_Owned() or m.localScanTask=invalid or not event.getRoSGNode().isSameNode(m.localScanTask) then return
    if m.local.progressClock.TotalMilliseconds()<300 then return
    m.local.progressClock.Mark()
    progress=m.localScanTask.progress
    if not progress.DoesExist("completed") then return
    m.local.status="Checked "+ToInt(progress.completed,0).ToStr()+" channel categories..."
    if Local_Visible() and m.localView.isInFocusChain()
        m.local.focus=m.localView.focusId : Local_Show()
    end if
end sub

sub onLocalDiscoveryReady(event as object)
    task=event.getRoSGNode()
    if m.localScanTask=invalid or not task.isSameNode(m.localScanTask) then return
    task.unobserveField("result") : task.unobserveField("progress") : m.localScanTask=invalid
    if not Local_Owned() then return
    result=task.result
    if Str_Of(result.profile)<>m.local.profile or Str_Of(result.scope)<>m.local.scope then return
    m.local.loading=false : m.local.status=""
    if not Bool_Of(result.ok,false)
        m.local.status="Channels could not load. Refresh to retry."
    else if Str_Of(result.query)=""
        m.local.matches=result.matches : m.local.counts=result.counts : m.local.priorities=result.priorities
    else if Str_Of(result.query)=m.local.query
        m.local.search=result.search : m.local.focus="search"
    end if
    if ToInt(result.failures,0)>0 then m.local.status="Some categories could not load. Refresh to retry."
    if Bool_Of(result.limited,false)
        if m.local.status<>"" then m.local.status+=" "
        m.local.status+="Showing the first matching feeds. Search to narrow the results."
    end if
    if Str_Of(result.query)="" and Bool_Of(result.ok,false) and ToInt(result.failures,0)=0
        m.localCache={profile:m.local.profile,scope:m.local.scope,key:m.local.cacheKey,expires:CreateObject("roDateTime").AsSeconds()+300,matches:m.local.matches,counts:m.local.counts,priorities:m.local.priorities,status:m.local.status}
    end if
    if Local_Visible() and m.localView.isInFocusChain() then Local_Show()
end sub

sub onLocalTick()
    if not Local_Owned() then Local_Reset() : return
    if not Local_Visible() or not m.localView.isInFocusChain() then return
    state=m.local
    if m.livePage=invalid then state.phase="" : state.status="Add a Live TV source to watch these stations." : m.localTimer.control="stop" : Local_Show() : return
    if state.phase="stations"
        result=m.livePage.callFunc("Live_LocalBatch",state.stations,state.scan)
        for each hit in result.hits
            index=hit.station
            if not state.seen[index].DoesExist(hit.key)
                state.seen[index][hit.key]=true : state.counts[index]++ : state.matches[index].Push(hit)
                ' Retain the best 150 feeds per station, counting the rest without retaining their UI data.
                if state.matches[index].Count()>150
                    state.matches[index].SortBy("sortkey") : state.matches[index].Pop()
                end if
            end if
        end for
        state.scan=result.next
        if result.done
            for each hits in state.matches
                hits.SortBy("sortkey")
            end for
            state.seen=[] : state.phase="" : state.status="" : state.focus=""
            m.localTimer.control="stop" : Local_Show()
        end if
    else if state.phase="search"
        result=m.livePage.callFunc("Live_LocalSearch",state.query,state.scan)
        for each hit in result.hits
            if state.search.Count()<150 then state.search.Push(hit)
        end for
        state.scan=result.next
        if result.done or state.search.Count()>=150
            state.phase="" : state.status="" : state.focus="search"
            m.localTimer.control="stop" : Local_Show()
        end if
    else
        m.localTimer.control="stop"
    end if
end sub

sub Local_Show()
    if not Local_Owned() or m.localView=invalid then return
    state=m.local : items=[] : actions=[] : title="Local" : area=state.area : status=state.status
    if state.selected<0
        actions.Push({id:"edit",label:"ZIP "+state.zip+"   Edit ZIP"})
        actions.Push({id:"retry",label:"Refresh"})
        matched=0
        for pass=0 to 1
            for i=0 to state.stations.Count()-1
                station=state.stations[i] : count=state.counts[i]
                if count>0 and pass=0 then matched++
                if (pass=0 and count>0) or (pass=1 and count=0)
                    action="Search" : logo=""
                    if count>0 then logo=state.matches[i][0].logo
                    if count=1 then action="Play"
                    if count>1 then action=count.ToStr()+" feeds"
                    detail=station.city
                    if station.distance<>"" then detail+="  ·  "+station.distance
                    items.Push({id:"station:"+i.ToStr(),title:station.network+"  "+station.callsign,detail:detail,number:station.number,logo:logo,action:action})
                end if
            end for
        end for
        if status="" then status=matched.ToStr()+" matched · "+state.stations.Count().ToStr()+" stations and subchannels"
        if state.stations.Count()=0 and not state.loading and state.status="" then status="No starred channels for this ZIP. Edit ZIP or star channels in your account."
    else
        station=state.stations[state.selected]
        title=station.callsign+"  "+station.network : area="Choose a channel from your lineup"
        actions=[{id:"back",label:"Back to stations"},{id:"search",label:"Search all my channels"}]
        if state.query<>"" then actions.Push({id:"clear",label:"Clear search"})
        feeds=state.matches[state.selected]
        if state.query<>"" then feeds=state.search : area="Search: "+state.query+" · up to 150 channels"
        for each feed in feeds
            items.Push({id:"feed:"+feed.key,title:feed.name,detail:station.callsign,number:station.number,logo:feed.logo,action:"Play"})
        end for
        if items.Count()=0 and status="" then status="No match yet. Search by call sign, network or city."
    end if
    if state.loading and Bool_Of(state.discovery,false) then items=[]
    m.sheet.visible=false : m.sheetHandler=""
    m.localView.config={title:title,area:area,status:status,items:items,actions:actions,focus:state.focus}
    m.localView.visible=true : m.nav.active="local" : m.area="page" : m.localView.setFocus(true)
    state.focus=""
end sub

sub onLocalChosen(event as object)
    if not Local_Owned() or m.localView=invalid or not event.getRoSGNode().isSameNode(m.localView) then return
    state=m.local : choice=m.localView.chosen
    if choice="edit"
        showKeyboard("liveLocalZip","Save a five-digit ZIP",state.zip,{})
    else if choice="retry"
        RoosterLocalLoad("",true)
    else if choice="back"
        Local_Back()
    else if choice="search"
        showKeyboard("localSearch","Search all my channels",state.query,{})
    else if choice="clear"
        Local_StopDiscovery()
        state.query="" : state.search=[] : state.focus="search" : state.phase="" : state.status=""
        Local_Show()
    else if Left(choice,8)="station:"
        if state.loading then return
        index=ToInt(Mid(choice,9),-1)
        if index<0 or index>=state.stations.Count() then return
        state.stationFocus=choice
        if state.counts[index]=1
            Local_Play(state.matches[index][0].key)
        else
            state.selected=index : state.query="" : state.search=[] : state.focus="" : state.status=""
            Local_Show()
        end if
    else if Left(choice,5)="feed:"
        Local_Play(Mid(choice,6))
    end if
end sub

sub Local_Play(key as string)
    if not Local_Owned() then return
    hit=invalid
    if Bool_Of(m.local.discovery,false)
        for each row in m.local.search
            if row.key=key then hit=row
        end for
        if hit=invalid
            for each rows in m.local.matches
                for each row in rows
                    if row.key=key then hit=row
                end for
            end for
        end if
    end if
    m.localReturn=true : m.localPlayed=false : m.localView.visible=false
    if type(hit)="roAssociativeArray" and type(hit.category)="roAssociativeArray"
        m.area="page" : showPage("live")
        m.livePage.command={action:"playCategory",client:"local",key:key,category:hit.category,profile:m.local.profile,scope:m.local.scope}
    else
        Rs_PlayChannel(key)
    end if
end sub

sub Local_Back()
    if not Local_Owned() then return
    Local_StopDiscovery()
    if m.local.selected>=0
        m.local.selected=-1 : m.local.query="" : m.local.search=[] : m.local.phase="" : m.local.status=""
        m.local.focus=m.local.stationFocus : Local_Show()
    else
        m.local.loading=false
        m.area="nav" : m.nav.setFocus(true)
    end if
end sub

sub onLocalClosed(event as object)
    if m.localView<>invalid and event.getRoSGNode().isSameNode(m.localView) then Local_Back()
end sub

sub onLocalNav(event as object)
    if m.localView<>invalid and event.getRoSGNode().isSameNode(m.localView)
        m.localTimer.control="stop" : m.area="nav" : m.nav.setFocus(true)
        Local_StopDiscovery() : m.local.loading=false
    end if
end sub
