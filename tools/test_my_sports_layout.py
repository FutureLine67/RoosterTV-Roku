"""Check followed-team row identity, filters and contextual standings."""
from pathlib import Path
import re,shutil,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+n+r'\(.*?^end function',util).group() for n in ['IsStr','Str_Of'])
view=(root/'components/views/MySportsView.brs').read_text(encoding='utf8')
helpers+='\n'+'\n'.join(re.search(r'(?ms)^function '+n+r'\(.*?^end function',view).group() for n in ['MS_Describe','MS_RowTarget','MS_Move','MS_Action','MS_TabStart'])
runner=r'''
sub Main()
    tabs=[]
    for i=0 to 29
        tabs.Push({width:64})
    end for
    if MS_TabStart(tabs,29,0,12,1600)<>18 then print "FAIL late toolbar control unreachable"
    if MS_TabStart(tabs,0,18,12,1600)<>0 then print "FAIL toolbar scroll back"
    for each tab in tabs
        tab.width=264
    end for
    if MS_TabStart(tabs,6,0,12,1600)<>2 then print "FAIL toolbar width bound"
    if MS_TabStart([],0,0,12,1600)<>0 then print "FAIL empty toolbar"
    teams=[{id:"one",team:"1",name:"First",league:{id:"hockey/nhl",sport:"Hockey"}},{id:"two",team:"2",name:"Second",league:{id:"hockey/nhl",sport:"Hockey"}},{id:"three",team:"1",name:"Baseball",league:{id:"baseball/mlb",sport:"Baseball"}}]
    game={eventKey:"hockey/nhl:match",league:"hockey/nhl",sport:"Hockey",state:"pre",away:{id:"1"},home:{id:"2"}}
    finished={eventKey:"baseball/mlb:old",league:"baseball/mlb",sport:"Baseball",state:"post",away:{id:"1"},home:{id:"9"}}
    rows=MySports_Rows([game,finished],teams,"all")
    if rows.rows.Count()<>4 or rows.rows[0].games.Count()<>1 then print "FAIL followed rows"
    if rows.rows[1].games[0].eventKey<>game.eventKey or rows.rows[2].games[0].eventKey<>game.eventKey then print "FAIL shared matchup"
    if rows.rows[3].games.Count()<>1 or rows.rows[3].games[0].eventKey<>finished.eventKey then print "FAIL same team id across leagues"
    hockey=MySports_Rows([game,finished],teams,"Hockey")
    if hockey.rows.Count()<>3 or hockey.hero.eventKey<>game.eventKey then print "FAIL sport filter"
    baseball=MySports_Rows([game,finished],teams,"Baseball")
    if baseball.rows.Count()<>1 or baseball.hero.eventKey<>finished.eventKey then print "FAIL completed hero fallback"
    empty=MySports_Rows([],teams,"Hockey")
    if empty.hero<>invalid or empty.rows.Count()<>2 or empty.rows[0].games.Count()<>0 then print "FAIL empty followed team"
    groups=[{name:"First division",rows:[{id:"0",name:"Ahead",stats:{}},{id:"1",name:"First",stats:{}}]},{name:"Second division",rows:[{id:"3",name:"Ahead",stats:{}},{id:"2",name:"Second",stats:{}}]}]
    context=MySports_Context(groups,game)
    if context.Count()<>4 or context[0].selected or not context[1].selected or not context[3].selected then print "FAIL contextual standings"
    unordered=[{id:"4",name:"Fourth",stats:{rank:{value:"4"}}},{id:"2",name:"Second",stats:{rank:{value:"2"}}},{id:"1",name:"First",stats:{rank:{value:"1"}}},{id:"3",name:"Third",stats:{rank:{value:"3"}}}]
    ordered=MySports_Ranked(unordered)
    if ordered[0].id<>"1" or ordered[3].id<>"4" or unordered[0].id<>"4" then print "FAIL provider rank order or source mutation"
    seeded=MySports_Ranked([{id:"2",name:"Second",stats:{playoffSeed:{value:"2"}}},{id:"1",name:"First",stats:{playoffSeed:{value:"1"}}}])
    if seeded[0].id<>"1" or seeded[1].rank<>2 then print "FAIL seed fallback"
    m.tabs=[{id:"my"},{id:"events"}] : m.footer=[{id:"teamsNext"},{id:"close"}]
    m.cfg={hero:game} : m.rows=[{games:[game,finished]},{games:[]},{games:[game]}]
    m.current="row:0:1"
    if MS_Move("down")<>"row:2:0" or MS_Move("up")<>"hero" or MS_Move("left")<>"row:0:0" then print "FAIL row navigation"
    if MS_Action(m.current)<>"event:"+finished.eventKey then print "FAIL exact game action"
    m.current="row:2:0"
    if MS_Move("down")<>"teamsNext" or MS_Move("left")<>"@nav" then print "FAIL footer and sidebar navigation"
    m.current="teamsNext"
    if MS_Move("up")<>"row:2:0" then print "FAIL footer return"
    m.rows=[] : m.cfg={hero:invalid} : m.current="my"
    if MS_Move("down")<>"teamsNext" then print "FAIL empty focus path"
    print "My Sports layout models passed"
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-my-sports-layout-') as folder:
    script=Path(folder,'main.brs');script.write_text(helpers+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/MySportsLayout.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'My Sports layout models passed' not in output:raise SystemExit('My Sports layout models failed')
