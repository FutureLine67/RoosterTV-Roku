function Cal_SportTargets(rows as object,leagues as object,limit=32 as integer) as object
    known={} : seen={} : out=[]
    for each league in leagues
        if Str_Of(league.espnPath)<>"" then known[league.id]=league
    end for
    for each row in rows
        if type(row)="roAssociativeArray"
            league=known[Str_Of(row.l)] : id=Str_Any(row.id)
            if id="" then id=Str_Of(row.a)
            if type(league)="roAssociativeArray" and CreateObject("roRegex","^[A-Za-z0-9_-]{1,20}$","").IsMatch(id)
                key="team|"+league.id+"|"+id
                if not seen.DoesExist(key) and (limit<=0 or out.Count()<limit)
                    seen[key]=true
                    out.Push({id:key,type:"game",name:Str_Of(row.n),poster:Str_Of(row.logo),background:"",reason:"Following team",league:league,team:id})
                end if
            end if
        end if
    end for
    return out
end function

function Cal_SportsSchedule(seed as object,now as integer,fullSeason=false as boolean,page=0 as integer) as object
    entries=[] : seen={} : failed=false
    path=Str_Of(seed.league.espnPath)
    if not CreateObject("roRegex","^[A-Za-z0-9.-]+/[A-Za-z0-9.-]+$","").IsMatch(path) or not CreateObject("roRegex","^[A-Za-z0-9_-]{1,20}$","").IsMatch(seed.team) then return {ok:false,entries:[]}
    for each suffix in ["","?fixture=true"]
        reply=Cal_MetadataRead("https://site.api.espn.com/apis/site/v2/sports/"+path+"/teams/"+seed.team+"/schedule"+suffix,4194304)
        if not reply.ok then failed=true
        if type(reply.data)="roAssociativeArray" and type(reply.data.events)="roArray"
            for each event in reply.data.events
                if type(event)="roAssociativeArray" and type(event.competitions)="roArray" and event.competitions.Count()>0
                    game=Rs_EventGame(event,seed.league)
                    if type(game)="roAssociativeArray"
                        if game.home.id=seed.team or game.away.id=seed.team or game.home.a=UCase(seed.team) or game.away.a=UCase(seed.team)
                            dt=CreateObject("roDateTime") : dt.FromISO8601String(game.start) : stamp=dt.AsSeconds()
                            id="game|"+game.eventKey
                            inWindow=stamp>=now-2592000 and stamp<=now+10368000
                            if stamp>0 and (fullSeason or inWindow) and not seen.DoesExist(id)
                                seen[id]=true
                                entries.Push({id:id,type:"game",title:game.title,name:game.title,channel:game.leagueShort,time:stamp,key:"",game:game,poster:"",background:"",runtime:0,summary:game.networks.Join(", ")})
                            end if
                        end if
                    end if
                end if
            end for
        end if
        ' Release the raw season before reading the second endpoint. The cache
        ' contains normalized games, without the provider's season statistics.
        reply=invalid
    end for
    entries.SortBy("time")
    if fullSeason
        live=[] : upcoming=[] : completed=[]
        for each entry in entries
            if entry.game.state="in"
                live.Push(entry)
            else if entry.game.state="post"
                completed.Unshift(entry)
            else
                upcoming.Push(entry)
            end if
        end for
        entries=[] : entries.Append(live) : entries.Append(upcoming) : entries.Append(completed)
    end if
    if page<0 then page=0
    if not fullSeason then page=0
    total=entries.Count() : pages=1
    if total>0 then pages=Int((total-1)/150)+1
    kept=[]
    for i=page*150 to entries.Count()-1
        if kept.Count()>=150 then exit for
        kept.Push(entries[i])
    end for
    return {ok:not failed,entries:kept,page:page,pages:pages,total:total}
end function
