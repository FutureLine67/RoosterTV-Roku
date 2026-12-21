' The Guide keeps a fixed pool of category rows beside its channel timeline.
' The existing group picker still serves the full-screen player.
sub GuideRail_Init()
    m.guideQuery=""
    m.rail=m.top.findNode("guideRail")
    m.railSearch=m.top.findNode("railSearch")
    m.railSearchText=m.top.findNode("railSearchText")
    m.railNodes=[] : m.railSel=2 : m.railTop=0
    for i=0 to 7
        g=m.rail.createChild("Group") : g.translation=[0,426+i*80]
        bg=g.createChild("Poster") : bg.uri="pkg:/images/card.9.png" : bg.width=360 : bg.height=72
        ring=g.createChild("Poster") : ring.uri="pkg:/images/focus_ring.9.png" : ring.width=360 : ring.height=72 : ring.blendColor="0xA9A9B8FF"
        title=g.createChild("Label") : title.translation=[20,0] : title.width=258 : title.height=72 : title.vertAlign="center" : title.maxLines=1
        Iptv_SetFont(title,25,false)
        count=g.createChild("Label") : count.translation=[280,0] : count.width=60 : count.height=72 : count.vertAlign="center" : count.horizAlign="right"
        Iptv_SetFont(count,22,false)
        m.railNodes.Push({g:g,bg:bg,ring:ring,title:title,count:count})
    end for
    GuideRail_Render()
end sub

sub GuideRail_Render()
    if m.railNodes=invalid then return
    focused=m.zone="rail"
    m.railSearchText.text="Search"
    if m.guideQuery<>"" then m.railSearchText.text="Search: "+m.guideQuery
    if focused and m.railSel=-1
        m.railSearch.blendColor="0xF2F2F7FF" : m.railSearchText.color="0x111114FF"
    else
        m.railSearch.blendColor="0x1E1E24FF" : m.railSearchText.color="0xE5E5EEFF"
    end if
    selected=m.groupIdx
    if focused then selected=m.railSel
    if selected>=0
        if selected<m.railTop then m.railTop=selected
        if selected>m.railTop+7 then m.railTop=selected-7
    end if
    for r=0 to 7
        node=m.railNodes[r] : idx=m.railTop+r
        node.g.visible=idx<m.groups.Count()
        if node.g.visible
            grp=m.groups[idx] : node.title.text=grp.label
            if ToInt(grp.count,-1)>=0 then node.count.text=grp.count.ToStr() else node.count.text=""
            node.ring.visible=idx=m.groupIdx
            if focused and idx=m.railSel
                node.bg.blendColor="0xF2F2F7FF" : node.title.color="0x111114FF" : node.count.color="0x3A3A44FF"
            else
                node.bg.blendColor="0x1E1E24FF" : node.title.color="0xD6D6E0FF" : node.count.color="0x9A9AAAFF"
            end if
        end if
    end for
end sub

sub GuideRail_Open()
    Live_BuildGroups()
    m.zone="rail" : m.railSel=m.groupIdx
    m.previewTimer.control="stop"
    Live_Render()
end sub

function GuideRail_Key(key as string) as boolean
    if key="up" or key="down"
        if key="up" then m.railSel-- else m.railSel++
        if m.railSel < -1 then m.railSel=-1
        if m.railSel>=m.groups.Count() then m.railSel=m.groups.Count()-1
        Live_Render()
    else if key="rewind" or key="fastforward"
        if key="rewind" then m.railSel-=8 else m.railSel+=8
        if m.railSel < -1 then m.railSel=-1
        if m.railSel>=m.groups.Count() then m.railSel=m.groups.Count()-1
        Live_Render()
    else if key="OK"
        if m.railSel=-1
            m.top.event={action:"guideSearch",query:m.guideQuery,lazy:Bool_Of(m.lazy,false)}
        else
            m.guideQuery=""
            Groups_Pick(m.railSel)
        end if
    else if key="right" or key="back"
        m.zone="grid" : Live_Render()
    else if key="left"
        m.zone="grid" : Live_Render()
        m.top.event={action:"nav"}
    else if key="options" and m.railSel>=0
        grp=m.groups[m.railSel]
        if grp.id="g" then m.top.event={action:"groupOptions",group:grp.label,fav:Bool_Of(grp.star,false),locked:Bool_Of(grp.locked,false),hasPin:Str_Of(m.prefs.pin)<>""}
    end if
    return true
end function

sub GuideRail_Search(query as string)
    m.guideQuery=Left(query.Trim(),200)
    if not Bool_Of(m.lazy,false) then m.groupIdx=Groups_Find("all")
    m.zone="grid"
    Live_ApplyGroup(true)
end sub

function GuideRail_CategoryIndex(categories as object,wanted as dynamic) as integer
    if type(wanted)<>"roAssociativeArray" then return -1
    for index=0 to categories.Count()-1
        category=categories[index]
        if Str_Of(category.lid)=Str_Of(wanted.lid) and Str_Of(category.cat)=Str_Of(wanted.cat) then return index
    end for
    return -1
end function
