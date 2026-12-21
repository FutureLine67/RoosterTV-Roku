"""Run the real compact schedule model in the BrightScript interpreter."""
from pathlib import Path
import json
import re
import shutil
import subprocess
import tempfile

root = Path(__file__).resolve().parents[1]
catalog = json.loads((root / "assets/sports-leagues.json").read_text(encoding="utf8"))
us = [league for league in catalog if "US" in league["regions"]]
assert len(catalog) == 230 and len(us) == 46
cases = [
    'catalog = Rs_EventCatalog()',
    'if catalog.Count() <> 230 then print "FAIL catalog"',
    'if Rs_SportsLeagues().Count() <> 218 then print "FAIL full ESPN picker catalog"',
    'clock=CreateObject("roDateTime") : clock.FromISO8601String("2026-12-18T18:00:00Z") : now=clock.AsSeconds()',
    'feeds=[{id:"live",espnPath:"live"},{id:"kickoff",espnPath:"kickoff"},{id:"old",espnPath:"old"},{id:"later",espnPath:"later"},{id:"empty",espnPath:"empty"}]',
    'checked={live:now-31,kickoff:now-31,old:now-31,later:now-31,empty:now-300}',
    'scheduled=[{league:"live",state:"in"},{league:"kickoff",state:"pre",start:"2026-12-18T18:10:00Z"},{league:"old",state:"pre",start:"2026-12-18T17:45:00Z"},{league:"later",state:"pre",start:"2026-12-18T18:10:01Z"}]',
    'due=Rs_EventDue(feeds,scheduled,checked,now)',
    'if due.Count()<>4 or due[0].id<>"live" or due[3].id<>"empty" then print "FAIL refresh cadence"',
    'if Rs_EventDue(feeds,scheduled,checked,now-2).Count()<>0 then print "FAIL early refresh"',
    'replaced=Rs_EventReplace([{league:"one",id:"old"},{league:"two",id:"keep"}],"one",[{league:"one",id:"new"}])',
    'if replaced.Count()<>2 or replaced[0].id<>"keep" or replaced[1].id<>"new" then print "FAIL league replacement"',
    'if Rs_EventReplace(replaced,"one",[]).Count()<>1 then print "FAIL empty league refresh"',
    'event = {id:"order",date:"2026-12-18T18:00:00Z",competitions:[{competitors:[{team:{id:"h",shortDisplayName:"Home"},homeAway:"home",score:"3"},{team:{id:"a",shortDisplayName:"Away"},homeAway:"away",score:"1"}]}]}',
    'for each league in catalog',
    'expected=league.sport="Football" or league.sport="Rugby" or league.sport="Cricket" or league.sport="Aussie Rules" or league.sport="Handball"',
    'game=Rs_GameOf(event,league.id,{})',
    'if game.homeFirst<>expected then print "FAIL sport side ordering"',
    'if expected and game.title<>"Home v Away" then print "FAIL home-first title"',
    'if not expected and game.title<>"Away at Home" then print "FAIL away-first title"',
    'if game.home.id<>"h" or game.away.id<>"a" or game.home.score<>"3" then print "FAIL changed team identity"',
    'if Rs_GameScore(game)<>"" then print "FAIL pregame score shown"',
    'game.state="in"',
    'if expected and Rs_GameScore(game)<>"3 - 1" then print "FAIL home-first score label"',
    'if not expected and Rs_GameScore(game)<>"1 - 3" then print "FAIL away-first score label"',
    'end for',
    'settings = {region:"US",hiddenLeagues:[]}',
    'active = Rs_EventActive(catalog,settings,{})',
    'if active.Count() <> 46 then print "FAIL US defaults"',
    'if Rs_EventRegion("en_GB") <> "UK" or Rs_EventRegion("en-NZ") <> "AU" then print "FAIL region aliases"',
    'nfl = invalid',
    'college = invalid',
    'for each league in catalog',
    'if league.id = "football/nfl" then nfl = league',
    'if league.id = "basketball/mens-college-basketball" then college = league',
    'end for',
    'settings = Rs_EventSetShown(nfl,settings,false)',
    'if Rs_EventShown(nfl,settings) then print "FAIL hide regional"',
    'if Rs_EventActive(catalog,settings,Rs_EventFollowed([{l:"football/nfl"}])).Count() <> 46 then print "FAIL followed lock"',
    'settings = {region:"UK",hiddenLeagues:[]}',
    'if Rs_EventShown(nfl,settings) then print "FAIL out of region"',
    'settings = Rs_EventSetShown(nfl,settings,true)',
    'if not Rs_EventShown(nfl,settings) then print "FAIL explicit regional addition"',
    'rows = []',
    'for i = 0 to 64',
    'event = {id:i.ToStr(),name:"Fixture",date:"2026-12-18T18:00:00Z",competitions:[{competitors:[{team:{id:"one",shortDisplayName:"One"}},{team:{id:"two",shortDisplayName:"Two"}}]}]}',
    'rows.Push(Rs_EventGame(event,nfl))',
    'end for',
    'page = Rs_EventPage(rows,"all","all",0)',
    'if page.items.Count() <> 30 or page.total <> 65 or page.counts.pre <> 65 then print "FAIL first page"',
    'page = Rs_EventPage(rows,"all","all",2)',
    'if page.items.Count() <> 5 or page.first <> 60 then print "FAIL final page"',
    'if Rs_EventPage(rows,"all","all",0,"event:football/nfl:64").page<>2 then print "FAIL focused game page anchor"',
    'if Rs_EventPage(rows,"Basketball","all",0).total <> 0 then print "FAIL sport filter"',
    'if Rs_EventPage(rows,"all","wrong",0).total <> 0 then print "FAIL league filter"',
    'athletes = {id:"tennis",name:"Tennis",competitions:[{competitors:[{athlete:{id:"a",fullName:"First Player"}},{athlete:{id:"b",fullName:"Second Player"}}]}]}',
    'if Rs_EventGame(athletes,nfl).title <> "Second Player at First Player" then print "FAIL athlete names"',
    'event.competitions[0].competitors.Push({team:{id:"three"}})',
    'event.name = "Tournament"',
    'tournament = Rs_EventGame(event,nfl)',
    'if tournament.title <> "Tournament" or tournament.home.Count() <> 0 then print "FAIL multi competitor event"',
    'm.feed = {events:[event]}',
    'result = Rs_EventFeed(college,"20261218")',
    'if result.games.Count() <> 1 or Instr(1,m.requested,"limit=1000") = 0 or Instr(1,m.requested,"groups=50") = 0 then print "FAIL college feed query"',
    'm.feed = invalid',
    'if Rs_EventFeed(nfl,"20261218").error = "" then print "FAIL missing feed error"',
    'cache = Rs_EventCache()',
    'Rs_EventCachePut(cache,"nfl",rows,100)',
    'if Rs_EventCacheGet(cache,"nfl",219).Count() <> 65 then print "FAIL warm cache"',
    'if Rs_EventCacheGet(cache,"nfl",220) <> invalid then print "FAIL expiry"',
    'for i = 0 to 100',
    'Rs_EventCachePut(cache,i.ToStr(),rows,100)',
    'end for',
    'if cache.count > 1500 or cache.order.Count() > 96 then print "FAIL bounded cache"',
    'cache = Rs_EventCache()',
    'for i = 0 to 100',
    'Rs_EventCachePut(cache,i.ToStr(),[],100)',
    'end for',
    'if cache.order.Count() <> 96 or cache.count <> 0 then print "FAIL empty feed cache bound"',
    'large = []',
    'for i = 0 to 1500',
    'large.Push(rows[0])',
    'end for',
    'Rs_EventCachePut(cache,"large",large,100)',
    'if cache.order.Count() <> 1 or cache.count <> 1501 then print "FAIL oversized feed retention"',
    'Rs_EventCachePut(cache,"small",rows,100)',
    'if cache.count <> 65 then print "FAIL oversized cache eviction"',
    'if Rs_EventStamp(1798826400,0) <> "20270101" then print "FAIL civil stamp"',
    'm.rsEvents = {active:true}',
    'm.rsEventCache = {private:true}',
    'm.rstvGames = ["old profile"]',
    'm.sheet = {visible:true}',
    'm.sheetHandler = "rsEvents"',
    'm.rsEventReturn = true',
    'Rs_EventsReset()',
    'if m.rsEvents <> invalid or m.rsEventCache <> invalid or m.sheet.visible or m.rstvGames.Count() <> 0 or m.rsEventReturn then print "FAIL profile cleanup"',
    'm.sheetHandler="rstvSportsLoading" : m.sheet.visible=true',
    'Rs_EventsReset()',
    'if m.sheet.visible or m.sheetHandler<>"" then print "FAIL My Sports profile cleanup"',
    'm.gamesTask = {id:"new"}',
    'oldTask = {isSameNode:function(other)',
    'return false',
    'end function}',
    'oldEvent = {node:oldTask,getRoSGNode:function()',
    'return m.node',
    'end function}',
    'Rs_OnGames(oldEvent)',
    'if m.gamesTask.id <> "new" then print "FAIL stale callback consumed replacement task"',
    'm.fixtureProfile = "one"',
    'if Rs_EventPreferenceScope() <> "guest_one" then print "FAIL guest profile one key"',
    'm.fixtureProfile = "two"',
    'if Rs_EventPreferenceScope() <> "guest_two" then print "FAIL guest profile two key"',
    'm.fixtureScope = "account_profile"',
    'if Rs_EventPreferenceScope() <> "account_profile" then print "FAIL account profile key"',
    'print "Sports schedule checks passed"',
]
util = (root / "components/Util.brs").read_text(encoding="utf8")
rooster = (root / "components/Rooster.brs").read_text(encoding="utf8")
helpers = "\n".join(re.search(r"(?ms)^function " + name + r"\(.*?^end function", source).group()
    for source, names in [(util,["IsStr","IsBool","Str_Of","Str_Any","Num_Whole","Bool_Of"]),(rooster,["Rs_GameOf","Rs_LeagueHomeFirst","Rs_GameScore","Rs_FollowedIn","Rs_SportsLeagues"])] for name in names)
ui = (root / "components/SportsEventUi.brs").read_text(encoding="utf8")
helpers += "\n" + "\n".join(re.search(r"(?ms)^" + kind + " " + name + r"\(.*?^end " + kind, ui).group()
    for kind, name in [("function","Rs_EventsActive"),("sub","Rs_EventsCancel"),("sub","Rs_EventsReset"),("sub","Rs_EventsViewRelease")])
live = (root / "components/LiveUi.brs").read_text(encoding="utf8")
helpers += "\n" + re.search(r"(?ms)^sub Rs_OnGames\(.*?^end sub", live).group()
helpers += "\n" + re.search(r"(?ms)^sub Rs_MySportsCancel\(.*?^end sub", live).group()
with tempfile.TemporaryDirectory(prefix="rooster-schedule-") as folder:
    runner = Path(folder,"main.brs")
    runner.write_text("sub Main()\n" + "\n".join(cases) + "\nend sub\n" + helpers +
        '\nfunction Rs_Espn(league,tail)\nm.requested=tail\nreturn m.feed\nend function\nfunction Rs_PrefScope()\nreturn Str_Of(m.fixtureScope)\nend function\nfunction Iptv_Pid()\nreturn m.fixtureProfile\nend function\n',encoding="utf8")
    result = subprocess.run([shutil.which("brs") or "brs","--root",str(root),str(root/"components/CalendarDates.brs"),str(root/"components/SportsSchedule.brs"),str(runner)],capture_output=True,text=True)
    output = result.stdout + result.stderr
    print(output)
    if result.returncode or "FAIL" in output or "Sports schedule checks passed" not in output:
        raise SystemExit("Schedule scenarios failed")
