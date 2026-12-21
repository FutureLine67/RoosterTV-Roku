"""Instrument a test-only store ZIP to observe actual Sports game matches."""
from pathlib import Path
import os
import zipfile

root = Path(__file__).resolve().parents[1]
output = Path(os.environ["TEMP"], "rooster-sports-network-fixture.zip")
with zipfile.ZipFile(Path(os.environ.get("ROKU_SPORTS_SOURCE") or str(root / "dist/roostertv-roku-store-candidate.zip"))) as original, zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as target:
    for name in original.namelist():
        data = original.read(name)
        if name == "components/views/LiveScreen.brs":
            source=data.decode("utf8").replace("\r\n","\n")
            source=source.replace('    key=Str_Of(cmd.key)', '    print "HANDOFF refresh ";refresh\n    print "HANDOFF categories ";FormatJson(m.cats)\n    key=Str_Of(cmd.key)')
            source=source.replace('    m.lazy=Live_CategoryMode(lists,m.pendingCategory)', '    m.lazy=Live_CategoryMode(lists,m.pendingCategory)\n    print "HANDOFF load ";FormatJson({lazy:m.lazy,pending:m.pendingCategory})')
            source=source.replace('    r = task.result\n', '    r = task.result\n    print "HANDOFF result ";FormatJson(r)\n')
            source=source.replace('    Live_Unpack(r)', '    Live_Unpack(r)\n    print "HANDOFF keys ";FormatJson(m.allKeys)')
            source=source.replace('sub Live_CategoryUnavailable(owner as dynamic)', 'sub Live_CategoryUnavailable(owner as dynamic)\n    print "HANDOFF unavailable ";FormatJson(owner)')
            source=source.replace('sub Live_PlayKey(key as string)', 'sub Live_PlayKey(key as string)\n    print "HANDOFF play ";FormatJson({key:key,loaded:m.loaded,keys:m.allKeys,view:m.view})')
            data=source.encode("utf8")
        if name == "components/views/LiveWatch.brs":
            source=data.decode("utf8").replace("\r\n","\n")
            source=source.replace('sub Watch_Start()', 'sub Watch_Start()\n    print "HANDOFF watch ";FormatJson({key:m.playingKey,state:m.video.state,sel:m.sel})')
            data=source.encode("utf8")
        if name == "components/LiveUi.brs":
            source = data.decode("utf8").replace("\r\n","\n")
            needle = '    if type(res) = "roAssociativeArray" and type(res.matches) = "roArray"'
            assert source.count(needle) == 1
            source = source.replace(needle, '    print "SPORTS_MATCH ";FormatJson(res)\n' + needle)
            data = source.encode("utf8")
        if name == "components/SportsEventUi.brs":
            source=data.decode("utf8").replace("\r\n","\n")
            source=source.replace('    m.rsEventView=invalid', '    m.rsEventView=invalid\n    print "SPORTS_RELEASE"')
            source=source.replace('    m.area="nav"', '    print "SPORTS_NAV"\n    m.area="nav"')
            data=source.encode("utf8")
        if name == "components/Sheet.brs":
            source = data.decode("utf8").replace("\r\n","\n")
            needle = '    m.sheet.setFocus(true)'
            assert source.count(needle) == 1
            source = source.replace(needle, needle + '\n    print "SPORTS_SHEET ";FormatJson({handler:handler,config:cfg})')
            data = source.encode("utf8")
        if name == "components/views/ActionSheet.brs":
            source = data.decode("utf8").replace("\r\n","\n")
            needle = '    m.top.focusIndex = m.index'
            assert source.count(needle) == 1
            source = source.replace(needle, needle + '\n    print "SPORTS_FOCUS ";m.index')
            data = source.encode("utf8")
        if name == "components/views/MySportsView.brs":
            source=data.decode("utf8").replace("\r\n","\n")
            start=source.index("sub paint()")
            end=source.index("\nend sub",start)
            source=source[:end]+'''
    if m.top.visible and m.top.isInFocusChain()
        saved=m.current : graph=[] : nodes=[]
        nodes.Append(m.controls)
        nodes.Append(m.tabs)
        nodes.Push({id:"hero"})
        for r=0 to m.rows.Count()-1
            for c=0 to m.rows[r].games.Count()-1
                nodes.Push({id:"row:"+r.ToStr()+":"+c.ToStr()})
            end for
        end for
        for each node in nodes
            m.current=node.id
            graph.Push({id:node.id,up:MS_Move("up"),down:MS_Move("down"),left:MS_Move("left"),right:MS_Move("right")})
        end for
        m.current=saved
        config={}
        for each key in m.cfg
            if key<>"rows" then config[key]=m.cfg[key]
        end for
        config.rows=[]
        for each row in m.rows
            config.rows.Push({id:row.id,title:row.title,count:row.games.Count()})
        end for
        config.items=m.controls
        slots=[] : posters=0
        for each slot in m.cards
            if slot.group.visible
                slots.Push({id:slot.id,firstName:slot.sides[0].name.text,secondName:slot.sides[1].name.text,away:slot.sides[0].score.text,home:slot.sides[1].score.text})
                for each side in slot.sides
                    if side.logo.uri<>"" then posters++
                end for
            end if
        end for
        print "SPORTS_LAYOUT ";FormatJson({config:config,graph:graph,pool:m.cards.Count(),starts:m.starts,scroll:m.scroll})
        print "SPORTS_VIEW_FOCUS ";FormatJson({id:m.current,index:m.top.focusIndex,slots:slots,posters:posters})
    end if''' + source[end:]
            data=source.encode("utf8")
        if name == "components/views/SportsEventsView.brs":
            source = data.decode("utf8").replace("\r\n","\n")
            needle = "    paint()\nend sub\n\nfunction Sp_Current"
            assert source.count(needle) == 1
            graph = '''    savedCurrent=m.current
    graph=[]
    for each node in m.controls
        m.current=node.id
        graph.Push({id:node.id,up:Sp_Move("up"),down:Sp_Move("down"),left:Sp_Move("left"),right:Sp_Move("right")})
    end for
    m.current=savedCurrent
    print "SPORTS_LAYOUT ";FormatJson({config:m.cfg,graph:graph,rects:m.rects,rows:m.gridRows,pool:m.gameSlots.Count()})
'''
            source = source.replace(needle,graph+needle)
            start=source.index("sub paint()")
            end=source.index("\nend sub",start)
            source=source[:end]+'''
    if m.top.visible and m.top.isInFocusChain()
        slots=[] : posters=0
        for each slot in m.gameSlots
            if slot.group.visible
                slots.Push({id:slot.id,away:slot.awayScore.text,home:slot.homeScore.text,record:slot.awayRecord.text,time:slot.time.text,firstName:slot.away.text,secondName:slot.home.text,separator:slot.at.text,firstLogo:slot.awayPoster.uri,secondLogo:slot.homePoster.uri})
                if slot.awayPoster.uri<>"" then posters++
                if slot.homePoster.uri<>"" then posters++
                if slot.leaguePoster.uri<>"" then posters++
            end if
        end for
        print "SPORTS_VIEW_FOCUS ";FormatJson({id:m.current,index:m.top.focusIndex,slots:slots,posters:posters})
    end if'''+source[end:]
            data=source.encode("utf8")
        if name == "source/main.brs" and os.environ.get("ROKU_TEST_BASE_SCENE") == "1":
            source=data.decode("utf8")
            needle='    scene = screen.CreateScene(sceneName)'
            assert source.count(needle)==1
            data=source.replace(needle,'    scene = screen.CreateScene("MainSceneBase")').encode("utf8")
        target.writestr(name, data)
print(output)
