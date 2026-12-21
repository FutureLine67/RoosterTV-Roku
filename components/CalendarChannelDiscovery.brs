' Resolve one saved Guide airing in its original source, retaining only names
' that could form its canonical key (including Android duplicate suffixes).
function CalendarChannelDiscovery_New(target as object) as object
    key=Str_Of(target.key) : canonical=Str_Of(target.calendarChannel)
    if Left(key,9)="calendar|" then canonical=Mid(key,10) : key=""
    state={key:key,canonical:canonical,source:"",guide:"",names:LocalDiscovery_Map(),rows:[],hits:[],seen:LocalDiscovery_Map(),resolved:invalid,limited:false,valid:key<>"" or canonical<>""}
    if canonical<>""
        parts=canonical.Split("|")
        if parts.Count()<3 or Len(canonical)>4096 then state.valid=false : return state
        state.source=parts.Shift() : state.guide=parts.Shift() : name=parts.Join("|")
        suffix=CreateObject("roRegex","#[2-9][0-9]*$|#1[0-9]+$","")
        state.suffix=suffix
        for i=0 to 31
            state.names[name]=true
            if not suffix.IsMatch(name) then exit for
            name=suffix.Replace(name,"")
            if i=31 then state.valid=false
        end for
    end if
    return state
end function

function CalendarChannelDiscovery_SourceAllowed(state as object,lst as object) as boolean
    if type(state.calendar)<>"roAssociativeArray" then return true
    target=state.calendar
    if not target.valid then return false
    if target.source<>"" then return target.source=Str_Of(lst.acct) or target.source=Str_Of(lst.id)
    id=Str_Of(lst.id)
    return id<>"" and Left(target.key,Len(id)+1)=id+":"
end function

sub CalendarChannelDiscovery_Keep(state as object,c as object,category as object)
    target=state.calendar
    if target.resolved<>invalid or not target.valid then return
    key=Str_Of(c.k) : name=Iptv_Clean(Str_Of(c.n)) : guide=Iptv_Clean(Str_Of(c.e))
    if target.canonical<>""
        if guide<>target.guide then return
        candidate=target.names.DoesExist(name)
        if not candidate and target.suffix.IsMatch(name) then candidate=target.names.DoesExist(target.suffix.Replace(name,""))
        if not candidate then return
    else if key<>target.key
        return
    end if
    if target.seen.DoesExist(key) then return
    if target.hits.Count()>=150 then target.limited=true : return
    target.seen[key]=true
    target.hits.Push({key:key,name:Left(name,200),category:category})
    target.rows.Push(key+Chr(9)+name+Chr(9)+""+Chr(9)+""+Chr(9)+""+Chr(9)+guide)
    lists=[{id:category.lid,acct:category.acct}]
    resolved=GuideCalendar_Find(target.rows,lists,target.key,target.canonical)
    if resolved.key<>""
        for each hit in target.hits
            if hit.key=resolved.key then target.resolved=hit : return
        end for
    end if
end sub
