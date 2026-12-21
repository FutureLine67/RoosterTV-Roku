sub Rs_MySportsOpen(result as object)
    m.sportsGamesMode="sportsGames"
    m.rstvGames=result.games
    m.rsEvents={active:true,mySports:true,ready:true,games:result.games,teams:result.teams,teamPage:result.page,teamPages:result.pages,schedulePage:result.schedulePage,schedulePages:result.schedulePages,sport:result.sport,sports:result.sports,focusKey:"hero",tables:{},tablesRequested:{},warning:result.error,profile:Iptv_Pid(),scope:Rs_PrefScope(),navigation:Str_Of(m.nav.chosen)}
    Rs_MySportsDisplay()
end sub

sub Rs_MySportsDisplay()
    if not Rs_EventsActive() or m.rsEvents.mySports<>true then return
    state=m.rsEvents
    model=MySports_Rows(state.games,state.teams,state.sport)
    table=[] : message=""
    if model.hero<>invalid
        id=model.hero.eventKey
        cached=state.tables[id]
        if type(cached)="roAssociativeArray"
            table=cached.rows
            message=cached.error
            if table.Count()=0 and message="" then message="No matchup standings available."
        else
            message="Loading standings…"
            if not state.tablesRequested.DoesExist(id) and m.gamesTask=invalid
                state.tablesRequested[id]=true
                SportsTask("sportsMyTable",{tableKey:id,league:{id:model.hero.league,n:model.hero.leagueName},game:{away:{id:model.hero.away.id},home:{id:model.hero.home.id}}})
            end if
        end if
    end if
    Rs_EventsDisplay({mySports:true,ready:true,rows:model.rows,hero:model.hero,sports:state.sports,sport:state.sport,standings:table,tableMessage:message,subtitle:state.warning,teamPage:state.teamPage,teamPages:state.teamPages,schedulePage:state.schedulePage,schedulePages:state.schedulePages,hideScores:Bool_Of(St_Get("sportsHideScores_"+Rs_EventPreferenceScope(),false),false),focusId:state.focusKey,items:[]})
end sub

function Rs_MySportsChoice(choice as string) as boolean
    state=m.rsEvents
    if choice="events"
        Rs_EventsCancel() : state.active=false : Rs_EventsViewRelease()
        Rs_EventsOpen()
    else if choice="my"
        state.focusKey="hero" : Rs_MySportsDisplay()
    else if Left(choice,6)="sport:"
        Rs_GamesSheet(0,Mid(choice,7))
    else if choice="scores"
        key="sportsHideScores_"+Rs_EventPreferenceScope()
        St_Set(key,not Bool_Of(St_Get(key,false),false))
        Rs_MySportsDisplay()
    else if choice="gamesPrevious" or choice="gamesNext"
        page=state.schedulePage
        if choice="gamesPrevious" then page-- else page++
        Rs_GamesSheet(state.teamPage,state.sport,page)
    else if choice="teamsPrevious" or choice="teamsNext" or choice="refresh"
        page=state.teamPage
        if choice="teamsPrevious" then page--
        if choice="teamsNext" then page++
        gamePage=0
        if choice="refresh" then gamePage=state.schedulePage
        Rs_GamesSheet(page,state.sport,gamePage)
    else if choice="edit"
        Rs_EventsCancel() : Rs_SportsSheet()
    else if choice="tables" or choice="networks"
        Rs_EventsCancel()
        Live_Sheet("rstvSports",choice,{})
    else if Left(choice,6)="event:"
        m.rstvGames=state.games
        for i=0 to state.games.Count()-1
            if "event:"+state.games[i].eventKey=choice then Rs_GameOpen(i) : exit for
        end for
    else if choice="close"
        Rs_EventsClosed("rsEvents") : focusCurrent()
    end if
    return true
end function
