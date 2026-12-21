sub init()
    m.fonts={}
    m.pendingOK=false : m.skipHold=false : m.followingRows=[] : m.followingPaint=false
    m.holdTimer=CreateObject("roSGNode","Timer")
    m.holdTimer.duration=0.55 : m.holdTimer.observeField("fire","Cal_OnHold") : m.top.appendChild(m.holdTimer)
    m.toolbar=m.top.findNode("toolbar") : m.filters=m.top.findNode("filters")
    m.grid=m.top.findNode("grid") : m.agenda=m.top.findNode("agenda")
    m.status=m.top.findNode("status") : m.month=m.top.findNode("month")
    m.agendaTitle=m.top.findNode("agendaTitle") : m.agendaCount=m.top.findNode("agendaCount")
    m.weekdays=m.top.findNode("weekdays") : m.cardsHost=m.top.findNode("cards")
    m.buttons=[] : m.kindButtons=[] : m.cells=[] : m.rows=[] : m.cards=[] : m.dayLabels=[] : m.weekdayLabels=[]
    m.top.findNode("heading").font=Cal_Font(52,true)
    m.top.findNode("heroEpisode").font=Cal_Font(30,true)
    m.top.findNode("heroMeta").font=Cal_Font(26,false)
    m.top.findNode("heroSummary").font=Cal_Font(26,false)
    m.status.font=Cal_Font(20,false)
    m.agendaCount.font=Cal_Font(22,false)
    m.top.findNode("attribution").font=Cal_Font(18,false)
    labels=["Upcoming","Recently aired","Airing today","Following","Agenda","Week","Month","Refresh"]
    labels[7]="↻"
    positions=[0,196,450,674,1178,1322,1438,1564]
    widths=[168,234,204,180,128,100,100,60]
    for i=0 to 7
        slot=Cal_Slot(m.toolbar,positions[i],0,widths[i],52,24)
        slot.label.text=labels[i] : m.buttons.Push(slot)
    end for
    labels=["All","Shows","Movies","Sports","On my TV","Previous","Today","Next","Options"]
    positions=[0,84,212,346,472,900,1058,1216,1410]
    widths=[72,116,122,114,150,146,146,146,180]
    for i=0 to 8
        slot=Cal_Slot(m.filters,positions[i],0,widths[i],44,22)
        slot.label.text=labels[i] : m.kindButtons.Push(slot)
    end for
    labels=["SUN","MON","TUE","WED","THU","FRI","SAT"]
    for i=0 to 6
        slot=Cal_Slot(m.weekdays,i*124,0,118,32,20)
        slot.bg.visible=false : slot.label.text=labels[i]
        m.weekdayLabels.Push(slot)
        label=Cal_Slot(m.cardsHost,i*228,0,218,36,20)
        label.bg.visible=false : m.dayLabels.Push(label)
    end for
    for i=0 to 41
        m.cells.Push(Cal_Slot(m.grid,(i mod 7)*124,Fix(i/7)*56,118,50,24))
    end for
    for i=0 to 5
        slot=Cal_Slot(m.agenda,0,i*58,660,52,22)
        slot.label.horizAlign="left" : slot.label.translation=[12,0] : slot.label.width=636
        m.rows.Push(slot)
    end for
    for i=0 to 13
        group=CreateObject("roSGNode","Group")
        ring=CreateObject("roSGNode","Poster") : ring.uri="pkg:/images/focus_ring.9.png" : ring.translation=[-3,-3]
        group.appendChild(ring)
        bg=CreateObject("roSGNode","Poster") : bg.uri="pkg:/images/card.9.png" : bg.blendColor="0x101014FF" : group.appendChild(bg)
        poster=CreateObject("roSGNode","Poster") : poster.loadDisplayMode="scaleToZoom" : group.appendChild(poster)
        title=CreateObject("roSGNode","Label") : title.font=Cal_Font(26,true) : title.numLines=1
        group.appendChild(title)
        subtitle=CreateObject("roSGNode","Label") : subtitle.font=Cal_Font(24,true) : subtitle.color="0xFFFFFFFF"
        group.appendChild(subtitle)
        badge=CreateObject("roSGNode","Label") : badge.font=Cal_Font(20,true) : badge.translation=[12,8]
        group.appendChild(badge)
        m.cardsHost.appendChild(group)
        m.cards.Push({group:group,ring:ring,bg:bg,poster:poster,title:title,subtitle:subtitle,badge:badge})
    end for
    m.months=["January","February","March","April","May","June","July","August","September","October","November","December"]
    m.top.observeField("visible","paint")
    resetCalendar()
end sub

function Cal_Font(size as integer,bold as boolean) as object
    face="Regular"
    if bold then face="Bold"
    key=face+size.ToStr()
    if not m.fonts.DoesExist(key)
        font=CreateObject("roSGNode","Font")
        font.uri="pkg:/assets/fonts/RoosterTVSports-"+face+".ttf" : font.size=size
        m.fonts[key]=font
    end if
    return m.fonts[key]
end function

function Cal_Slot(parent as object,x as integer,y as integer,width as integer,height as integer,size as integer) as object
    group=CreateObject("roSGNode","Group") : group.translation=[x,y]
    bg=CreateObject("roSGNode","Poster") : bg.width=width : bg.height=height : bg.uri="pkg:/images/sports-pill.9.png" : bg.blendColor="0x222228FF"
    group.appendChild(bg)
    label=CreateObject("roSGNode","Label") : label.width=width : label.height=height
    label.horizAlign="center" : label.vertAlign="center" : label.font=Cal_Font(size,true)
    group.appendChild(label) : parent.appendChild(group)
    return {group:group,bg:bg,label:label}
end function

sub resetCalendar()
    if m.cells=invalid then return
    dt=CreateObject("roDateTime") : dt.ToLocalTime()
    m.year=dt.GetYear() : m.monthNumber=dt.GetMonth()
    m.selected=Cal_Key(m.year,m.monthNumber,dt.GetDayOfMonth()) : m.today=m.selected
    m.mode="agenda" : m.tab="upcoming" : m.top.tab="upcoming" : m.kind="all"
    m.zone="toolbar" : m.button=0 : m.kindButton=0 : m.cell=0
    m.entry=0 : m.first=0 : m.entries=[] : m.days={} : m.indices=[]
    m.weekStart=Cal_Civil(m.year,m.monthNumber,dt.GetDayOfMonth()-dt.GetDayOfWeek())
    m.weekDay=0 : m.weekEntry=0 : m.weekDays=[]
    rebuildMonth()
end sub

sub onEntries()
    if m.cells=invalid then return
    retained=""
    if m.loadedTab=m.tab and m.entry<m.visibleIndices.Count() and m.tab<>"following" and m.mode<>"week"
        index=m.visibleIndices[m.entry]
        if index<m.entries.Count() then retained=Cal_Identity(m.entries[index])
    end if
    if m.top.restoreIdentity<>"" and m.tab<>"following" and m.mode<>"week" then retained=m.top.restoreIdentity
    raw=m.top.entries
    if m.tab="airing" then raw=m.top.daily
    m.entries=[]
    if type(raw)="roArray"
        for each row in raw
            m.entries.Push(CalSeen_Private(row,m.top.seen,m.top.hideSpoilers))
        end for
    end if
    m.loadedTab=m.tab
    if type(m.entries)<>"roArray" then m.entries=[]
    updateAgenda()
    if retained<>""
        for i=0 to m.visibleIndices.Count()-1
            if Cal_Identity(m.entries[m.visibleIndices[i]])=retained
                m.entry=i
                if m.top.restoreIdentity=retained then m.top.restoreIdentity=""
                exit for
            end if
        end for
    end if
    paint()
end sub

sub onDaily()
    if m.tab="airing" then onEntries()
end sub

function Cal_Identity(row as object) as string
    id=Cal_String(row.id)
    if id="" then id=Cal_String(row.title)+"|"+Cal_String(row.key)+"|"+Cal_Number(row.time)
    return id
end function

sub rebuildMonth()
    m.dates=Cal_Grid(m.year,m.monthNumber)
    for i=0 to 41
        if m.dates[i].key=m.selected then m.cell=i
    end for
    updateAgenda()
end sub

sub updateAgenda()
    retainedFollow=""
    if m.followingPaint and m.tab="following" and m.entry<m.indices.Count()
        oldIndex=m.indices[m.entry]
        if oldIndex<m.followingRows.Count() then retainedFollow=Cal_String(m.followingRows[oldIndex].id)
    end if
    if m.tab="following" and m.top.restoreIdentity<>"" then retainedFollow=m.top.restoreIdentity
    m.indices=[] : m.days={}
    dt=CreateObject("roDateTime") : now=dt.AsSeconds()
    m.today=Cal_LocalDay(now)
    recent=Cal_OffsetDate(now,-14).key : future=Cal_OffsetDate(now,130).key
    if m.tab="following"
        follows=m.top.following
        if type(follows)="roArray"
            for i=0 to follows.Count()-1
                row=follows[i]
                if m.kind="all" or (m.kind="shows" and row.type="series") or (m.kind="movies" and row.type="movie") then m.indices.Push(i)
            end for
        end if
    else
        for i=0 to m.entries.Count()-1
            row=m.entries[i] : category="shows"
            if row.type="game" then category="sports"
            if row.type="airing" or row.type="movie" or row.type=invalid then category="movies"
            matched=m.kind="all" or m.kind=category
            if m.kind="on-tv" then matched=Cal_String(row.key)<>"" or Cal_String(row.calendarChannel)<>""
            if matched
                day="" : stamp=Cal_Integer(row.time,0)
                if stamp>0 then day=Cal_LocalDay(stamp)
                accept=(m.tab="upcoming" and (stamp=0 or (day>=m.today and day<=future))) or (m.tab="recent" and stamp>0 and day>=recent and stamp<=now) or (m.tab="airing" and day=m.today)
                if m.tab="recent" and m.top.hideWatched and row.watched=true then accept=false
                if accept
                    m.indices.Push(i)
                    if not m.days.DoesExist(day) then m.days[day]=[]
                    m.days[day].Push(i)
                end if
            end if
        end for
        if m.tab="recent" then m.indices.Reverse()
    end if
    m.entry=0 : m.first=0 : m.weekEntry=0
    if m.tab="following"
        m.followingRows=m.top.following
        for i=0 to m.indices.Count()-1
            if Cal_String(m.followingRows[m.indices[i]].id)=retainedFollow
                m.entry=i
                if m.top.restoreIdentity=retainedFollow then m.top.restoreIdentity=""
                exit for
            end if
        end for
    end if
    m.followingPaint=m.tab="following"
    m.agendaFirst=0 : m.agendaRows=[] : m.agendaRowFor=[]
    for position=0 to m.indices.Count()-1
        row=Cal_DisplayRow(m.indices[position]) : day="following"
        if m.tab<>"following"
            day="planned"
            if Cal_Integer(row.time,0)>0 then day=Cal_LocalDay(row.time)
        end if
        last=m.agendaRows.Count()-1
        if last<0
            m.agendaRows.Push({day:day,positions:[]})
        else if m.agendaRows[last].day<>day or m.agendaRows[last].positions.Count()=3
            m.agendaRows.Push({day:day,positions:[]})
        end if
        last=m.agendaRows.Count()-1
        m.agendaRows[last].positions.Push(position) : m.agendaRowFor.Push(last)
    end for
    paint()
end sub

function Cal_DisplayRow(index as integer) as object
    if m.tab="following"
        row=m.top.following[index]
        kind=Cal_String(row.type)
        if kind="game" then kind="team"
        return {id:row.id,content:row.id,type:kind,title:row.name,name:row.name,poster:row.poster,background:row.background,channel:row.reason,time:0}
    end if
    return m.entries[index]
end function

sub Cal_FillCard(slot as object,row as object,x as integer,y as integer,width as integer,height as integer,focused as boolean)
    slot.group.visible=true : slot.group.translation=[x,y]
    slot.ring.width=width+6 : slot.ring.height=height+6 : slot.ring.visible=focused
    slot.bg.width=width : slot.bg.height=height
    slot.poster.width=width : slot.poster.height=height
    uri=Cal_String(row.background)
    if uri="" then uri=Cal_String(row.poster)
    if slot.poster.uri<>uri then slot.poster.uri=uri
    title=Cal_String(row.name)
    if title="" then title=Cal_String(row.title)
    slot.title.text=title : slot.title.translation=[12,height-42] : slot.title.width=width-24 : slot.title.height=38
    slot.subtitle.text=Cal_String(row.channel) : slot.subtitle.translation=[0,height+10] : slot.subtitle.width=width : slot.subtitle.height=34
    if row.type="episode"
        slot.subtitle.text="S"+Cal_Number(row.season)+" · E"+Cal_Number(row.episode)
        if Cal_String(row.episodeTitle)<>"" then slot.subtitle.text+=" · "+row.episodeTitle
    end if
    slot.title.font=Cal_Font(26,true) : slot.subtitle.font=Cal_Font(24,true)
    slot.badge.text="On TV"
    if row.streaming=true then slot.badge.text="Streaming"
    if m.tab="following" then slot.badge.text="Following"
    slot.badge.width=width-24 : slot.badge.height=30
    if width<300 then slot.title.font=Cal_Font(20,true) : slot.subtitle.font=Cal_Font(17,false) : slot.badge.font=Cal_Font(16,true)
    if width>=300 then slot.badge.font=Cal_Font(20,true)
    slot.title.visible=true
    if type(slot.sportGroups)="roArray"
        for each group in slot.sportGroups
            group.visible=false
        end for
        for each logo in slot.sportLogos
            logo.uri=""
        end for
    end if
    if row.type="game" then Cal_FillSports(slot,row.game,width,height)
    if focused then Cal_Hero(row)
end sub

sub Cal_FillSports(slot as object,game as object,width as integer,height as integer)
    if type(slot.sportGroups)<>"roArray"
        slot.sportGroups=[] : slot.sportLogos=[] : slot.sportNames=[] : slot.sportScores=[] : slot.sportBands=[]
        for i=0 to 1
            group=CreateObject("roSGNode","Group") : slot.group.appendChild(group)
            band=CreateObject("roSGNode","Rectangle") : group.appendChild(band)
            logo=CreateObject("roSGNode","Poster") : logo.loadDisplayMode="scaleToFit" : group.appendChild(logo)
            name=CreateObject("roSGNode","Label") : name.vertAlign="center" : group.appendChild(name)
            score=CreateObject("roSGNode","Label") : score.vertAlign="center" : score.horizAlign="right" : group.appendChild(score)
            slot.sportGroups.Push(group) : slot.sportBands.Push(band) : slot.sportLogos.Push(logo) : slot.sportNames.Push(name) : slot.sportScores.Push(score)
        end for
    end if
    slot.poster.uri="" : slot.title.visible=false
    slot.badge.text=Cal_String(game.leagueShort)
    teams=[game.away,game.home]
    if game.homeFirst=true then teams=[game.home,game.away]
    rowHeight=Fix(height*0.41) : top=height-rowHeight*2 : size=52 : font=26
    if width<300 then size=26 : font=17
    for i=0 to 1
        team=teams[i] : group=slot.sportGroups[i]
        group.visible=true : group.translation=[3,top+i*rowHeight]
        band=slot.sportBands[i] : band.width=width-6 : band.height=rowHeight-2 : band.color="0x242630FF"
        color=Cal_String(team.color).Replace("#","")
        if CreateObject("roRegex","^[a-f0-9]{6}$","i").IsMatch(color) then band.color="0x"+color+"FF"
        logo=slot.sportLogos[i] : logo.translation=[12,Fix((rowHeight-size)/2)] : logo.width=size : logo.height=size
        logo.loadWidth=size*2 : logo.loadHeight=size*2 : logo.uri=Cal_String(team.logo)
        name=slot.sportNames[i] : name.translation=[size+24,0] : name.width=width-size-88 : name.height=rowHeight : name.font=Cal_Font(font,true) : name.text=Cal_String(team.n)
        score=slot.sportScores[i] : score.translation=[width-60,0] : score.width=40 : score.height=rowHeight : score.font=Cal_Font(font,true) : score.text=""
        if not m.top.hideScores and game.state<>"pre" then score.text=Cal_String(team.score)
    end for
    dt=CreateObject("roDateTime") : dt.FromISO8601String(game.start) : dt.ToLocalTime()
    slot.subtitle.text=Cal_Clock(dt,false)
    if game.state="in" then slot.subtitle.text+=" · LIVE"
    if game.state="post" then slot.subtitle.text+=" · Final"
end sub

sub Cal_Hero(row as object)
    m.menuTarget=Cal_MenuTarget(row) : m.menuIdentity=Cal_Identity(row)
    name=Cal_String(row.name)
    if name="" then name=Cal_String(row.title)
    m.top.findNode("heading").text=UCase(name)
    episode=Cal_String(row.channel)
    if row.type="episode"
        episode="S"+Cal_Number(row.season)+" · E"+Cal_Number(row.episode)
        if row.spoiler=true then episode+=" · title hidden: you're not there yet" else if Cal_String(row.episodeTitle)<>"" then episode+=" · "+row.episodeTitle
    end if
    m.top.findNode("heroEpisode").text=episode
    meta=Cal_String(row.channel)
    if Cal_Integer(row.time,0)>0 then meta=Cal_LocalDay(row.time)+"  ·  "+meta
    if Cal_Integer(row.runtime,0)>0 then meta+="  ·  "+Cal_Number(row.runtime)+" min"
    m.top.findNode("heroMeta").text=meta
    m.top.findNode("heroSummary").text=Cal_String(row.summary)
    uri=Cal_String(row.background)
    if m.top.findNode("heroArt").uri<>uri then m.top.findNode("heroArt").uri=uri
end sub

sub paint()
    if m.cells=invalid or m.dates=invalid then return
    if (m.mode="agenda" or m.tab="following") and m.kindButton>4 and m.kindButton<>8 then m.kindButton=0
    m.status.text=m.top.status
    for i=0 to 7
        selected=(i=0 and m.tab="upcoming") or (i=1 and m.tab="recent") or (i=2 and m.tab="airing") or (i=3 and m.tab="following") or (i=4 and m.mode="agenda") or (i=5 and m.mode="week") or (i=6 and m.mode="month")
        Cal_PaintButton(m.buttons[i],selected,m.zone="toolbar" and m.button=i)
        kind=["all","shows","movies","sports","on-tv"]
        selected=false
        if i<5 then selected=m.kind=kind[i]
        Cal_PaintButton(m.kindButtons[i],selected,m.zone="filters" and m.kindButton=i)
        m.kindButtons[i].group.visible=i<5 or (m.mode<>"agenda" and m.tab<>"following")
    end for
    Cal_PaintButton(m.kindButtons[8],false,m.zone="filters" and m.kindButton=8)
    monthMode=m.mode="month" and m.tab<>"following"
    m.grid.visible=monthMode : m.weekdays.visible=monthMode : m.month.visible=monthMode
    for each slot in m.weekdayLabels
        slot.label.visible=monthMode
    end for
    m.agenda.visible=monthMode : m.agendaTitle.visible=monthMode
    m.month.text=m.months[m.monthNumber-1]+" "+m.year.ToStr()
    for i=0 to 41
        date=m.dates[i] : text=date.day.ToStr()
        if m.days.DoesExist(date.key) then text+=" ·"+m.days[date.key].Count().ToStr()
        m.cells[i].label.text=text
        Cal_PaintButton(m.cells[i],date.key=m.selected,m.zone="grid" and m.cell=i)
        if date.month<>m.monthNumber then m.cells[i].label.color="0x888892FF"
    end for
    for each slot in m.cards
        slot.group.visible=false
    end for
    for each label in m.dayLabels
        label.group.visible=false
    end for
    m.visibleIndices=m.indices
    if monthMode
        m.visibleIndices=[]
        if m.days.DoesExist(m.selected) then m.visibleIndices=m.days[m.selected]
        if m.entry>=m.visibleIndices.Count() then m.entry=0
        if m.entry<m.first then m.first=m.entry
        if m.entry>m.first+5 then m.first=m.entry-5
        m.agendaTitle.text=m.selected
        for i=0 to 5
            at=m.first+i : slot=m.rows[i] : slot.group.visible=at<m.visibleIndices.Count()
            if slot.group.visible
                row=m.entries[m.visibleIndices[at]]
                slot.label.text=Cal_String(row.title)
                Cal_PaintButton(slot,false,m.zone="agenda" and m.entry=at)
                if m.zone="agenda" and m.entry=at then Cal_Hero(row)
            end if
        end for
    else if m.mode="week" and m.tab<>"following"
        m.weekDays=[]
        for day=0 to 6
            date=Cal_Civil(m.weekStart.year,m.weekStart.month,m.weekStart.day+day)
            indices=[]
            if m.days.DoesExist(date.key) then indices=m.days[date.key]
            m.weekDays.Push(indices)
            if m.top.restoreIdentity<>""
                for restoreIndex=0 to indices.Count()-1
                    if Cal_Identity(m.entries[indices[restoreIndex]])=m.top.restoreIdentity
                        m.weekDay=day : m.weekEntry=restoreIndex : m.top.restoreIdentity=""
                        exit for
                    end if
                end for
            end if
            label=m.dayLabels[day] : label.group.visible=true : label.label.text=date.key
            first=0
            if day=m.weekDay and m.weekEntry>1 then first=m.weekEntry-1
            for item=0 to 1
                if first+item<indices.Count()
                    Cal_FillCard(m.cards[day*2+item],m.entries[indices[first+item]],day*228,50+item*190,212,112,m.zone="week" and m.weekDay=day and m.weekEntry=first+item)
                end if
            end for
        end for
    else
        if m.entry<m.agendaRowFor.Count()
            rowPosition=m.agendaRowFor[m.entry]
            if rowPosition<m.agendaFirst then m.agendaFirst=rowPosition
            ' Only one complete artwork row fits below the Calendar toolbar.
            ' Keep the focused row at the top; the next row is a scroll preview.
            if rowPosition>m.agendaFirst then m.agendaFirst=rowPosition
        end if
        if m.agendaFirst<m.agendaRows.Count() then m.first=m.agendaRows[m.agendaFirst].positions[0]
        for i=0 to 5
            rowPosition=m.agendaFirst+Fix(i/3) : column=i mod 3
            at=-1
            if rowPosition<m.agendaRows.Count()
                if column<m.agendaRows[rowPosition].positions.Count() then at=m.agendaRows[rowPosition].positions[column]
            end if
            if at>=0 and at<m.indices.Count()
                row=Cal_DisplayRow(m.indices[at])
                Cal_FillCard(m.cards[i],row,120+(i mod 3)*448,Fix(i/3)*320,414,234,m.zone="agenda" and m.entry=at)
            end if
        end for
    end if
    if m.indices.Count()>0 and m.zone<>"agenda" and m.zone<>"week" then Cal_Hero(Cal_DisplayRow(m.indices[0]))
    m.agendaCount.text=m.indices.Count().ToStr()+" entries"
    if m.indices.Count()=0 then m.agendaCount.text="No calendar entries for this filter."
    if m.mode="agenda" and m.tab<>"following" and m.first<m.indices.Count()
        row=m.entries[m.indices[m.first]]
        m.top.findNode("dateBadge").text="PLANNED"
        if Cal_Integer(row.time,0)>0
            dt=CreateObject("roDateTime") : dt.FromSeconds(row.time) : dt.ToLocalTime()
            m.top.findNode("dateBadge").text=UCase(Left(dt.GetWeekday(),3))+Chr(10)+dt.GetDayOfMonth().ToStr()+Chr(10)+UCase(Left(m.months[dt.GetMonth()-1],3))
        end if
    end if
    m.top.findNode("dateBadge").visible=m.mode="agenda" and m.tab<>"following"
    m.top.findNode("secondDateBadge").visible=false
    if m.mode="agenda" and m.tab<>"following" and m.agendaFirst+1<m.agendaRows.Count()
        index=m.agendaRows[m.agendaFirst+1].positions[0]
        row=m.entries[m.indices[index]]
        m.top.findNode("secondDateBadge").text="PLANNED"
        if Cal_Integer(row.time,0)>0
            dt=CreateObject("roDateTime") : dt.FromSeconds(row.time) : dt.ToLocalTime()
            m.top.findNode("secondDateBadge").text=UCase(Left(dt.GetWeekday(),3))+Chr(10)+dt.GetDayOfMonth().ToStr()+Chr(10)+UCase(Left(m.months[dt.GetMonth()-1],3))
        end if
        m.top.findNode("secondDateBadge").visible=true
    end if
end sub

sub Cal_PaintButton(slot as object,selected as boolean,focused as boolean)
    slot.bg.blendColor="0x222228FF" : slot.label.color="0xFFFFFFFF"
    if selected then slot.bg.blendColor="0xD4D4DCFF" : slot.label.color="0x151519FF"
    if focused then slot.bg.blendColor="0xFFFFFFFF" : slot.label.color="0x151519FF"
end sub

sub Cal_MovePeriod(stepBy as integer)
    if m.mode="week"
        m.weekStart=Cal_Civil(m.weekStart.year,m.weekStart.month,m.weekStart.day+stepBy*7)
        m.weekEntry=0
    else
        date=Cal_Civil(m.year,m.monthNumber+stepBy,1)
        m.year=date.year : m.monthNumber=date.month : m.selected=date.key
        rebuildMonth()
    end if
end sub

function onKeyEvent(key as string,press as boolean) as boolean
    if key="OK" and not press and m.pendingOK
        m.holdTimer.control="STOP" : m.pendingOK=false
        row=Cal_SelectedRow()
        if type(row)="roAssociativeArray" and Cal_Identity(row)=m.pendingIdentity
            m.skipHold=true : onKeyEvent("OK",true) : m.skipHold=false
        end if
        return true
    end if
    if not press then return false
    if key="info" or key="options" then Cal_CancelHold() : Cal_OpenOptions() : return true
    if key<>"OK" then Cal_CancelHold() : m.top.restoreIdentity=""
    if key="OK" and not m.skipHold
        row=Cal_SelectedRow()
        if type(row)="roAssociativeArray"
            target=Cal_MenuTarget(row)
            if Cal_String(target.id)<>""
                if not m.pendingOK
                    m.pendingOK=true : m.pendingIdentity=Cal_Identity(row) : m.holdTarget=target
                    m.holdTimer.control="START"
                end if
                return true
            end if
        end if
    end if
    if key="back" then m.top.closed=true : return true
    if m.zone="toolbar"
        if key="left" and m.button>0 then m.button--
        if key="right" and m.button<7 then m.button++
        if key="down" then m.zone="filters"
        if key="OK"
            if m.button<4
                m.tab=["upcoming","recent","airing","following"][m.button]
                m.top.tab=m.tab
                onEntries()
            else if m.button<7
                m.mode=["agenda","week","month"][m.button-4] : m.entry=0 : m.first=0
            else
                m.top.refreshRequested=true
            end if
        end if
    else if m.zone="filters"
        periods=m.mode<>"agenda" and m.tab<>"following"
        if key="left" and m.kindButton>0
            m.kindButton--
            if not periods and m.kindButton=7 then m.kindButton=4
        end if
        if key="right" and m.kindButton<8
            m.kindButton++
            if not periods and m.kindButton=5 then m.kindButton=8
        end if
        if key="up" then m.zone="toolbar"
        if key="down"
            m.zone="agenda"
            if m.tab<>"following" and m.mode="month" then m.zone="grid"
            if m.tab<>"following" and m.mode="week" then m.zone="week"
        end if
        if key="OK"
            if m.kindButton<5
                m.kind=["all","shows","movies","sports","on-tv"][m.kindButton] : updateAgenda()
            else if m.kindButton=8
                Cal_OpenOptions()
            else if m.kindButton=5
                Cal_MovePeriod(-1)
            else if m.kindButton=7
                Cal_MovePeriod(1)
            else
                dt=CreateObject("roDateTime") : dt.ToLocalTime()
                m.year=dt.GetYear() : m.monthNumber=dt.GetMonth()
                m.selected=Cal_Key(m.year,m.monthNumber,dt.GetDayOfMonth())
                m.weekStart=Cal_Civil(m.year,m.monthNumber,dt.GetDayOfMonth()-dt.GetDayOfWeek())
                rebuildMonth()
            end if
        end if
    else if m.zone="grid"
        nextCell=m.cell
        if key="left" then nextCell--
        if key="right" then nextCell++
        if key="up" then nextCell-=7
        if key="down" then nextCell+=7
        if key="right" and m.cell mod 7=6 then m.zone="agenda" : nextCell=m.cell
        if nextCell<0 then m.zone="filters" : nextCell=m.cell
        if nextCell>41 then m.zone="agenda" : nextCell=m.cell
        if nextCell<>m.cell then m.cell=nextCell : m.selected=m.dates[m.cell].key : m.entry=0 : m.first=0
        if key="OK" then m.zone="agenda"
    else if m.zone="week"
        if key="left" and m.weekDay>0 then m.weekDay-- : m.weekEntry=0
        if key="right" and m.weekDay<6 then m.weekDay++ : m.weekEntry=0
        if key="up"
            if m.weekEntry=0 then m.zone="filters" else m.weekEntry--
        end if
        if key="down" and m.weekEntry<m.weekDays[m.weekDay].Count()-1 then m.weekEntry++
        if key="OK" and m.weekDays[m.weekDay].Count()>0 then m.top.eventIndex=m.weekDays[m.weekDay][m.weekEntry]
    else
        count=m.indices.Count()
        if m.mode="month" and m.tab<>"following"
            count=m.visibleIndices.Count()
            if key="left" then m.zone="grid"
            if key="up"
                if m.entry=0 then m.zone="filters" else m.entry--
            end if
            if key="down" and m.entry<count-1 then m.entry++
        else
            if key="left" and m.entry>0 then m.entry--
            if key="right" and m.entry<count-1 then m.entry++
            if (key="up" or key="down") and m.entry<m.agendaRowFor.Count()
                rowPosition=m.agendaRowFor[m.entry] : column=0
                positions=m.agendaRows[rowPosition].positions
                for i=0 to positions.Count()-1
                    if positions[i]=m.entry then column=i
                end for
                if key="up" and rowPosition=0 then m.zone="filters"
                if key="up" then rowPosition-- else rowPosition++
                if rowPosition>=0 and rowPosition<m.agendaRows.Count()
                    positions=m.agendaRows[rowPosition].positions
                    if column>=positions.Count() then column=positions.Count()-1
                    m.entry=positions[column]
                end if
            end if
        end if
        if key="OK" and count>0
            if m.tab="following" then m.top.followingIndex=m.indices[m.entry] else m.top.eventIndex=m.visibleIndices[m.entry]
        end if
    end if
    paint()
    return true
end function

function Cal_MenuTarget(row as object) as object
    kind=Cal_String(row.type) : id=Cal_String(row.content)
    if kind="episode" then kind="series"
    if id="" then id=Cal_String(row.id)
    if kind="airing" then id=Cal_String(row.id)
    if id="" or (kind<>"series" and kind<>"movie" and kind<>"airing") then return {}
    return {id:id,type:kind,name:Cal_String(row.name),poster:Cal_String(row.poster),background:Cal_String(row.background)}
end function

function Cal_SelectedRow() as dynamic
    if m.zone="week"
        if m.weekDay<m.weekDays.Count() and m.weekEntry<m.weekDays[m.weekDay].Count() then return m.entries[m.weekDays[m.weekDay][m.weekEntry]]
    else if m.zone="agenda"
        if m.tab="following"
            if m.entry<m.indices.Count() then return Cal_DisplayRow(m.indices[m.entry])
        else
            if m.entry<m.visibleIndices.Count() then return m.entries[m.visibleIndices[m.entry]]
        end if
    end if
    return invalid
end function

sub Cal_CancelHold()
    m.pendingOK=false
    if m.holdTimer<>invalid then m.holdTimer.control="STOP"
end sub

sub Cal_OnHold()
    if not m.pendingOK or not m.top.visible or not m.top.isInFocusChain() then Cal_CancelHold() : return
    m.pendingOK=false : m.holdTimer.control="STOP"
    m.top.optionsRequest={target:m.holdTarget,identity:m.pendingIdentity}
end sub

sub Cal_OpenOptions()
    target={}
    if type(m.menuTarget)="roAssociativeArray" then target=m.menuTarget
    m.top.optionsRequest={target:target,identity:Cal_String(m.menuIdentity)}
end sub
