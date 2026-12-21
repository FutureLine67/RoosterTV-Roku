' Compact row references; poster nodes are allocated only by the visible view.
function MySports_Rows(games as object,teams as object,sport as string) as object
    rows=[] : upcoming=[] : sports=[] : seen={}
    for each team in teams
        name=Str_Of(team.league.sport)
        if name<>"" and not seen.DoesExist(name)
            seen[name]=true : sports.Push(name)
        end if
    end for
    hero=invalid
    for each game in games
        if sport="all" or game.sport=sport
            if hero=invalid then hero=game
            if game.state<>"post" then upcoming.Push(game)
        end if
    end for
    if upcoming.Count()>0
        hero=upcoming[0]
        rows.Push({id:"upcoming",title:"Live & Upcoming",games:upcoming})
    end if
    for each team in teams
        if sport="all" or team.league.sport=sport
            matches=[]
            for each game in games
                if game.league=team.league.id and (game.away.id=team.team or game.home.id=team.team) then matches.Push(game)
            end for
            rows.Push({id:team.id,title:team.name,games:matches})
        end if
    end for
    return {rows:rows,hero:hero,sports:sports}
end function

function MySports_Context(groups as object,game as object) as object
    out=[]
    for each group in groups
        rows=MySports_Ranked(group.rows)
        indexes={}
        for i=0 to rows.Count()-1
            row=rows[i]
            if row.id=game.away.id or row.id=game.home.id
                indexes[i.ToStr()]=true
                if i>0 then indexes[(i-1).ToStr()]=true
            end if
        end for
        for i=0 to rows.Count()-1
            if indexes.DoesExist(i.ToStr()) and out.Count()<4
                row=rows[i]
                out.Push({group:group.name,name:row.name,id:row.id,rank:row.rank,stats:row.stats,selected:row.id=game.away.id or row.id=game.home.id})
            end if
        end for
    end for
    return out
end function

function MySports_Ranked(source as object) as object
    rows=[] : ranked=true : seeded=true
    for each row in source
        rank=0 : seed=0
        if type(row.stats.rank)="roAssociativeArray" then rank=Val(Str_Of(row.stats.rank.value))
        if type(row.stats.playoffSeed)="roAssociativeArray" then seed=Val(Str_Of(row.stats.playoffSeed.value))
        if rank<=0 then ranked=false
        if seed<=0 then seeded=false
        rows.Push({id:row.id,name:row.name,stats:row.stats,rank:rank,seed:seed})
    end for
    if ranked then rows.SortBy("rank") else if seeded then rows.SortBy("seed")
    for i=0 to rows.Count()-1
        if rows[i].rank<=0 then rows[i].rank=i+1
    end for
    return rows
end function
