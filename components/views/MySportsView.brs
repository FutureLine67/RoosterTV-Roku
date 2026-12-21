sub init()
    m.fonts={} : m.starts={} : m.current="hero" : m.scroll=0 : m.tabStart=0
    m.cfg={} : m.rows=[] : m.tabs=[] : m.footer=[] : m.controls=[]
    m.pendingOK="" : m.heldOK=false
    m.holdTimer=m.top.findNode("holdTimer")
    m.holdTimer.observeField("fire","onHoldOK")
    m.top.observeField("visible","onVisible")
    m.top.observeField("focusedChild","onFocusedChild")
    m.tabSlots=[] : m.cards=[] : m.headers=[] : m.tableSlots=[] : m.footerSlots=[]
    for i=0 to 11
        slot=MS_Button(m.top.findNode("tabs"),160,64)
        slot.icon=MS_Poster(slot.group,16,16,32,32)
        m.tabSlots.Push(slot)
    end for
    content=m.top.findNode("content")
    m.empty=MS_Label(content,0,0,1600,72,26,true)
    m.hero=MS_Card(content,true)
    m.tableTitle=MS_Label(content,920,0,680,44,27,true)
    m.tableMessage=MS_Label(content,920,52,680,42,22,false)
    for i=0 to 3
        slot=MS_Button(content,680,54)
        slot.label.horizAlign="left" : slot.label.translation=[16,0] : slot.label.width=350
        slot.record=MS_Label(slot.group,370,0,295,54,20,false)
        slot.record.horizAlign="right"
        slot.heading=MS_Label(slot.group,0,-24,680,22,17,true)
        slot.heading.color="0x9FA3AEFF"
        m.tableSlots.Push(slot)
    end for
    for i=0 to 4
        m.headers.Push(MS_Label(content,0,0,1600,44,29,true))
    end for
    for i=0 to 19
        m.cards.Push(MS_Card(content,false))
    end for
    for i=0 to 4
        m.footerSlots.Push(MS_Button(m.top.findNode("footer"),225,52))
    end for
    m.hint=MS_Label(m.top.findNode("footer"),0,0,540,52,19,false)
    m.hint.color="0x9FA3AEFF"
end sub

function MS_Text(value as dynamic) as string
    if value<>invalid and GetInterface(value,"ifString")<>invalid then return value
    return ""
end function

function MS_Label(parent as object,x as integer,y as integer,w as integer,h as integer,size as integer,bold as boolean) as object
    node=CreateObject("roSGNode","Label")
    node.translation=[x,y] : node.width=w : node.height=h : node.vertAlign="center"
    face="Regular"
    if bold then face="Bold"
    key=face+size.ToStr()
    if not m.fonts.DoesExist(key)
        font=CreateObject("roSGNode","Font")
        font.uri="pkg:/assets/fonts/RoosterTVSports-"+face+".ttf" : font.size=size
        m.fonts[key]=font
    end if
    node.font=m.fonts[key] : parent.appendChild(node)
    return node
end function

function MS_Poster(parent as object,x as integer,y as integer,w as integer,h as integer) as object
    node=CreateObject("roSGNode","Poster")
    node.translation=[x,y] : node.width=w : node.height=h : node.loadDisplayMode="scaleToFit"
    parent.appendChild(node)
    return node
end function

function MS_Button(parent as object,w as integer,h as integer) as object
    group=CreateObject("roSGNode","Group") : parent.appendChild(group)
    bg=MS_Poster(group,0,0,w,h) : bg.uri="pkg:/images/sports-pill.9.png"
    ring=MS_Poster(group,0,0,w,h) : ring.uri="pkg:/images/sports-pill-ring.9.png"
    label=MS_Label(group,8,0,w-16,h,23,true) : label.horizAlign="center"
    return {group:group,bg:bg,ring:ring,label:label,id:""}
end function

function MS_Card(parent as object,large as boolean) as object
    width=424 : height=196
    if large then width=900 : height=350
    slot=MS_Button(parent,width,height) : slot.label.visible=false
    slot.bg.uri="pkg:/images/sports-game.9.png" : slot.ring.uri="pkg:/images/sports-game-ring.9.png"
    slot.large=large : slot.sides=[]
    slot.title=MS_Label(slot.group,18,0,width-130,44,21,true)
    slot.phase=MS_Label(slot.group,width-105,0,87,44,19,true)
    slot.phase.horizAlign="right"
    slot.date=MS_Label(slot.group,18,height-42,width-36,42,20,true)
    for i=0 to 1
        x=0 : y=46+i*52 : w=width : h=48 : logo=36 : nameX=64 : size=24
        if large then x=i*450 : y=52 : w=450 : h=250 : logo=90 : nameX=124 : size=34
        bg=MS_Poster(slot.group,x,y,w,h) : bg.uri="pkg:/images/sports-team-gradient.png" : bg.loadDisplayMode="scaleToFill"
        image=MS_Poster(slot.group,x+16,y+Int((h-logo)/2),logo,logo)
        name=MS_Label(slot.group,x+nameX,y,w-nameX-72,h,size,true)
        score=MS_Label(slot.group,x+w-66,y,52,h,26,true) : score.horizAlign="right"
        slot.sides.Push({bg:bg,logo:image,name:name,score:score})
    end for
    ' Keep the focus outline above the colored team bands.
    slot.group.removeChild(slot.ring) : slot.group.appendChild(slot.ring)
    return slot
end function

sub render()
    if type(m.top.config)<>"roAssociativeArray" then return
    m.cfg=m.top.config : m.rows=m.cfg.rows
    m.tabs=[{id:"my",label:"My Sports",width:180},{id:"events",label:"All Events",width:182},{id:"tables",label:"Tables",width:144},{id:"networks",label:"League Networks",width:264},{id:"sport:all",label:"All",width:64}]
    for each sport in m.cfg.sports
        m.tabs.Push({id:"sport:"+sport,label:UCase(Left(sport,3)),width:64})
    end for
    m.tabs.Push({id:"scores",label:"◉",width:64})
    m.tabs.Push({id:"edit",label:"+",width:64})
    m.tabs.Push({id:"refresh",label:"↻",width:64})
    m.footer=[]
    if m.cfg.schedulePage>0 then m.footer.Push({id:"gamesPrevious",label:"Previous games"})
    if m.cfg.schedulePage+1<m.cfg.schedulePages then m.footer.Push({id:"gamesNext",label:"More games"})
    if m.cfg.teamPage>0 then m.footer.Push({id:"teamsPrevious",label:"Previous teams"})
    if m.cfg.teamPage+1<m.cfg.teamPages then m.footer.Push({id:"teamsNext",label:"More teams"})
    m.footer.Push({id:"close",label:"Close"})
    if MS_Text(m.cfg.focusId)<>"" then m.current=m.cfg.focusId
    if MS_Describe(m.current)=invalid
        m.current="my"
        if type(m.cfg.hero)="roAssociativeArray" then m.current="hero"
    end if
    paint()
end sub

function MS_Describe(id as string) as dynamic
    for i=0 to m.tabs.Count()-1
        if m.tabs[i].id=id then return {zone:"tabs",index:i}
    end for
    if id="hero" and type(m.cfg.hero)="roAssociativeArray" then return {zone:"hero",index:0}
    if Left(id,4)="row:"
        parts=id.Split(":")
        if parts.Count()=3
            row=Val(parts[1]) : col=Val(parts[2])
            if row>=0 and row<m.rows.Count() and col>=0 and col<m.rows[row].games.Count() then return {zone:"rows",index:row,col:col}
        end if
    end if
    for i=0 to m.footer.Count()-1
        if m.footer[i].id=id then return {zone:"footer",index:i}
    end for
    return invalid
end function

function MS_RowTarget(row as integer,col as integer,direction as integer) as string
    while row>=0 and row<m.rows.Count()
        count=m.rows[row].games.Count()
        if count>0
            if col>=count then col=count-1
            return "row:"+row.ToStr()+":"+col.ToStr()
        end if
        row+=direction
    end while
    if direction<0 and type(m.cfg.hero)="roAssociativeArray" then return "hero"
    if direction<0 then return "my"
    return m.footer[0].id
end function

function MS_Move(key as string) as string
    at=MS_Describe(m.current)
    if at=invalid then return "my"
    if at.zone="rows"
        if key="left" and at.col=0 then return "@nav"
        if key="left" then return "row:"+at.index.ToStr()+":"+(at.col-1).ToStr()
        if key="right" and at.col+1<m.rows[at.index].games.Count() then return "row:"+at.index.ToStr()+":"+(at.col+1).ToStr()
        if key="up" then return MS_RowTarget(at.index-1,at.col,-1)
        if key="down" then return MS_RowTarget(at.index+1,at.col,1)
    else if at.zone="hero"
        if key="up" then return "my"
        if key="down" then return MS_RowTarget(0,0,1)
        if key="left" then return "@nav"
        if key="right" then return "tables"
    else
        list=m.tabs
        if at.zone="footer" then list=m.footer
        if key="left" and at.index=0 then return "@nav"
        if key="left" then return list[at.index-1].id
        if key="right" and at.index+1<list.Count() then return list[at.index+1].id
        if key="up" and at.zone="footer" then return MS_RowTarget(m.rows.Count()-1,0,-1)
        if key="down" and at.zone="tabs"
            if type(m.cfg.hero)="roAssociativeArray" then return "hero"
            return MS_RowTarget(0,0,1)
        end if
    end if
    return m.current
end function

function MS_Action(id as string) as string
    at=MS_Describe(id)
    if at<>invalid
        if at.zone="hero" then return "event:"+m.cfg.hero.eventKey
        if at.zone="rows" then return "event:"+m.rows[at.index].games[at.col].eventKey
    end if
    return id
end function

sub MS_BindButton(slot as object,id as string,title as string,x as integer,y as integer,width as integer,selected as boolean)
    slot.id=id : slot.group.visible=true : slot.group.translation=[x,y]
    slot.bg.width=width : slot.ring.width=width : slot.label.width=width-16 : slot.label.text=title
    slot.bg.blendColor="0x22252DFF" : slot.label.color="0xFFFFFFFF"
    if selected then slot.bg.blendColor="0xF6F6F7FF" : slot.label.color="0x111216FF"
    if slot.icon<>invalid
        slot.label.translation=[8,0] : slot.icon.blendColor="0xFFFFFFFF"
        if selected then slot.icon.blendColor="0x111216FF"
        if slot.icon.visible then slot.label.translation=[56,0] : slot.label.width=width-64
    end if
    slot.ring.blendColor="0x555962FF"
    if id=m.current and m.top.isInFocusChain() then slot.ring.blendColor="0xFFFFFFFF"
end sub

function MS_Color(value as dynamic) as string
    text=MS_Text(value).Replace("#","")
    if CreateObject("roRegex","^[A-Fa-f0-9]{6}$","").IsMatch(text) then return "0x"+text+"FF"
    return "0x343A48FF"
end function

sub MS_Image(node as object,uri as string)
    if node.uri<>uri then node.uri=uri
    node.visible=uri<>""
end sub

sub MS_BindCard(slot as object,id as string,game as object,x as integer,y as integer)
    slot.id=id : slot.group.visible=true : slot.group.translation=[x,y]
    slot.bg.blendColor="0x262931FF"
    slot.title.text=MS_Text(game.leagueName)
    slot.phase.visible=game.state="in" or game.state="post"
    slot.phase.text="LIVE"
    if game.state="post" then slot.phase.text="FINAL"
    date=CreateObject("roDateTime") : date.FromISO8601String(game.start) : date.ToLocalTime()
    slot.date.text=date.AsDateString("short-month-short-weekday")+" · "+Cal_Clock(date,false)
    sides=[game.away,game.home]
    if game.homeFirst=true then sides=[game.home,game.away]
    for i=0 to 1
        view=slot.sides[i] : side=sides[i]
        view.bg.blendColor=MS_Color(side.color)
        MS_Image(view.logo,MS_Text(side.logo))
        view.name.text=MS_Text(side.n) : view.score.text=""
        view.score.visible=game.state<>"pre" and m.cfg.hideScores<>true
        if view.score.visible then view.score.text=MS_Text(side.score)
    end for
    slot.ring.blendColor="0x555962FF" : slot.ring.uri="pkg:/images/sports-game-ring.9.png"
    if m.current=id and m.top.isInFocusChain() then slot.ring.blendColor="0xFFFFFFFF" : slot.ring.uri="pkg:/images/sports-game-focus.9.png"
end sub

sub MS_ClearCard(slot as object)
    slot.group.visible=false
    for each side in slot.sides
        MS_Image(side.logo,"")
    end for
end sub

function MS_TabStart(tabs as object,focus as integer,start as integer,slots as integer,width as integer) as integer
    if tabs.Count()=0 then return 0
    if start<0 or start>=tabs.Count() then start=0
    if focus<0 then return start
    if focus<start then start=focus
    while start<focus
        x=0 : finish=start
        for i=start to tabs.Count()-1
            if i-start>=slots or x+tabs[i].width>width then exit for
            x+=tabs[i].width+8 : finish=i+1
        end for
        if focus<finish then exit while
        start++
    end while
    return start
end function

sub paint()
    if m.cfg.mySports<>true then return
    at=MS_Describe(m.current)
    if at=invalid then return
    m.controls=[] : m.top.focusId=m.current : m.top.focusIndex=-1
    if at.zone="tabs" then m.tabStart=MS_TabStart(m.tabs,at.index,m.tabStart,m.tabSlots.Count(),1600)
    x=0
    for each slot in m.tabSlots
        slot.group.visible=false
    end for
    for i=0 to m.tabSlots.Count()-1
        slot=m.tabSlots[i] : tabIndex=m.tabStart+i
        if tabIndex<m.tabs.Count()
            item=m.tabs[tabIndex]
            if x+item.width>1600 then exit for
            icon=""
            if tabIndex<4 then icon="pkg:/images/sports-"+["my","events","tables","networks"][tabIndex]+".png"
            if item.id="scores" then icon="pkg:/images/sports-eye.png"
            MS_Image(slot.icon,icon)
            slot.label.visible=item.id<>"scores"
            slot.label.font=m.fonts["Bold23"]
            if Left(item.id,6)="sport:"
                if not m.fonts.DoesExist("Bold18")
                    font=CreateObject("roSGNode","Font") : font.uri="pkg:/assets/fonts/RoosterTVSports-Bold.ttf" : font.size=18
                    m.fonts["Bold18"]=font
                end if
                slot.label.font=m.fonts["Bold18"]
            end if
            MS_BindButton(slot,item.id,item.label,x,0,item.width,item.id="my" or item.id="sport:"+m.cfg.sport)
            x+=item.width+8 : m.controls.Push({id:item.id,label:item.label})
        end if
    end for
    base=80
    if type(m.cfg.hero)="roAssociativeArray" then base=400
    if at.zone="hero" then m.scroll=0
    if at.zone="rows"
        y=base+at.index*260
        if y<m.scroll then m.scroll=y
        if y+240>m.scroll+850 then m.scroll=y+240-850
        row=m.rows[at.index] : first=m.starts[row.id]
        if first=invalid then first=0
        if at.col<first then first=at.col
        if at.col>first+2 then first=at.col-2
        m.starts[row.id]=first
    end if
    m.top.findNode("content").translation=[0,-m.scroll]
    m.hero.group.visible=false : m.tableTitle.visible=false : m.tableMessage.visible=false
    m.empty.visible=type(m.cfg.hero)<>"roAssociativeArray"
    m.empty.text="No games in the available team schedules."
    if m.rows.Count()=0 then m.empty.text="No followed teams. Use + to follow a team."
    if type(m.cfg.hero)="roAssociativeArray" and m.scroll<350
        MS_BindCard(m.hero,"hero",m.cfg.hero,0,0)
        m.controls.Push({id:"hero",label:m.cfg.hero.title,game:m.cfg.hero})
        m.tableTitle.visible=true : m.tableMessage.visible=true
        m.tableTitle.text=m.cfg.hero.leagueName+" table" : m.tableMessage.text=MS_Text(m.cfg.tableMessage)
    else
        MS_ClearCard(m.hero)
    end if
    tableY=44 : previousGroup=""
    for i=0 to 3
        slot=m.tableSlots[i] : slot.group.visible=false
        if m.scroll<350 and i<m.cfg.standings.Count()
            row=m.cfg.standings[i]
            slot.heading.visible=row.group<>previousGroup
            if slot.heading.visible then tableY+=26 : slot.heading.text=row.group
            previousGroup=row.group
            MS_BindButton(slot,"standing",row.rank.ToStr()+"  "+row.name,920,tableY,680,false)
            tableY+=58
            slot.label.width=350
            slot.ring.blendColor="0x555962FF"
            if row.selected then slot.ring.blendColor="0xF6CF38FF"
            record=[]
            for each key in ["conf","wins","losses","ties","winPercent","gamesBehind","points"]
                stat=row.stats[key]
                if type(stat)="roAssociativeArray" then record.Push(stat.label+" "+stat.value)
            end for
            slot.record.text=record.Join("  ")
        end if
    end for
    nextSlot=0
    for i=0 to 4
        header=m.headers[i] : header.visible=false
        if i<m.rows.Count()
            row=m.rows[i] : y=base+i*260
            if y+240>m.scroll and y<m.scroll+850
                header.visible=true : header.translation=[0,y] : header.text=row.title+" · "+row.games.Count().ToStr()+" games"
                first=m.starts[row.id]
                if first=invalid then first=0
                for col=first to first+3
                    if col>=row.games.Count() then exit for
                    id="row:"+i.ToStr()+":"+col.ToStr()
                    MS_BindCard(m.cards[nextSlot],id,row.games[col],(col-first)*444,y+44)
                    m.controls.Push({id:id,label:row.games[col].title,game:row.games[col]})
                    nextSlot++
                end for
            end if
        end if
    end for
    for i=nextSlot to m.cards.Count()-1
        MS_ClearCard(m.cards[i])
    end for
    m.hint.text="Teams "+(m.cfg.teamPage+1).ToStr()+"/"+m.cfg.teamPages.ToStr()+" · Games "+(m.cfg.schedulePage+1).ToStr()+"/"+m.cfg.schedulePages.ToStr()+" · Hold OK: watch"
    if MS_Text(m.cfg.subtitle)<>"" then m.hint.text=m.cfg.subtitle
    if Left(m.current,6)="sport:" then m.hint.text="Sport: "+Mid(m.current,7)
    for i=0 to 4
        slot=m.footerSlots[i] : slot.group.visible=false
        if i<m.footer.Count()
            item=m.footer[i]
            MS_BindButton(slot,item.id,item.label,560+i*210,0,200,false)
            m.controls.Push({id:item.id,label:item.label})
        end if
    end for
    for i=0 to m.controls.Count()-1
        if m.controls[i].id=m.current then m.top.focusIndex=i
    end for
end sub

function onKeyEvent(key as string,press as boolean) as boolean
    if key="OK" and not press and m.pendingOK<>""
        id=m.pendingOK : held=m.heldOK
        m.pendingOK="" : m.holdTimer.control="stop"
        if not held then m.top.chosen=MS_Action(id)
        return true
    end if
    if not press then return false
    if key<>"OK" then m.pendingOK="" : m.holdTimer.control="stop"
    if key="back"
        if m.current="my" then m.top.navRequested=true else m.current="my" : m.scroll=0 : paint()
        return true
    end if
    if key="options" then m.top.closed=true : return true
    if key="OK"
        action=MS_Action(m.current)
        if Left(action,6)="event:"
            if m.pendingOK="" then m.pendingOK=m.current : m.heldOK=false : m.holdTimer.control="start"
        else
            m.top.chosen=action
        end if
        return true
    end if
    if key="up" or key="down" or key="left" or key="right"
        target=MS_Move(key)
        if target="@nav" then m.top.navRequested=true else m.current=target : paint()
        return true
    end if
    return false
end function

sub onHoldOK()
    if m.pendingOK="" or not m.top.visible or not m.top.isInFocusChain() then return
    m.heldOK=true : m.top.watchRequested=MS_Action(m.pendingOK)
end sub

sub onVisible()
    if not m.top.visible then m.pendingOK="" : m.holdTimer.control="stop"
end sub

sub onFocusedChild()
    if not m.top.isInFocusChain() then m.pendingOK="" : m.holdTimer.control="stop"
    paint()
end sub
