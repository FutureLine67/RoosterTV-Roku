' Public episode dates. No add-on, provider credential or account token is sent.
function Cal_Targets(follows as object, library as object, progress as object, now as integer) as object
    out = [] : seen = {}
    for each row in follows
        if type(row) = "roAssociativeArray" and (row.type = "series" or row.type = "movie")
            id = Str_Of(row.imdb)
            if id = "" then id = Str_Of(row.id)
            Cal_AddTarget(out, seen, id, Str_Of(row.type), row, "Following")
        end if
    end for
    for each row in progress
        if type(row) = "roAssociativeArray"
            kind = Str_Of(row.kind)
            if kind = "" then kind = Str_Of(row.type)
            if (kind = "series" or kind = "tv") and ToInt(row.updated,0) >= now - 7776000 then Cal_AddTarget(out, seen, Str_Of(row.metaId), "series", row, "Watching")
        end if
    end for
    for each row in library
        if type(row) = "roAssociativeArray"
            kind = Str_Of(row.type)
            if kind = "" then kind = Str_Of(row.kind)
            if kind = "tv" then kind = "series"
            if kind = "series" or kind = "movie" then Cal_AddTarget(out, seen, Str_Of(row.id), kind, row, "Library")
        end if
    end for
    return out
end function

sub Cal_AddTarget(out as object, seen as object, id as string, kind as string, row as object, reason as string)
    if id = "" or seen.DoesExist(id) or out.Count() >= 150 then return
    seen[id] = true
    out.Push({id:id, type:kind, name:Str_Of(row.name), poster:Str_Of(row.poster), background:Str_Of(row.background), reason:reason})
end sub

function Cal_LastSeasons(rows as object, now as integer) as object
    fromDay = Cal_OffsetDate(now,-40).key : toDay = Cal_OffsetDate(now,130).key
    out = []
    if type(rows) <> "roArray" then return out
    for each row in rows
        if type(row) = "roAssociativeArray" and ToInt(row.id,0) > 0
            first = Str_Of(row.premiereDate) : last = Str_Of(row.endDate)
            if (last = "" or last >= fromDay) and (first = "" or first <= toDay) and (first <> "" or last = "")
                out.Push(row)
                if out.Count() > 2 then out.Shift()
            end if
        end if
    end for
    return out
end function

function Cal_Episode(row as object, show as object, seed as object, total as integer) as dynamic
    season = ToInt(row.season,0) : episode = ToInt(row.number,0)
    if season <= 0 or episode <= 0 then return invalid
    stamp = Str_Of(row.airstamp)
    if stamp = "" then stamp = Str_Of(row.airdate)
    dt = CreateObject("roDateTime")
    if Len(stamp) = 10 then stamp += "T00:00:00Z"
    dt.FromISO8601String(stamp)
    if dt.AsSeconds() <= 0 then return invalid
    seconds = dt.AsSeconds()
    if Str_Of(row.airstamp) = ""
        local = CreateObject("roDateTime")
        seconds += local.GetTimeZoneOffset() * 60
    end if
    network = "" : streaming = false
    if type(show.network) = "roAssociativeArray" then network = Str_Of(show.network.name)
    if type(show.webChannel) = "roAssociativeArray" then network = Str_Of(show.webChannel.name) : streaming = true
    name = Str_Of(show.name)
    if name = "" then name = Str_Of(seed.name)
    poster = Str_Of(seed.poster) : image = Str_Of(seed.background)
    if poster = "" and type(show.image) = "roAssociativeArray" then poster = Str_Of(show.image.medium)
    if image = "" and type(row.image) = "roAssociativeArray" then image = Str_Of(row.image.medium)
    tags = []
    if episode = 1
        if season = 1 then tags.Push("Series premiere") else tags.Push("Season premiere")
    end if
    if total = episode then tags.Push("Season finale")
    summary = CreateObject("roRegex", "<[^>]*>", "").ReplaceAll(Str_Of(row.summary), "")
    summary = CreateObject("roRegex", "&amp;", "").ReplaceAll(summary, "&")
    return {id:"ep|"+seed.id+"|"+season.ToStr()+"|"+episode.ToStr(), content:seed.id, type:"episode", name:name, title:name+" · S"+season.ToStr()+" E"+episode.ToStr(), episodeTitle:Str_Of(row.name), season:season, episode:episode, channel:network, time:seconds, key:"", poster:poster, background:image, summary:Left(summary,1500), runtime:ToInt(row.runtime,0), tags:tags, streaming:streaming, seriesArtwork:Str_Of(seed.background)}
end function

function Cal_MazeRead(path as string) as object
    ' Download to a temporary file, checking size during transfer before parsing.
    if Left(path,1) <> "/" then return {ok:false, data:invalid}
    return Cal_MetadataRead("https://api.tvmaze.com"+path,524288)
end function

function Cal_MetadataRead(url as string,limit as integer) as object
    if Instr(1,url,"https://api.tvmaze.com/")<>1 and Instr(1,url,"https://site.api.espn.com/apis/site/v2/sports/")<>1 then return {ok:false,data:invalid}
    if limit<=0 or limit>4194304 then return {ok:false,data:invalid}
    port = CreateObject("roMessagePort")
    t = Http_Transfer(url,port)
    file = "tmp:/calendar-metadata-"+t.GetIdentity().ToStr()+".json"
    fs = CreateObject("roFileSystem")
    fs.Delete(file)
    if not t.AsyncGetToFile(file) then return {ok:false, data:invalid}
    clock = CreateObject("roTimespan")
    code = 0
    while clock.TotalMilliseconds() < 20000
        msg = wait(100,port)
        info = fs.Stat(file)
        if type(info) = "roAssociativeArray" and ToInt(info.size,0) > limit then exit while
        if type(msg) = "roUrlEvent" then code = msg.GetResponseCode() : exit while
    end while
    t.AsyncCancel()
    data = invalid
    info = fs.Stat(file)
    if code = 200 and type(info) = "roAssociativeArray" and ToInt(info.size,0) <= limit then data = ParseJson(ReadAsciiFile(file))
    fs.Delete(file)
    return {ok:code = 404 or data <> invalid, data:data}
end function

function Cal_MazeAiring(day as string,country as string) as object
    if not CreateObject("roRegex","^[0-9]{4}-[0-9]{2}-[0-9]{2}$","").IsMatch(day) or not CreateObject("roRegex","^[A-Z]{2}$","").IsMatch(country) then return {ok:false,entries:[]}
    entries=[] : seen={} : failed=0 : request=0
    for each path in ["/schedule?country="+country+"&date="+day,"/schedule/web?country="+country+"&date="+day,"/schedule/web?country=&date="+day]
        if request>0 then sleep(520)
        request++
        reply=Cal_MazeRead(path)
        if not reply.ok then failed++
        if type(reply.data)="roArray"
            for each row in reply.data
                show=invalid
                if type(row)="roAssociativeArray"
                    show=row.show
                    if type(show)<>"roAssociativeArray" and type(row._embedded)="roAssociativeArray" then show=row._embedded.show
                end if
                if type(show)="roAssociativeArray" and ToInt(show.id,0)>0
                    id="tvmaze:"+ToInt(show.id,0).ToStr()
                    if type(show.externals)="roAssociativeArray"
                        if Str_Of(show.externals.imdb)<>"" then id=Str_Of(show.externals.imdb)
                    end if
                    item=Cal_Episode(row,show,{id:id,name:Str_Of(show.name),poster:"",background:""},0)
                    if item<>invalid
                        if not seen.DoesExist(item.id) and entries.Count()<600 then entries.Push(item) : seen[item.id]=true
                    end if
                end if
            end for
        end if
    end for
    entries.SortBy("time")
    return {ok:failed=0,entries:entries}
end function

function Cal_MazeSchedule(seed as object, now as integer) as object
    empty = {ok:true, entries:[]}
    if seed.type <> "series" or not CreateObject("roRegex", "^tt[0-9]+$", "").IsMatch(seed.id) then return empty
    reply = Cal_MazeRead("/lookup/shows?imdb="+seed.id)
    if not reply.ok then return {ok:false, entries:[]}
    show = reply.data
    if type(show) <> "roAssociativeArray" then return empty
    if type(show.externals) <> "roAssociativeArray" then return empty
    if Str_Of(show.externals.imdb) <> seed.id or ToInt(show.id,0) <= 0 then return empty
    sleep(520)
    reply = Cal_MazeRead("/shows/"+ToInt(show.id,0).ToStr()+"/seasons")
    if not reply.ok then return {ok:false, entries:[]}
    seasons = Cal_LastSeasons(reply.data,now)
    entries = [] : seen = {}
    for each season in seasons
        sleep(520)
        reply = Cal_MazeRead("/seasons/"+ToInt(season.id,0).ToStr()+"/episodes")
        if not reply.ok then return {ok:false, entries:[]}
        if type(reply.data) = "roArray"
            for each row in reply.data
                if type(row) = "roAssociativeArray"
                    item = Cal_Episode(row,show,seed,ToInt(season.episodeOrder,0))
                    if item <> invalid
                        if item.time >= now - 5356800 and item.time <= now + 11232000 and not seen.DoesExist(item.id)
                            seen[item.id] = true : entries.Push(item)
                        end if
                    end if
                end if
            end for
        end if
    end for
    entries.SortBy("time")
    split = 0
    for each item in entries
        if item.time > now then exit for
        split++
    end for
    upcoming = entries.Count()-split
    if upcoming > 30 and split >= 30 then upcoming = 30
    if upcoming > 60 then upcoming = 60
    past = split
    if past > 60-upcoming then past = 60-upcoming
    kept = []
    for i = split-past to split+upcoming-1
        kept.Push(entries[i])
    end for
    return {ok:true, entries:kept}
end function
