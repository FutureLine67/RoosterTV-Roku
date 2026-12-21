"""Check grouped two-column layout and remote movement using production logic."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

root=Path(__file__).resolve().parents[1]
source=(root/"components/views/SportsEventsView.brs").read_text(encoding="utf8")
helpers="\n".join(re.search(r"(?ms)^"+kind+" "+name+r"\(.*?^end "+kind,source).group()
    for kind,name in [("function","Sp_Text"),("sub","Sp_Control"),("sub","render"),
                      ("function","Sp_Current"),("function","Sp_First"),("function","Sp_Move"),("function","Sp_DayWidth"),("sub","Sp_BindGame")])
cases='''sub Main()
m.top={config:{items:[{id:"live",label:"Live",game:{state:"in"}},
    {id:"pre1",label:"Upcoming one",game:{state:"pre"}},
    {id:"pre2",label:"Upcoming two",game:{state:"pre"}},
    {id:"final",label:"Finished",game:{state:"post"}},
    {id:"close",label:"Close"}],sports:["Basketball"],sport:"all",day:0}}
render()
if m.headers.Count()<>3 or m.gridRows.Count()<>3 then print "FAIL grouped layout"
if m.rects.live.col<>0 or m.rects.pre1.col<>0 or m.rects.pre2.col<>1 or m.rects.final.col<>0 then print "FAIL two-column grouping"
if m.rects.pre1.y<>m.rects.pre2.y then print "FAIL paired row geometry"
m.current="live"
if Sp_Move("down")<>"pre1" then print "FAIL odd group down"
m.current="pre2"
if Sp_Move("down")<>"final" then print "FAIL single final row down"
if Sp_Move("left")<>"pre1" then print "FAIL paired row left"
m.current="final"
if Sp_Move("up")<>"pre1" then print "FAIL final row up"
if Sp_Move("left")<>"@nav" then print "FAIL left opens navigation"
m.top.config.items=[{id:"close",label:"Close"}]
render()
m.current="edit"
if Sp_Move("down")<>"close" then print "FAIL empty grid traps focus"
m.top.isInFocusChain=function()
return false
end function
m.cfg={hideScores:false}
slot={}
for each field in ["group","bg","ring","time","period","league","leaguePoster","away","home","awayRecord","homeRecord","awayPoster","homePoster","awayInitial","homeInitial","awayScore","homeScore","network","at","eventTitle"]
slot[field]={}
end for
game={homeFirst:true,start:"2026-12-18T18:00:00Z",state:"in",networks:["Fixture"],home:{n:"Home",record:"8-2",score:"3",logo:"https://home.test/logo.png"},away:{n:"Away",record:"4-6",score:"1",logo:"https://away.test/logo.png"}}
Sp_BindGame(slot,{id:"football",game:game},0,0)
if slot.away.text<>"Home" or slot.home.text<>"Away" or slot.at.text<>"v" then print "FAIL home-first render"
if slot.awayScore.text<>"3" or slot.homeScore.text<>"1" then print "FAIL home-first scores"
if slot.awayRecord.text<>"8-2" or slot.homeRecord.text<>"4-6" then print "FAIL home-first records"
if slot.awayPoster.uri<>"https://home.test/logo.png" or slot.homePoster.uri<>"https://away.test/logo.png" then print "FAIL home-first logos"
game.homeFirst=false
m.cfg.hideScores=true
Sp_BindGame(slot,{id:"basketball",game:game},0,0)
if slot.away.text<>"Away" or slot.home.text<>"Home" or slot.at.text<>"@" then print "FAIL recycled away-first render"
if slot.awayScore.text<>"" or slot.homeScore.text<>"" then print "FAIL recycled hidden scores"
print "Sports view layout checks passed"
end sub
sub paint()
end sub
sub Sp_Image(poster,uri)
poster.uri=uri
end sub
'''
with tempfile.TemporaryDirectory(prefix="rooster-sports-layout-") as folder:
    runner=Path(folder,"main.brs")
    runner.write_text(cases+helpers,encoding="utf8")
    result=subprocess.run([shutil.which("brs") or "brs",str(root/"components/CalendarDates.brs"),str(runner)],capture_output=True,text=True)
    output=result.stdout+result.stderr
    print(output)
    if result.returncode or "FAIL" in output or "Sports view layout checks passed" not in output:
        raise SystemExit("Sports layout checks failed")
