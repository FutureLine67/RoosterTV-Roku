' Compact Android Calendar seen positions; opaque content IDs remain case-sensitive.
function CalSeen_Empty() as object
    state={} : state.SetModeCaseSensitive()
    return state
end function

function CalSeen_Compare(a as object,b as object) as integer
    if a.season<>b.season then return a.season-b.season
    return a.episode-b.episode
end function

sub CalSeen_Note(state as object,row as object,done as boolean)
    id=Cal_String(row.content_id)
    if id="" then id=Cal_String(row.metaId)
    if id="" then id=Cal_String(row.contentId)
    kind=Cal_String(row.content_type)
    if kind="" then kind=Cal_String(row.kind)
    if kind="" then kind=Cal_String(row.contentType)
    season=Cal_Integer(row.season,-1) : episode=Cal_Integer(row.episode,-1)
    if row.ep<>invalid then episode=Cal_Integer(row.ep,-1)
    if kind<>"movie" and season>=0 and episode>=0 then kind="series"
    if id="" or (kind<>"movie" and kind<>"series") then return
    if kind="series" and (season<0 or episode<0) then return
    if kind="movie" then season=0 : episode=0
    key=kind+"|"+id : seen=state[key]
    if seen=invalid then seen={furthest:invalid,marks:CalSeen_Empty()}
    position={season:season,episode:episode}
    if kind="series"
        if seen.furthest=invalid then seen.furthest=position else if CalSeen_Compare(position,seen.furthest)>0 then seen.furthest=position
    end if
    if done then seen.marks[season.ToStr()+":"+episode.ToStr()]=true
    state[key]=seen
end sub

function CalSeen_Decimal(value as dynamic) as double
    decimal#=0
    if value=invalid then return decimal#
    if GetInterface(value,"ifString")<>invalid
        decimal#=Val(value)
    else if GetInterface(value,"ifInt")<>invalid or GetInterface(value,"ifLongInt")<>invalid or GetInterface(value,"ifFloat")<>invalid or GetInterface(value,"ifDouble")<>invalid
        decimal#=value
    end if
    return decimal#
end function

function CalSeen_Completed(row as object) as boolean
    source=Cal_String(row.source)
    if source="simkl_playback" or source="mdblist_playback" or row.isProviderPlaybackPosition=true then return false
    threshold=0.9# : override=CalSeen_Decimal(row.completionThresholdOverride)
    if Left(source,7)="mdblist" and source<>"mdblist_local" then threshold=0.8#
    if override>0 and override<=1 then threshold=override
    percent=row.progress_percent
    if percent=invalid then percent=row.progressPercent
    if percent<>invalid then return CalSeen_Decimal(percent)/100#>=threshold
    position=row.position_ms : duration=row.duration_ms
    if position=invalid then position=row.positionMs
    if duration=invalid then duration=row.durationMs
    if position=invalid then position=row.position
    if duration=invalid then duration=row.duration
    total=CalSeen_Decimal(duration)
    if total<=0 then return false
    return CalSeen_Decimal(position)/total>=threshold
end function

function CalSeen_Local(progress as object,watched as object) as object
    state=CalSeen_Empty()
    for each row in progress
        CalSeen_Note(state,row,CalSeen_Completed(row))
    end for
    for each key in watched
        row=watched[key] : id=key : season=-1 : episode=-1
        if Cal_String(row.k)<>"movie"
            parts=key.Split(":")
            if parts.Count()>=3
                season=parts[parts.Count()-2].ToInt() : episode=parts[parts.Count()-1].ToInt()
                parts.Pop() : parts.Pop() : id=parts.Join(":")
            end if
        end if
        CalSeen_Note(state,{content_id:id,content_type:row.k,season:season,episode:episode},true)
    end for
    return state
end function

function CalSeen_Private(row as object,state as dynamic,hideSpoilers as boolean) as object
    copy={}
    for each key in row
        copy[key]=row[key]
    end for
    copy.watched=false : copy.spoiler=false
    kind=Cal_String(row.type)
    if kind<>"episode" and kind<>"movie" then return copy
    id=Cal_String(row.content)
    if id="" then id=Cal_String(row.id)
    key="series|"+id : position={season:Cal_Integer(row.season,0),episode:Cal_Integer(row.episode,0)}
    if kind="movie" then key="movie|"+id : position={season:0,episode:0}
    seen=invalid
    if type(state)="roAssociativeArray" then seen=state[key]
    if type(seen)="roAssociativeArray"
        copy.watched=seen.marks.DoesExist(position.season.ToStr()+":"+position.episode.ToStr())
        furthest=seen.furthest
        if type(furthest)="roAssociativeArray"
            if CalSeen_Compare(position,furthest)<0 then copy.watched=true
            isNext=(position.season=furthest.season and position.episode=furthest.episode+1) or (position.season=furthest.season+1 and position.episode=1)
            copy.spoiler=kind="episode" and hideSpoilers and not copy.watched and CalSeen_Compare(position,furthest)>0 and not isNext
        end if
    else if state=invalid and kind="episode"
        copy.spoiler=hideSpoilers
    end if
    if copy.spoiler
        copy.episodeTitle="" : copy.summary="" : copy.background=Cal_String(row.seriesArtwork)
        if copy.background="" then copy.background=Cal_String(row.poster)
    end if
    return copy
end function

