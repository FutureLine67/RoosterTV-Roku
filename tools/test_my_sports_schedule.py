"""Exercise production team paging, merging and bounded list rendering."""
from pathlib import Path
import re, shutil, subprocess, tempfile

root = Path(__file__).resolve().parents[1]
helpers = []
for filename, names in [('Util.brs', ['IsStr', 'IsBool', 'Str_Of', 'Str_Any', 'Num_Whole', 'ToInt', 'Bool_Of']), ('LiveUi.brs', ['Rs_RenderGames'])]:
    source = (root/'components'/filename).read_text(encoding='utf8')
    for name in names:
        helpers.append(re.search(r'(?ms)^(?:function|sub) '+name+r'\(.*?^end (?:function|sub)', source).group())
targets = (root/'components/CalendarSports.brs').read_text(encoding='utf8').split('function Cal_SportsSchedule')[0]
runner = r'''
sub Main()
    league={id:"hockey/nhl",espnPath:"hockey/nhl",sport:"Hockey"}
    teams=[]
    for i=1 to 9
        teams.Push({id:i.ToStr(),l:league.id,n:"Team "+i.ToStr()})
    end for
    m.calls=[]
    result=MySports_Load(teams,[league],0,0)
    if m.calls.Join(",")<>"1,2,3,4" or result.pages<>3 or result.page<>0 then print "FAIL first team page"
    if result.games.Count()<>597 then print "FAIL merged schedule dedup"
    if result.games[0].state<>"in" or result.games[596].state<>"post" then print "FAIL phase ordering"
    if result.error="" then print "FAIL partial failure hidden"
    m.calls=[]
    last=MySports_Load(teams,[league],99,0)
    if m.calls.Join(",")<>"9" or last.page<>2 or last.games.Count()<>150 then print "FAIL last team page"
    for i=10 to 65
        teams.Push({id:i.ToStr(),l:league.id,n:"Team "+i.ToStr()})
    end for
    teams.Push(teams[0])
    teams.Push({id:"../../bad",l:league.id,n:"Invalid"})
    if Cal_SportTargets(teams,[league]).Count()<>32 then print "FAIL Calendar target bound changed"
    m.calls=[]
    beyond=MySports_Load(teams,[league],8,0)
    if m.calls.Join(",")<>"33,34,35,36" or beyond.teamCount<>65 or beyond.pages<>17 then print "FAIL followed teams beyond first 32"
    m.calls=[]
    final=MySports_Load(teams,[league],99,0)
    if m.calls.Join(",")<>"65" or final.page<>16 or final.games.Count()<>150 then print "FAIL all followed team pages"
    basketball={id:"basketball/nba",espnPath:"basketball/nba",sport:"Basketball"}
    for i=100 to 106
        teams.Push({id:i.ToStr(),l:basketball.id,n:"Basketball "+i.ToStr()})
    end for
    m.calls=[]
    filtered=MySports_Load(teams,[league,basketball],1,0,"Basketball")
    if m.calls.Join(",")<>"104,105,106" or filtered.pages<>2 or filtered.teamCount<>7 then print "FAIL sport filtering before team paging"
    if filtered.sport<>"Basketball" or filtered.sports.Join(",")<>"Hockey,Basketball" then print "FAIL global sport choices"
    m.calls=[]
    fallback=MySports_Load(teams,[league,basketball],0,0,"Removed sport")
    if fallback.sport<>"all" or m.calls.Join(",")<>"1,2,3,4" then print "FAIL removed sport fallback"
    m.calls=[]
    continuation=MySports_Load(teams,[league,basketball],0,0,"Basketball",1)
    if continuation.schedulePage<>1 or continuation.schedulePages<>3 then print "FAIL season page propagation"
    clamped=MySports_Load(teams,[league,basketball],0,0,"Basketball",99)
    if clamped.schedulePage<>2 then print "FAIL changed season clamps page"
    m.calls=[]
    empty=MySports_Load([],[league],0,0)
    if m.calls.Count()<>0 or empty.games.Count()<>0 then print "FAIL empty follows"
    m.sportsGamesMode="sportsGames" : m.sportsGamesParams={page:0} : m.sportsTeamPages=3
    m.sportsGameStart=0 : m.sportsGamesMessage=""
    Rs_RenderGames(result.games)
    if m.sheet.items[0].id<>"game:0" or m.sheet.items[19].id<>"game:19" or m.sheet.items[20].id<>"gamesNext" then print "FAIL first game page"
    if m.sheet.items.Count()>34 then print "FAIL unbounded sheet"
    m.sportsGameStart=20
    Rs_RenderGames(result.games)
    if m.sheet.items[0].id<>"game:20" or m.sheet.items[19].id<>"game:39" or m.sheet.items[20].id<>"gamesPrevious" then print "FAIL next game page indices"
    print "My Sports schedule paging passed"
end sub
function Cal_SportsSchedule(seed as object,now as integer,fullSeason=false as boolean,page=0 as integer) as object
    if not fullSeason then print "FAIL My Sports uses Calendar date window"
    m.calls.Push(seed.team)
    entries=[]
    for i=0 to 149
        id=seed.team+":"+i.ToStr()
        if i=0 then id="shared"
        state="pre"
        if i=0 then state="in"
        if i=149 then state="post"
        entries.Push({id:id,time:i,game:{id:id,state:state,title:id}})
    end for
    return {ok:seed.team<>"2",entries:entries,pages:3,page:page}
end function
function St_Get(key as string,fallback as dynamic) as dynamic
    return fallback
end function
function Rs_EventPreferenceScope() as string
    return "test"
end function
function Rs_GameScore(game as object) as string
    return ""
end function
function Rs_GameWhen(game as object) as string
    return "date"
end function
function L(value as string) as string
    return value
end function
sub Sheet_Open(config as object,handler as string,data as object)
    m.sheet=config
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-my-sports-') as folder:
    script=Path(folder,'main.brs')
    script.write_text('\n'.join(helpers)+'\n'+targets+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/MySportsSchedule.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr
    print(output)
    if result.returncode or 'FAIL' in output or 'My Sports schedule paging passed' not in output:
        raise SystemExit('My Sports schedule paging failed')
