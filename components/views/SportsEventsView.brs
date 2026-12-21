sub init()
    m.cfg = {items:[]}
    m.controls = []
    m.current = ""
    m.scroll = 0
    m.dayFirst=3
    m.fonts = {}
    m.pendingOK="" : m.heldOK=false
    m.holdTimer=m.top.findNode("holdTimer")
    m.holdTimer.observeField("fire","onHoldOK")
    m.clockTimer=m.top.findNode("clockTimer")
    m.clockTimer.observeField("fire","onClockTick")
    m.pollTimer=m.top.findNode("pollTimer")
    m.pollTimer.observeField("fire","onPollTick")
    m.top.observeField("visible","onSportsVisible")
    m.tabSlots = []
    m.daySlots = []
    m.sportSlots = []
    m.gameSlots = []
    m.footerSlots = []
    m.headingSlots = []
    for i = 0 to 5
        m.tabSlots.Push(Sp_Button(m.top.findNode("tabs"),0,0,180,64))
    end for
    for i=0 to 3
        icon=Sp_Poster(m.tabSlots[i].group,16,16,32,32)
        icon.uri="pkg:/images/sports-"+["my","events","tables","networks"][i]+".png"
        m.tabSlots[i].icon=icon
    end for
    m.eye=Sp_Poster(m.tabSlots[4].group,16,16,32,32)
    m.eye.uri="pkg:/images/sports-eye.png"
    m.tabSlots[4].label.visible=false
    for i = 0 to 11
        m.daySlots.Push(Sp_Button(m.top.findNode("days"),0,0,130,64))
    end for
    for i = 0 to 6
        m.sportSlots.Push(Sp_Button(m.top.findNode("sports"),0,0,180,64))
    end for
    m.editSlot = Sp_Button(m.top.findNode("edit"),0,0,1600,64)
    m.editSlot.label.horizAlign = "left"
    m.editSlot.label.translation = [24,0]
    m.editSlot.label.width = 1540
    m.editRight=Sp_Label(m.editSlot.group,1180,0,392,64,25,true)
    m.editRight.horizAlign="right" : m.editRight.text="Edit League List ›"
    m.editSlot.bg.uri="pkg:/images/sports-edit.9.png"
    m.editSlot.normalRing="pkg:/images/sports-edit-ring.9.png"
    m.editSlot.focusRing="pkg:/images/sports-edit-focus.9.png"
    for i = 0 to 11
        m.gameSlots.Push(Sp_Game(m.top.findNode("games")))
    end for
    for i = 0 to 2
        title = Sp_Label(m.top.findNode("headers"),0,0,1300,40,23,true)
        count = Sp_Label(m.top.findNode("headers"),1350,0,250,40,23,false)
        count.horizAlign = "right"
        m.headingSlots.Push({title:title,count:count})
    end for
    m.pageLabel = Sp_Label(m.top.findNode("footer"),0,0,450,52,22,false)
    for i = 0 to 3
        m.footerSlots.Push(Sp_Button(m.top.findNode("footer"),500+i*275,0,255,52))
    end for
    m.top.findNode("clock").font=m.fonts["Bold28"]
    m.top.findNode("status").font=m.fonts["Regular23"]
    for i=0 to 3
        m.tabSlots[i].label.font=m.fonts["Bold23"]
    end for
    for each slot in m.daySlots
        slot.label.font=m.fonts["Bold22"]
    end for
    m.top.observeField("focusedChild","paint")
end sub

function Sp_Text(value as dynamic) as string
    if value <> invalid and GetInterface(value,"ifString") <> invalid then return value
    return ""
end function

function Sp_Label(parent as object,x as integer,y as integer,w as integer,h as integer,size as integer,bold as boolean) as object
    label = CreateObject("roSGNode","Label")
    label.translation = [x,y]
    label.width = w : label.height = h
    label.vertAlign = "center"
    label.wrap = false
    face="Regular"
    if bold then face="Bold"
    key=face+size.ToStr()
    if not m.fonts.DoesExist(key)
        font=CreateObject("roSGNode","Font")
        font.uri="pkg:/assets/fonts/RoosterTVSports-"+face+".ttf"
        font.size=size
        m.fonts[key]=font
    end if
    label.font=m.fonts[key]
    parent.appendChild(label)
    return label
end function

function Sp_Button(parent as object,x as integer,y as integer,w as integer,h as integer) as object
    group = CreateObject("roSGNode","Group")
    group.translation = [x,y]
    bg = CreateObject("roSGNode","Poster")
    bg.uri = "pkg:/images/sports-pill.9.png" : bg.width = w : bg.height = h
    group.appendChild(bg)
    ring = CreateObject("roSGNode","Poster")
    ring.uri = "pkg:/images/sports-pill-ring.9.png" : ring.width = w : ring.height = h
    group.appendChild(ring)
    label = Sp_Label(group,8,0,w-16,h,25,true)
    label.horizAlign = "center"
    parent.appendChild(group)
    return {group:group,bg:bg,ring:ring,label:label,width:w,height:h,id:"",normalRing:"pkg:/images/sports-pill-ring.9.png",focusRing:"pkg:/images/sports-pill-focus.9.png"}
end function

function Sp_Poster(parent as object,x as integer,y as integer,w as integer,h as integer) as object
    node = CreateObject("roSGNode","Poster")
    node.translation = [x,y] : node.width = w : node.height = h
    node.loadDisplayMode = "scaleToFit"
    parent.appendChild(node)
    return node
end function

function Sp_Game(parent as object) as object
    slot = Sp_Button(parent,0,0,788,100)
    slot.label.visible = false
    slot.bg.uri = "pkg:/images/sports-game.9.png"
    slot.normalRing="pkg:/images/sports-game-ring.9.png"
    slot.focusRing="pkg:/images/sports-game-focus.9.png"
    slot.time = Sp_Label(slot.group,26,20,90,60,28,true)
    slot.period = Sp_Label(slot.group,99,48,30,24,14,true)
    slot.league = Sp_Label(slot.group,157,20,47,60,13,true)
    slot.leaguePoster = Sp_Poster(slot.group,156,28,44,44)
    divider = CreateObject("roSGNode","Rectangle")
    divider.translation = [218,22] : divider.width = 2 : divider.height = 56 : divider.color = "0x41444CFF"
    slot.group.appendChild(divider)
    slot.awayPoster = Sp_Poster(slot.group,236,28,44,44)
    slot.awayInitial = Sp_Label(slot.group,236,28,44,44,20,true)
    slot.away = Sp_Label(slot.group,302,20,143,36,22,true)
    slot.awayRecord = Sp_Label(slot.group,302,56,104,25,16,false)
    slot.awayScore = Sp_Label(slot.group,408,56,38,25,20,true)
    at = Sp_Label(slot.group,450,26,30,48,23,false) : at.text = "@" : at.color = "0x999DA8FF" : slot.at = at
    slot.homePoster = Sp_Poster(slot.group,490,28,44,44)
    slot.homeInitial = Sp_Label(slot.group,490,28,44,44,20,true)
    slot.home = Sp_Label(slot.group,550,20,130,36,22,true)
    slot.homeRecord = Sp_Label(slot.group,550,56,90,25,16,false)
    slot.homeScore = Sp_Label(slot.group,642,56,38,25,20,true)
    slot.network = Sp_Label(slot.group,686,26,72,48,17,true)
    slot.network.horizAlign = "center"
    arrow = Sp_Label(slot.group,762,26,20,48,25,false) : arrow.text = "›" : arrow.color = "0x9FA3AEFF"
    slot.eventTitle = Sp_Label(slot.group,236,20,420,60,23,true)
    slot.eventTitle.visible = false
    return slot
end function

sub Sp_Control(id as string,label as string,zone as string,index as integer,x as integer,y as integer,width as integer,height as integer)
    m.controls.Push({id:id,label:label,zone:zone,index:index,x:x,y:y,w:width,h:height})
end sub

sub render()
    m.cfg = m.top.config
    if type(m.cfg) <> "roAssociativeArray" then return
    m.controls = [] : m.keys = {} : m.zones = {tabs:[],days:[],sports:[],edit:[],games:[],footer:[]}
    m.games = [] : m.rects = {} : m.gridRows = [] : m.headers = []
    if type(m.cfg.items) = "roArray"
        for each item in m.cfg.items
            m.keys[Sp_Text(item.id)] = item
            if type(item.game) = "roAssociativeArray" then m.games.Push(item)
        end for
    end if
    titles = ["My Sports","All Events","Tables","League Networks","◉","↻"]
    ids = ["my","events","tables","networks","scores","refresh"]
    xs = [0,196,390,550,1330,1406] : widths = [184,182,148,274,64,64]
    for i = 0 to 5
        Sp_Control(ids[i],titles[i],"tabs",i,xs[i],0,widths[i],64)
        m.zones.tabs.Push(ids[i])
    end for
    m.days = []
    dayX=0
    for offset = -7 to 7
        date = Cal_OffsetDate(CreateObject("roDateTime").AsSeconds(),offset)
        clock = CreateObject("roDateTime") : clock.FromISO8601String(date.key+"T12:00:00Z")
        label = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"][clock.GetDayOfWeek()] + " " + date.day.ToStr()
        if offset = 0 then label = "Today"
        if offset = -1 then label = "Yesterday"
        if offset = 1 then label = "Tomorrow"
        id = "day:" + offset.ToStr()
        width=Sp_DayWidth(label)
        m.days.Push({id:id,label:label,width:width}) : m.zones.days.Push(id)
        Sp_Control(id,label,"days",offset+7,dayX,88,width,64)
        dayX+=width+8
    end for
    m.sports = [{id:"sport:all",label:"All"}]
    if type(m.cfg.sports) = "roArray"
        for each sport in m.cfg.sports
            m.sports.Push({id:"sport:"+sport,label:sport})
        end for
    end if
    for i = 0 to m.sports.Count()-1
        item = m.sports[i] : m.zones.sports.Push(item.id)
        Sp_Control(item.id,item.label,"sports",i,i*250,176,230,64)
    end for
    Sp_Control("edit","Showing "+Sp_Text(m.cfg.leagueCount)+" leagues                         Edit League List ›","edit",0,0,266,1600,64)
    m.zones.edit.Push("edit")
    y = 0 : previous = "" : row = [] : col = 0
    for i = 0 to m.games.Count()-1
        item = m.games[i] : game = item.game : phase = Sp_Text(game.state)
        if phase <> previous
            if row.Count()>0 then m.gridRows.Push(row) : row=[] : y+=120
            title = "COMING UP"
            if phase="in" then title="LIVE NOW"
            if phase="post" then title="FINISHED"
            m.headers.Push({y:y,title:title,state:phase})
            y+=44 : col=0 : previous=phase
        end if
        rect = {id:item.id,row:m.gridRows.Count(),col:col,y:y}
        m.rects[item.id] = rect : row.Push(item.id) : m.zones.games.Push(item.id)
        Sp_Control(item.id,item.label,"games",i,col*812,424+y,788,100)
        col++
        if col=2 then m.gridRows.Push(row) : row=[] : col=0 : y+=120
    end for
    if row.Count()>0 then m.gridRows.Push(row) : y+=120
    m.gridHeight = y
    m.footer = []
    for each id in ["previousGames","nextGames","league","close"]
        if m.keys.DoesExist(id)
            item = m.keys[id]
            label = item.label
            if id="league" then label=Sp_Text(m.cfg.leagueTitle)
            idx=m.footer.Count() : m.footer.Push({id:id,label:label}) : m.zones.footer.Push(id)
            Sp_Control(id,label,"footer",idx,500+idx*275,966,255,52)
        end if
    end for
    selected = Sp_Text(m.cfg.focusId)
    if selected <> "" then m.current=selected
    found = false
    for each control in m.controls
        if control.id=m.current then found=true
    end for
    if not found
        m.current="events"
        if m.games.Count()>0 then m.current=m.games[0].id
    end if
    paint()
end sub

function Sp_Current() as dynamic
    for each control in m.controls
        if control.id=m.current then return control
    end for
    return invalid
end function

sub Sp_Bind(slot as object,id as string,label as string,x as integer,w as integer,selected as boolean,transparent = false as boolean)
    slot.id=id : slot.group.translation=[x,0] : slot.group.visible=true
    slot.bg.width=w : slot.ring.width=w : slot.label.width=w-16
    slot.label.text=label
    slot.label.translation=[8,0]
    if slot.icon<>invalid
        slot.label.translation=[56,0] : slot.label.width=w-64
        slot.icon.blendColor="0xFFFFFFFF"
        if selected then slot.icon.blendColor="0x101114FF"
    end if
    slot.bg.blendColor="0x262931FF" : slot.bg.opacity=1
    slot.ring.blendColor="0x4E525EFF"
    ringUri=slot.normalRing
    slot.label.color="0xFFFFFFFF"
    if transparent then slot.bg.opacity=0 : slot.ring.opacity=0 : slot.label.color="0x9FA3AEFF" else slot.ring.opacity=1
    if selected then slot.bg.opacity=1 : slot.bg.blendColor="0xF6F6F7FF" : slot.label.color="0x101114FF" : slot.ring.opacity=0
    if m.current=id and m.top.isInFocusChain() then slot.ring.opacity=1 : slot.ring.blendColor="0xFFFFFFFF" : ringUri=slot.focusRing
    if slot.ring.uri<>ringUri then slot.ring.uri=ringUri
end sub

sub Sp_Image(node as object,uri as string)
    if node.uri<>uri then node.uri=uri
    node.visible=uri<>""
end sub

sub paint()
    if m.tabSlots=invalid or m.controls=invalid or m.controls.Count()=0 then return
    current=Sp_Current()
    if current=invalid then return
    m.top.focusId=m.current
    m.top.focusIndex=-1
    for i=0 to m.cfg.items.Count()-1
        if m.cfg.items[i].id=m.current then m.top.focusIndex=i
    end for
    for i=0 to 5
        control=m.controls[i]
        Sp_Bind(m.tabSlots[i],control.id,control.label,control.x,control.w,control.id="events")
    end for
    day=7
    if m.cfg.day<>invalid then day=m.cfg.day+7
    if current.zone="days" then day=current.index
    first=m.dayFirst
    if day<first then first=day
    if day>first+11 then first=day-11
    if first<0 then first=0
    if first>3 then first=3
    m.dayFirst=first
    offsetX=0
    if first>0 then offsetX=-36
    m.top.findNode("days").translation=[offsetX,0]
    x=0
    for i=0 to 11
        item=m.days[first+i]
        Sp_Bind(m.daySlots[i],item.id,item.label,x,item.width,item.id="day:"+m.cfg.day.ToStr(),true)
        x+=item.width+8
    end for
    sportIndex=0
    for i=0 to m.sports.Count()-1
        if m.sports[i].id="sport:"+Sp_Text(m.cfg.sport) then sportIndex=i
    end for
    if current.zone="sports" then sportIndex=current.index
    first=sportIndex-2
    if first<0 then first=0
    x=0
    for i=0 to 6
        slot=m.sportSlots[i] : slot.group.visible=false
        if first+i<m.sports.Count()
            item=m.sports[first+i]
            width=120+Len(item.label)*12
    if width>320 then width=320
            if width<140 then width=140
            if x+width<=1600
                Sp_Bind(slot,item.id,item.label,x,width,item.id="sport:"+Sp_Text(m.cfg.sport))
                x+=width+16
            end if
        end if
    end for
    Sp_Bind(m.editSlot,"edit","Showing "+Sp_Text(m.cfg.leagueCount)+" leagues",0,1600,false)
    m.top.findNode("status").text=Sp_Text(m.cfg.subtitle)
    onClockTick()
    if current.zone="games"
        rect=m.rects[m.current]
        if rect.y<m.scroll then m.scroll=rect.y
        if rect.y+100>m.scroll+524 then m.scroll=rect.y+100-524
    end if
    maxScroll=m.gridHeight-524
    if maxScroll<0 then maxScroll=0
    if m.scroll>maxScroll then m.scroll=maxScroll
    if m.scroll<0 then m.scroll=0
    for i=0 to 2
        slot=m.headingSlots[i] : slot.title.visible=false : slot.count.visible=false
        if i<m.headers.Count()
            header=m.headers[i] : y=header.y-m.scroll
            if y>-40 and y<524
                slot.title.visible=true : slot.count.visible=true
                slot.title.translation=[8,y] : slot.count.translation=[1350,y]
                slot.title.text=header.title
                count=0
                for each game in m.games
                    if game.game.state=header.state then count++
                end for
                if type(m.cfg.stateCounts)="roAssociativeArray" and m.cfg.stateCounts.DoesExist(header.state) then count=m.cfg.stateCounts[header.state]
                slot.count.text=count.ToStr()+" games"
            end if
        end if
    end for
    nextSlot=0
    for each item in m.games
        rect=m.rects[item.id] : y=rect.y-m.scroll
        if y+100>0 and y<524 and nextSlot<m.gameSlots.Count()
            Sp_BindGame(m.gameSlots[nextSlot],item,rect.col*812,y)
            nextSlot++
        end if
    end for
    for i=nextSlot to m.gameSlots.Count()-1
        slot=m.gameSlots[i] : slot.group.visible=false
        Sp_Image(slot.awayPoster,"") : Sp_Image(slot.homePoster,"") : Sp_Image(slot.leaguePoster,"")
    end for
    m.pageLabel.text=Sp_Text(m.cfg.pageText)
    for i=0 to 3
        slot=m.footerSlots[i] : slot.group.visible=false
        if i<m.footer.Count()
            item=m.footer[i] : Sp_Bind(slot,item.id,item.label,500+i*275,255,false)
        end if
    end for
end sub

function Sp_DayWidth(label as string) as integer
    if label="Today" then return 114
    if label="Yesterday" then return 156
    if label="Tomorrow" then return 160
    widths={Mon:82,Tue:75,Wed:82,Thu:75,Fri:62,Sat:68,Sun:75}
    width=widths[Left(label,3)]
    if width=invalid then width=82
    parts=label.Split(" ")
    if parts.Count()>1 and Len(parts[1])=1 then width-=12
    return width+48
end function

sub Sp_BindGame(slot as object,item as object,x as integer,y as integer)
    game=item.game
    slot.group.visible=true : slot.group.translation=[x,y] : slot.id=item.id
    slot.bg.blendColor="0x262931FF"
    slot.ring.opacity=1 : slot.ring.blendColor="0x4E525EFF"
    ringUri=slot.normalRing
    if m.current=item.id and m.top.isInFocusChain() then slot.ring.blendColor="0xFFFFFFFF" : ringUri=slot.focusRing
    if slot.ring.uri<>ringUri then slot.ring.uri=ringUri
    clock=CreateObject("roDateTime") : clock.FromISO8601String(Sp_Text(game.start)) : clock.ToLocalTime()
    hour=clock.GetHours() : period="AM"
    if hour>=12 then period="PM"
    if hour>12 then hour-=12
    if hour=0 then hour=12
    slot.time.text=hour.ToStr()+":"+Cal_Pad(clock.GetMinutes())
    slot.period.text=period
    periodX=94
    if hour>=10 then periodX=112
    slot.period.translation=[periodX,48]
    if game.state="in" then slot.time.text="LIVE" : slot.period.text=""
    if game.state="post" then slot.time.text="FINAL" : slot.period.text=""
    slot.league.text=Sp_Text(game.leagueShort)
    leagueLogo=Sp_Text(game.leagueLogo)
    Sp_Image(slot.leaguePoster,leagueLogo) : slot.league.visible=leagueLogo=""
    away=game.away : home=game.home
    slot.at.text="@"
    if game.homeFirst=true then away=game.home : home=game.away : slot.at.text="v"
    slot.away.text=Sp_Text(away.n) : slot.home.text=Sp_Text(home.n)
    slot.awayRecord.text=Sp_Text(away.record) : slot.homeRecord.text=Sp_Text(home.record)
    slot.awayRecord.color="0x9FA3AEFF" : slot.homeRecord.color="0x9FA3AEFF"
    Sp_Image(slot.awayPoster,Sp_Text(away.logo)) : Sp_Image(slot.homePoster,Sp_Text(home.logo))
    slot.awayInitial.text=UCase(Left(Sp_Text(away.n),2)) : slot.homeInitial.text=UCase(Left(Sp_Text(home.n),2))
    slot.awayInitial.visible=Sp_Text(away.logo)="" : slot.homeInitial.visible=Sp_Text(home.logo)=""
    slot.awayScore.text="" : slot.homeScore.text=""
    if game.state<>"pre" and m.cfg.hideScores<>true
        slot.awayScore.text=Sp_Text(away.score) : slot.homeScore.text=Sp_Text(home.score)
    end if
    slot.network.text=""
    if type(game.networks)="roArray" and game.networks.Count()>0 then slot.network.text=Sp_Text(game.networks[0])
    extra=0
    if slot.network.text="" then extra=34
    slot.away.width=143+extra : slot.awayRecord.width=104+extra : slot.awayScore.translation=[408+extra,56]
    slot.at.translation=[450+extra,26]
    slot.homePoster.translation=[490+extra,28] : slot.homeInitial.translation=[490+extra,28]
    slot.home.translation=[550+extra,20] : slot.home.width=130+extra
    slot.homeRecord.translation=[550+extra,56] : slot.homeRecord.width=90+extra
    slot.homeScore.translation=[642+extra*2,56]
    slot.eventTitle.visible=Sp_Text(away.n)="" or Sp_Text(home.n)=""
    slot.eventTitle.text=Sp_Text(game.title)
    slot.at.visible=not slot.eventTitle.visible
end sub

function Sp_First(zone as string) as string
    ids=m.zones[zone]
    if zone="days" then return "day:"+m.cfg.day.ToStr()
    if zone="sports" then return "sport:"+Sp_Text(m.cfg.sport)
    if ids.Count()>0 then return ids[0]
    return "edit"
end function

function Sp_Move(key as string) as string
    current=Sp_Current()
    if current=invalid then return m.current
    zone=current.zone : index=current.index : ids=m.zones[zone]
    if zone="games"
        rect=m.rects[m.current] : row=rect.row : col=rect.col
        if key="left" and col=0 then return "@nav"
        if key="left" then return m.gridRows[row][0]
        if key="right" and col=0 and m.gridRows[row].Count()>1 then return m.gridRows[row][1]
        if key="up" and row=0 then return "edit"
        if key="down" and row=m.gridRows.Count()-1 then return Sp_First("footer")
        if key="up" then row--
        if key="down" then row++
        if row>=0 and row<m.gridRows.Count()
            if col>=m.gridRows[row].Count() then col=0
            return m.gridRows[row][col]
        end if
        return m.current
    end if
    if key="left" and index=0 then return "@nav"
    if key="left" and index>0 then return ids[index-1]
    if key="right" and index<ids.Count()-1 then return ids[index+1]
    order=["tabs","days","sports","edit","games","footer"]
    at=0
    for i=0 to order.Count()-1
        if order[i]=zone then at=i
    end for
    if key="up" and zone="footer" and m.gridRows.Count()>0 then return m.gridRows[m.gridRows.Count()-1][0]
    if key="up" and at>0
        at--
        while at>0 and m.zones[order[at]].Count()=0
            at--
        end while
        return Sp_First(order[at])
    end if
    if key="down" and at<order.Count()-1
        at++
        while at<order.Count()-1 and m.zones[order[at]].Count()=0
            at++
        end while
        return Sp_First(order[at])
    end if
    return m.current
end function

function onKeyEvent(key as string,press as boolean) as boolean
    if key="OK" and not press and m.pendingOK<>""
        id=m.pendingOK : held=m.heldOK
        m.pendingOK="" : m.holdTimer.control="stop"
        if not held then m.top.chosen=id
        return true
    end if
    if not press then return false
    if key<>"OK" and m.pendingOK<>"" then m.pendingOK="" : m.holdTimer.control="stop"
    if key="back"
        if m.current<>"events" then m.current="events" : paint() else m.top.navRequested=true
        return true
    end if
    if key="options" then m.top.closed=true : return true
    if key="OK"
        if m.cfg.ready<>true and m.current<>"close" and m.current<>"my" then return true
        if Left(m.current,6)="event:"
            if m.pendingOK="" then m.pendingOK=m.current : m.heldOK=false : m.holdTimer.control="start"
            return true
        end if
        m.top.chosen=m.current
        return true
    end if
    if key="up" or key="down" or key="left" or key="right"
        nextId=Sp_Move(key)
        if nextId="@nav" then m.top.navRequested=true else m.current=nextId : paint()
        return true
    end if
    return false
end function

sub onHoldOK()
    if m.pendingOK="" or not m.top.visible or not m.top.isInFocusChain() then return
    m.heldOK=true
    m.top.watchRequested=m.pendingOK
end sub

sub onSportsVisible()
    if not m.top.visible
        m.pendingOK="" : m.holdTimer.control="stop"
        m.clockTimer.control="stop"
        m.pollTimer.control="stop"
    else
        m.clockTimer.control="start"
        m.pollTimer.control="start"
    end if
end sub

sub onPollTick()
    if m.top.visible and m.top.isInFocusChain() then m.top.refreshRequested=true
end sub

sub onClockTick()
    if not m.top.visible then return
    date=CreateObject("roDateTime") : date.ToLocalTime()
    m.top.findNode("clock").text=Cal_Clock(date,false)
end sub
