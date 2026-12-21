"""Instrument a copy of a built channel for browser Calendar behavior checks."""
from pathlib import Path
import sys
import os
import zipfile

source, destination = map(Path, sys.argv[1:3])
with zipfile.ZipFile(source) as original, zipfile.ZipFile(destination, "w", zipfile.ZIP_DEFLATED) as output:
    for name in original.namelist():
        data = original.read(name)
        if name == 'components/CalendarChannelUi.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            needle='    m.sheet.visible=false : m.sheet.setFocus(false) : m.sheetHandler=""'
            assert text.count(needle)==1
            text=text.replace(needle,'    print "CALCHANNEL_READY ";FormatJson({matched:type(result.calendarChannel)="roAssociativeArray"})\n'+needle)
            data=text.encode('utf8')
        if name == "components/views/ProgrammeCalendar.brs":
            text = data.decode("utf8")
            marker = '    m.top.findNode("dateBadge").visible=m.mode="agenda" and m.tab<>"following"'
            assert marker in text
            text = text.replace(marker, marker + '\n    focusRects=[]\n    for each slot in m.cards\n        if slot.group.visible and slot.ring.visible then focusRects.Push(slot.group.boundingRect())\n    end for\n    score=""\n    if type(m.cards[0].sportScores)="roArray" then score=m.cards[0].sportScores[0].text\n    print "CALSTATE " + FormatJson({active:m.top.visible, mode:m.mode, tab:m.tab, kind:m.kind, button:m.button, filter:m.kindButton, selected:m.selected, year:m.year, month:m.monthNumber, zone:m.zone, entry:m.entry, first:m.first, count:m.indices.Count(), entries:m.entries.Count(), firstTitle:m.cards[0].title.text, lastTitle:m.cards[5].title.text, cards:m.cards.Count(), weekDay:m.weekDay, weekEntry:m.weekEntry,scoresHidden:m.top.hideScores,firstScore:score,focusRects:focusRects})')
            data = text.encode("utf8")
            if os.environ.get("ROKU_CALENDAR_PRIVACY_CHECK") == "1":
                marker='    m.top.findNode("dateBadge").visible=m.mode="agenda" and m.tab<>"following"'
                probe='''
    privateRows=[] : privateCards=[]
    for each entry in m.entries
        if entry.type="episode" then privateRows.Push({season:entry.season,episode:entry.episode,episodeTitle:entry.episodeTitle,summary:entry.summary,background:entry.background,watched:entry.watched,spoiler:entry.spoiler})
    end for
    for each card in m.cards
        if card.group.visible then privateCards.Push({text:card.subtitle.text,image:card.poster.uri})
    end for
    for each row in m.rows
        if row.group.visible then privateCards.Push({text:row.label.text,image:""})
    end for
    print "CALPRIVATE ";FormatJson({rows:privateRows,cards:privateCards,hero:m.top.findNode("heroEpisode").text,summary:m.top.findNode("heroSummary").text,art:m.top.findNode("heroArt").uri})
'''
                data=text.replace(marker,marker+probe).encode("utf8")
        if name == "components/CalendarFeedUi.brs" and os.environ.get("ROKU_CALENDAR_REMOVE_AIRING_CHECK") == "1":
            text=data.decode("utf8").replace("\r\n","\n")
            marker='    result = task.result'
            assert text.count(marker)==2
            text=text.replace(marker,marker+'\n    print "CALAIRFEED ";FormatJson({ok:result.ok,id:result.id,count:result.entries.Count(),profile:result.profile,scope:result.scope})',1)
            marker='    if result.scope <> state.scope or state.scope <> Rs_PrefScope() or result.profile <> Iptv_Pid() or m.nav.chosen <> "calendar" then return'
            assert text.count(marker)==1
            text=text.replace(marker,'    print "CALAIRGUARD ";FormatJson({requestProfile:result.profile,currentProfile:Iptv_Pid(),scopeMatch:result.scope=state.scope,currentScopeMatch:state.scope=Rs_PrefScope(),nav:m.nav.chosen})\n'+marker)
            data=text.encode("utf8")
        if name == "components/LiveUi.brs":
            text=data.decode("utf8").replace("\r\n","\n")
            marker='    if entry.type="game"\n'
            assert text.count(marker)==1
            text=text.replace(marker,marker+'        print "CALGAMEDETAIL " + FormatJson({title:entry.game.title})\n')
            marker='    else if action = "watch"'
            assert text.count(marker)==1
            data=text.replace(marker,marker+'\n        print "CALWATCH " + FormatJson({on:ev.on})').encode("utf8")
            if os.environ.get("ROKU_CALENDAR_SPORTS_CHECK") == "1":
                text=data.decode("utf8")
                marker='    m.calendar.hideScores=Bool_Of(St_Get("sportsHideScores_"+Rs_EventPreferenceScope(),false),false)'
                assert text.count(marker)==1
                data=text.replace(marker,'    St_Set("sportsHideScores_"+Rs_EventPreferenceScope(),true)\n'+marker).encode("utf8")
        if name == "components/CalendarFeedUi.brs" and os.environ.get("ROKU_CALENDAR_PRIVACY_CHECK") == "1":
            text=data.decode("utf8").replace("\r\n","\n")
            start=text.index('sub CalendarFeedReady(event as object)')
            end=text.index('\nend sub',start)
            part=text[start:end]
            marker='    result = task.result'
            assert part.count(marker)==1
            part=part.replace(marker,marker+'\n    count=-1 : if type(result.entries)="roArray" then count=result.entries.Count()\n    print "CALFEED ";FormatJson({id:result.id,ok:result.ok,count:count,error:result.error})')
            data=(text[:start]+part+text[end:]).encode("utf8")
        if name == "components/Sheet.brs":
            text=data.decode("utf8").replace("\r\n","\n")
            marker='    m.sheet.setFocus(true)'
            assert text.count(marker)==1
            data=text.replace(marker,marker+'\n    print "CALSHEET " + FormatJson({handler:handler,config:cfg})').encode("utf8")
        if name == "components/views/ActionSheet.brs":
            text=data.decode("utf8").replace("\r\n","\n")
            marker='    m.top.focusIndex = m.index'
            assert text.count(marker)==1
            data=text.replace(marker,marker+'\n    print "CALFOCUS ";m.index').encode("utf8")
        if name == "source/main.brs" and os.environ.get("ROKU_TEST_BASE_SCENE") == "1":
            text=data.decode("utf8")
            needle='    scene = screen.CreateScene(sceneName)'
            assert text.count(needle)==1
            data=text.replace(needle,'    scene = screen.CreateScene("MainSceneBase")').encode("utf8")
        output.writestr(name, data)
