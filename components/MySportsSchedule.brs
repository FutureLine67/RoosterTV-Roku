' Four team schedules per request; the UI displays twenty games at a time.
function MySports_Load(rows as object, leagues as object, page as integer, now as integer,sport="all" as string,schedulePage=0 as integer) as object
    ' Page all validated follows; only the selected four schedules are fetched.
    allTeams=Cal_SportTargets(rows,leagues,0)
    teams=[] : sports=[] : sportSeen={}
    for each team in allTeams
        name=Str_Of(team.league.sport)
        if name<>"" and not sportSeen.DoesExist(name)
            sports.Push(name) : sportSeen[name]=true
        end if
    end for
    if sport<>"all" and not sportSeen.DoesExist(sport) then sport="all"
    for each team in allTeams
        if sport="all" or Str_Of(team.league.sport)=sport then teams.Push(team)
    end for
    lastPage=0
    if teams.Count()>0 then lastPage=Int((teams.Count()-1)/4)
    if page<0 then page=0
    if page>lastPage then page=lastPage
    found={} : entries=[] : failed=false : selected=[] : schedulePages=1
    if schedulePage<0 then schedulePage=0
    for i=page*4 to page*4+3
        if i>=teams.Count() then exit for
        selected.Push(teams[i])
        reply=Cal_SportsSchedule(teams[i],now,true,schedulePage)
        if reply.pages<>invalid and reply.pages>schedulePages then schedulePages=reply.pages
        if not reply.ok then failed=true
        for each entry in reply.entries
            if not found.DoesExist(entry.id)
                found[entry.id]=true
                entries.Push(entry)
            end if
        end for
    end for
    if schedulePage>=schedulePages then return MySports_Load(rows,leagues,page,now,sport,schedulePages-1)
    entries.SortBy("time")
    live=[] : future=[] : finished=[]
    for each entry in entries
        if entry.game.state="in"
            live.Push(entry.game)
        else if entry.game.state="post"
            finished.Unshift(entry.game)
        else
            future.Push(entry.game)
        end if
    end for
    games=[]
    for each list in [live,future,finished]
        for each game in list
            games.Push(game)
        end for
    end for
    message=""
    if failed then message="Some team schedules could not load. Refresh to retry."
    return {schedulePage:schedulePage,schedulePages:schedulePages,games:games,teams:selected,sports:sports,sport:sport,page:page,pages:lastPage+1,teamCount:teams.Count(),error:message}
end function
