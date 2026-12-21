' Android channel keys use source|guide-id|original-name, with #2/#3 suffixes
' for duplicate keys. The Roku's compact rows keep a separate playback key.
function GuideCalendar_LegacyFind(rows as object,lists as object,canonical as string) as string
    parts=canonical.Split("|")
    if parts.Count()<3 then return ""
    source=parts.Shift() : guide=LCase(parts.Shift()) : name=LCase(parts.Join("|"))
    for each playlist in lists
        if Str_Of(playlist.id)=source or Str_Of(playlist.acct)=source then return ""
    end for
    found=""
    for each line in rows
        fields=line.Split(Chr(9))
        if fields.Count()>=6 and LCase(fields[1])=name
            if guide="" or LCase(fields[5])=guide
                if found<>"" then return ""
                found=fields[0]
            end if
        end if
    end for
    return found
end function

' Resolve a bounded saved list in one lineup pass instead of scanning once for
' every recent channel. Preserve remote order and Android duplicate suffixes.
function GuideCalendar_MapKeys(rows as object,lists as object,keys as object) as object
    wanted={} : guides={} : guideIds={} : found={} : used={} : suffixes={} : ordered=[]
    wanted.SetModeCaseSensitive() : guides.SetModeCaseSensitive() : found.SetModeCaseSensitive()
    used.SetModeCaseSensitive() : suffixes.SetModeCaseSensitive()
    guideIds.SetModeCaseSensitive()
    for each canonical in keys
        if ordered.Count()>=30 then exit for
        if IsStr(canonical)
            parts=canonical.Split("|")
            if parts.Count()>=3
                for each playlist in lists
                    if Str_Of(playlist.id)=parts[0] and Str_Of(playlist.acct)<>"" then parts[0]=Str_Of(playlist.acct) : exit for
                end for
                normalized=parts.Join("|")
                if not wanted.DoesExist(normalized)
                    wanted[normalized]=true : ordered.Push(normalized)
                    guides[parts[0]+"|"+parts[1]]=true
                    guideIds["g:"+parts[1]]=true
                end if
            end if
        end if
    end for
    for each line in rows
        fields=line.Split(Chr(9))
        if fields.Count()>=6 and guideIds.DoesExist("g:"+fields[5])
            source=GuideCalendar_Source(fields[0],lists)
            if source<>"" and guides.DoesExist(source+"|"+fields[5])
                base=source+"|"+fields[5]+"|"+fields[1] : key=base
                if used.DoesExist(key)
                    number=2
                    if suffixes.DoesExist(base) then number=suffixes[base]
                    key=base+"#"+number.ToStr()
                    while used.DoesExist(key)
                        number++ : key=base+"#"+number.ToStr()
                    end while
                    suffixes[base]=number+1
                end if
                used[key]=true
                if wanted.DoesExist(key) then found[key]=fields[0]
            end if
        end if
    end for
    mapped=[]
    for each key in ordered
        if found.DoesExist(key) then mapped.Push(found[key])
    end for
    return mapped
end function

function GuideCalendar_Source(key as string,lists as object) as string
    best="" : source=""
    for each playlist in lists
        id=Str_Of(playlist.id)
        if id<>"" and Len(id)>Len(best) and Left(key,Len(id)+1)=id+":"
            best=id : source=Str_Of(playlist.acct)
            if source="" then source=id
        end if
    end for
    return source
end function

function GuideCalendar_Find(rows as object,lists as object,playback as string,canonical as string,hint=invalid as dynamic) as object
    used={} : suffixes={}
    used.SetModeCaseSensitive() : suffixes.SetModeCaseSensitive()
    sourceHint="" : guideHint="" : filtered=false
    if canonical<>""
        parts=canonical.Split("|")
        if parts.Count()<3 then return {key:"",canonical:""}
        sourceHint=parts[0] : guideHint=parts[1] : filtered=true
        for each playlist in lists
            if Str_Of(playlist.id)=sourceHint and Str_Of(playlist.acct)<>"" then sourceHint=Str_Of(playlist.acct) : exit for
        end for
        parts[0]=sourceHint : canonical=parts.Join("|")
    else if type(hint)="roAssociativeArray"
        sourceHint=Str_Of(hint.source) : guideHint=Str_Of(hint.guide) : filtered=true
    end if
    for each line in rows
        fields=line.Split(Chr(9))
        if fields.Count()>=6
            source=""
            if not filtered or fields[5]=guideHint then source=GuideCalendar_Source(fields[0],lists)
            if filtered and source<>sourceHint then source=""
            if source<>""
                base=source+"|"+fields[5]+"|"+fields[1]
                key=base
                if used.DoesExist(key)
                    number=2
                    if suffixes.DoesExist(base) then number=suffixes[base]
                    key=base+"#"+number.ToStr()
                    while used.DoesExist(key)
                        number++ : key=base+"#"+number.ToStr()
                    end while
                    suffixes[base]=number+1
                end if
                used[key]=true
                if (playback<>"" and fields[0]=playback) or (canonical<>"" and key=canonical) then return {key:fields[0],canonical:key}
            end if
        end if
    end for
    return {key:"",canonical:""}
end function
