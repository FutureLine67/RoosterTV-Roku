"""Run production Calendar team/game models with a substituted HTTP boundary."""
from pathlib import Path
import re,subprocess,tempfile,shutil

root=Path(__file__).resolve().parents[1]
helpers=[]
for filename,names in [('Util.brs',['IsStr','IsBool','Str_Of','Str_Any','Num_Whole','ToInt','Bool_Of']),('Rooster.brs',['Rs_GameOf','Rs_FollowedIn','Rs_LeagueHomeFirst']),('SportsSchedule.brs',['Rs_EventGame'])]:
    text=(root/'components'/filename).read_text(encoding='utf8')
    helpers += [re.search(r'(?ms)^function '+name+r'\(.*?^end function',text).group() for name in names]
runner=r'''
sub Main()
    now=1797613200
    league={id:"hockey/nhl",espnPath:"hockey/nhl",name:"NHL",short:"NHL",sport:"Ice Hockey"}
    m.rsEventCatalog=[league]
    raw=[{id:"19",l:"hockey/nhl",n:"Blues"},{id:"19",l:"hockey/nhl",n:"Duplicate"},{id:"../../bad",l:"hockey/nhl",n:"Invalid"},{id:"7",l:"not/a-league",n:"Invalid"}]
    teams=Cal_SportTargets(raw,[league])
    if teams.Count()<>1 or teams[0].type<>"game" or teams[0].team<>"19" then print "FAIL team selection"
    away={homeAway:"away",team:{id:"19",shortDisplayName:"Blues",color:"002f87"},score:{displayValue:"2"}}
    home={homeAway:"home",team:{id:"23",shortDisplayName:"Capitals",color:"c8102e"},score:"3"}
    game={id:"fixture",date:"2026-12-19T02:00:00Z",status:{type:{state:"in"}},competitions:[{competitors:[away,home],broadcasts:[{names:["FOX"]}]}]}
    m.events=[game,game,{id:"old",date:"2020-01-01T02:00:00Z",competitions:game.competitions}]
    m.calls=[]
    result=Cal_SportsSchedule(teams[0],now)
    if not result.ok or result.entries.Count()<>1 then print "FAIL schedule dedup or date window"
    row=result.entries[0]
    if row.title<>"Blues at Capitals" or row.type<>"game" or row.game.away.score<>"2" or row.game.home.score<>"3" then print "FAIL team ordering or score format"
    if row.game.away.color<>"002f87" or row.id<>"game|hockey/nhl:fixture" or row.summary<>"FOX" then print "FAIL game metadata"
    if m.calls.Count()<>2 or Right(m.calls[1],13)<>"?fixture=true" then print "FAIL schedule endpoints"
    season={id:"season",date:"2026-12-19T02:00Z",competitions:[{status:{type:{state:"post",shortDetail:"Final"}},competitors:[away,home]}]}
    m.events=[season]
    completed=Cal_SportsSchedule(teams[0],now)
    if completed.entries.Count()<>1 then print "FAIL minute precision date"
    if completed.entries.Count()=1
        if completed.entries[0].time<>1797645600 then print "FAIL minute timestamp value"
        if completed.entries[0].game.state<>"post" or completed.entries[0].game.status<>"Final" then print "FAIL competition status"
    end if
    season.status={type:{state:"in",shortDetail:"Live"}}
    if Rs_EventGame(season,league).state<>"in" then print "FAIL event status priority"
    m.events=[]
    for i=0 to 199
        m.events.Push({id:i.ToStr(),date:game.date,competitions:game.competitions})
    end for
    if Cal_SportsSchedule(teams[0],now).entries.Count()<>150 then print "FAIL bounded games"
    seasonFirst=Cal_SportsSchedule(teams[0],now,true,0)
    seasonLast=Cal_SportsSchedule(teams[0],now,true,1)
    if seasonFirst.total<>200 or seasonFirst.pages<>2 or seasonFirst.entries.Count()<>150 then print "FAIL season first page"
    if seasonLast.entries.Count()<>50 or seasonLast.entries[0].id=seasonFirst.entries[0].id then print "FAIL season continuation"
    if Cal_SportsSchedule(teams[0],now,true,2).entries.Count()<>0 then print "FAIL exhausted season repeats games"
    m.events=[{id:"past",date:"2026-04-01T02:00:00Z",status:{type:{state:"post"}},competitions:game.competitions},{id:"future",date:"2027-06-01T02:00:00Z",competitions:game.competitions},game]
    full=Cal_SportsSchedule(teams[0],now,true)
    if full.entries.Count()<>3 or full.entries[0].game.state<>"in" or full.entries[2].game.state<>"post" then print "FAIL full season dates or phase ordering"
    if Cal_SportsSchedule(teams[0],now).entries.Count()<>1 then print "FAIL Calendar window changed"
    teams[0].team="../bad"
    if Cal_SportsSchedule(teams[0],now).ok then print "FAIL invalid team accepted"
    print "Calendar followed-team game models passed"
end sub
function Cal_MetadataRead(url as string,limit as integer) as object
    if limit<>4194304 then print "FAIL metadata response cap"
    m.calls.Push(url)
    return {ok:true,data:{events:m.events}}
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-calendar-sport-model-') as folder:
    script=Path(folder,'main.brs');script.write_text('\n'.join(helpers)+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/CalendarSports.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'Calendar followed-team game models passed' not in output:raise SystemExit('Calendar sports models failed')
