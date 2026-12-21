sub init()
    m.cfg={items:[],actions:[]} : m.index=-1 : m.action=0 : m.first=0 : m.fonts={}
    content=m.top.findNode("content")
    m.title=Lc_Label(content,0,0,1668,68,52,true)
    m.area=Lc_Label(content,0,82,1668,44,28,false)
    m.area.color="0xB9B7C3FF"
    m.status=Lc_Label(content,0,226,1668,44,26,false)
    m.status.color="0xB9B7C3FF"
    m.actions=[]
    for i=0 to 2
        group=CreateObject("roSGNode","Group") : group.translation=[i*550,148] : content.appendChild(group)
        bg=Lc_Background(group,530,60)
        label=Lc_Label(group,20,0,490,60,26,true)
        m.actions.Push({group:group,bg:bg,label:label})
    end for
    m.rows=[]
    for i=0 to 4
        group=CreateObject("roSGNode","Group") : m.top.findNode("rows").appendChild(group)
        bg=Lc_Background(group,1668,154)
        tile=CreateObject("roSGNode","Poster") : tile.translation=[20,23] : tile.width=108 : tile.height=108
        tile.uri="pkg:/images/card.9.png" : tile.blendColor="0x131318FF" : group.appendChild(tile)
        number=Lc_Label(group,20,23,108,108,32,true) : number.horizAlign="center" : number.color="0xFFAB54FF"
        logo=CreateObject("roSGNode","Poster") : logo.translation=[28,31] : logo.width=92 : logo.height=92
        logo.loadWidth=184 : logo.loadHeight=184 : logo.loadDisplayMode="scaleToFit" : group.appendChild(logo)
        title=Lc_Label(group,152,32,1180,44,32,true)
        detail=Lc_Label(group,152,86,1180,34,24,false) : detail.color="0xB9B7C3FF"
        action=Lc_Label(group,1350,0,292,154,28,true) : action.horizAlign="right" : action.color="0xFFAB54FF"
        m.rows.Push({group:group,bg:bg,number:number,logo:logo,title:title,detail:detail,action:action})
    end for
    m.top.observeField("focusedChild","paint")
end sub

function Lc_Label(parent as object,x as integer,y as integer,w as integer,h as integer,size as integer,bold as boolean) as object
    label=CreateObject("roSGNode","Label") : label.translation=[x,y] : label.width=w : label.height=h
    label.vertAlign="center" : label.maxLines=1 : label.wrap=false
    face="Regular"
    if bold then face="Bold"
    key=face+size.ToStr()
    if not m.fonts.DoesExist(key)
        font=CreateObject("roSGNode","Font") : font.uri="pkg:/assets/fonts/RoosterTVSports-"+face+".ttf" : font.size=size
        m.fonts[key]=font
    end if
    label.font=m.fonts[key] : parent.appendChild(label)
    return label
end function

function Lc_Background(parent as object,w as integer,h as integer) as object
    bg=CreateObject("roSGNode","Poster") : bg.width=w : bg.height=h
    bg.uri="pkg:/images/card.9.png" : bg.blendColor="0x202127FF" : parent.appendChild(bg)
    ring=CreateObject("roSGNode","Poster") : ring.width=w : ring.height=h
    ring.uri="pkg:/images/sports-edit-focus.9.png" : ring.blendColor="0xFFAB54FF" : ring.visible=false : parent.appendChild(ring)
    return {fill:bg,ring:ring}
end function

sub render()
    prior=m.top.focusId : m.cfg=m.top.config
    m.title.text=m.cfg.title : m.area.text=m.cfg.area : m.status.text=m.cfg.status
    m.index=-1 : m.action=0
    if m.cfg.focus<>"" then prior=m.cfg.focus
    for i=0 to m.cfg.items.Count()-1
        if m.cfg.items[i].id=prior then m.index=i
    end for
    for i=0 to m.cfg.actions.Count()-1
        if m.cfg.actions[i].id=prior then m.action=i
    end for
    if prior="" and m.cfg.items.Count()>0 then m.index=0
    if m.first>m.index and m.index>=0 then m.first=m.index
    if m.index>=m.first+4 then m.first=m.index-3
    paint()
end sub

sub paint()
    focused=m.top.isInFocusChain()
    for i=0 to m.actions.Count()-1
        slot=m.actions[i] : slot.group.visible=i<m.cfg.actions.Count()
        if slot.group.visible
            slot.label.text=m.cfg.actions[i].label
            slot.bg.ring.visible=focused and m.index<0 and m.action=i
            slot.bg.fill.blendColor="0x202127FF"
            if slot.bg.ring.visible then slot.bg.fill.blendColor="0x392A24FF"
        end if
    end for
    for i=0 to m.rows.Count()-1
        slot=m.rows[i] : index=m.first+i : slot.group.translation=[0,i*170]
        slot.group.visible=index<m.cfg.items.Count()
        if slot.group.visible
            row=m.cfg.items[index]
            slot.title.text=row.title : slot.detail.text=row.detail : slot.action.text=row.action : slot.number.text=row.number
            if slot.logo.uri<>row.logo then slot.logo.uri=row.logo
            slot.number.visible=row.logo=""
            slot.bg.ring.visible=focused and m.index=index
            slot.bg.fill.blendColor="0x202127FF"
            if slot.bg.ring.visible then slot.bg.fill.blendColor="0x392A24FF"
        else
            slot.logo.uri=""
        end if
    end for
    if m.index>=0 and m.index<m.cfg.items.Count()
        m.top.focusId=m.cfg.items[m.index].id
    else if m.cfg.actions.Count()>0
        m.top.focusId=m.cfg.actions[m.action].id
    end if
end sub

function onKeyEvent(key as string,press as boolean) as boolean
    if not press then return key="OK"
    if key="back"
        m.top.closed=true
    else if key="left"
        if m.index<0 and m.action>0 then m.action-- else m.top.navRequested=true
    else if key="right"
        if m.index<0 and m.action<m.cfg.actions.Count()-1 then m.action++
    else if key="up"
        if m.index>=0 then m.index--
    else if key="down"
        if m.index<m.cfg.items.Count()-1 then m.index++
    else if key="OK"
        m.top.chosen=m.top.focusId
        return true
    else
        return false
    end if
    if m.index>=0
        if m.index<m.first then m.first=m.index
        if m.index>=m.first+4 then m.first=m.index-3
    end if
    paint()
    return true
end function
