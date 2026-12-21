"""Observe packaged Guide behavior without adding instrumentation to releases."""
from pathlib import Path
import os, zipfile

root = Path(__file__).resolve().parents[1]
source = Path(os.environ.get('ROKU_GUIDE_SOURCE') or root/'dist/roostertv-roku-store-candidate.zip')
output = Path(os.environ['TEMP'], 'rooster-guide-fixture.zip')
with zipfile.ZipFile(source) as original, zipfile.ZipFile(output, 'w', zipfile.ZIP_DEFLATED) as target:
    for name in original.namelist():
        data = original.read(name)
        if name=='components/views/LiveHistoryUi.brs' and os.environ.get('ROKU_GUIDE_TRACE')=='1':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('    if result.ok','    print "GUIDEACCOUNT result ";FormatJson(result)\n    if result.ok',1)
            text=text.replace('    m.historyMapped=mapped','    m.historyMapped=mapped\n    print "GUIDEACCOUNT mapped ";FormatJson(mapped)')
            text=text.replace('    mapped=[] : lists=Iptv_Lists()','    mapped=[] : lists=Iptv_Lists()\n    traceLists=[] : for each item in lists : traceLists.Push({id:item.id,acct:item.acct}) : end for\n    print "GUIDEACCOUNT inputs ";FormatJson({count:m.all.Count(),lists:traceLists})')
            data=text.encode('utf8')
        if name == 'components/GuideCalendarUi.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            marker='        m.calendarPreferences=result.preferences : m.calendarPreferencesOwner=result.scope'
            assert text.count(marker)==1
            data=text.replace(marker,marker+'\n        print "GUIDECALWRITE completed"').encode('utf8')
        if name == 'components/views/LiveScreen.brs':
            text = data.decode('utf8').replace('\r\n', '\n')
            marker='    St_Set("iptvRecent_" + St_ActiveProfile().id, out)'
            assert text.count(marker)==1
            text=text.replace(marker,marker+'\n    print "GUIDEHISTORY ";FormatJson({key:key,count:out.Count()})')
            if os.environ.get('ROKU_GUIDE_TRACE') == '1':
                text=text.replace('sub Live_RecordPlayingHistory()', 'sub Live_RecordPlayingHistory()\n    print "GUIDEHISTORYCHECK ";FormatJson({mode:m.mode,active:m.top.active,state:m.video.state,owner:m.historyPid,profile:St_ActiveProfile().id,key:m.playingKey,saved:m.historyRecordedKey})')
                text = text.replace('function onKeyEvent(key as string, press as boolean) as boolean', 'function onKeyEvent(key as string, press as boolean) as boolean\n    print "GUIDEKEY ";FormatJson({key:key,press:press,zone:m.zone,mode:m.mode,loaded:m.loaded})')
                text = text.replace('sub onChannels_Run(event as object)', 'sub onChannels_Run(event as object)\n    print "GUIDECHANNEL start"')
                text = text.replace('        Live_StartLast()\n    end if\nend sub', '        Live_StartLast()\n    end if\n    print "GUIDECHANNEL end"\nend sub')
                text = text.replace('sub Live_Load(force as boolean)', 'sub Live_Load(force as boolean)\n    print "GUIDELOAD ";FormatJson({force:force,profile:St_ActiveProfile().id,loadedPid:m.loadedPid,loading:m.loading,queued:m.refreshQueued})')
                text = text.replace('    if m.loadedPid = pid then return false', '    print "GUIDEPROFILE ";FormatJson({pid:pid,loaded:m.loadedPid})\n    if m.loadedPid = pid then return false')
                text = text.replace('    r = task.channels', '    r = task.channels\n    print "GUIDEPACK ";FormatJson({count:r.count,group:m.groupIdx,lazy:m.lazy,cats:m.cats.Count()})')
            start = text.index('sub Live_Render()')
            end = text.index('\nend sub', start)
            text = text[:end] + '''
    railPool=0 : railIndex=-2 : railFirst=0
    if type(m.railNodes)="roArray" then railPool=m.railNodes.Count()
    if m.railSel<>invalid then railIndex=m.railSel
    if m.railTop<>invalid then railFirst=m.railTop
    print "GUIDESTATE ";FormatJson({active:m.top.active,loading:m.loading,zone:m.zone,mode:m.mode,group:m.groupIdx,groups:m.groups.Count(),count:m.view.Count(),favorites:m.favs.Count(),selected:m.sel,rowPool:m.rowNodes.Count(),rowX:m.rowNodes[0].g.translation[0],railPool:railPool,railIndex:railIndex,railFirst:railFirst,playing:m.playingKey,query:Str_Of(m.guideQuery),infoLine:m.infoLine.text,infoDesc:m.infoDesc.text,artUri:m.artImg.uri,artStatus:m.artImg.loadStatus,artVisible:m.artImg.visible,previewEnabled:Bool_Of(m.prefs.preview,true),previewFrame:m.previewFrame.visible,videoVisible:m.video.visible,infoWidth:m.infoW})
''' + text[end:]
            data = text.encode('utf8')
        if name == 'components/tasks/IptvTask.brs' and os.environ.get('ROKU_GUIDE_TRACE') == '1':
            text = data.decode('utf8').replace('\r\n','\n')
            text = text.replace('        m.top.channels = pack', '        print "GUIDETASK channels"\n        m.top.channels = pack\n        print "GUIDETASK handoff"')
            text = text.replace('        if Iptv_Stale()\n', '        print "GUIDETASK epgs ";FormatJson(epgs)\n        if Iptv_Stale()\n')
            data = text.encode('utf8')
        if name == 'components/MainScene.brs':
            text = data.decode('utf8').replace('\r\n', '\n')
            marker = 'sub showKeyboard(kind as string, title as string, text as string, data as object)'
            assert text.count(marker) == 1
            text = text.replace(marker, marker+'\n    if kind="guideSearch" then handleKeyboard(kind,"KSDK",data) : return')
            data = text.encode('utf8')
        if name == 'components/views/NavRail.brs':
            text = data.decode('utf8').replace('\r\n', '\n')
            start=text.index('sub Nav_Build()');end=text.index('\nend sub',start)
            text=text[:end]+'\n    print "GUIDE_NAV_ORDER ";FormatJson(m.defs)\n'+text[end:]
            if os.environ.get('ROKU_GUIDE_TRACE') == '1':
                start = text.index('sub paint()')
                end = text.index('\nend sub', start)
                text = text[:end] + '\n    if m.index<>invalid then print "GUIDENAV ";FormatJson({focused:m.top.isInFocusChain(),index:m.index,selected:m.defs[m.index].id})\n' + text[end:]
            data = text.encode('utf8')
        if name == 'components/Iptv.brs' and os.environ.get('ROKU_GUIDE_TRACE') == '1':
            text = data.decode('utf8').replace('\r\n', '\n')
            marker = 'function Iptv_GroupPack(lid as string, cat as string, name as string, acct as string) as object'
            text = text.replace(marker,marker+'\n    print "GUIDEGROUP ";FormatJson({lid:lid,cat:cat,lists:Iptv_All().Count()})')
            text = text.replace('    for each lst in Iptv_All()\n        if Str_Of(lst.id) = lid','    for each lst in Iptv_All()\n        print "GUIDELIST ";FormatJson({id:lst.id,kind:lst.type,owner:lst.owner,shared:lst.shared})\n        if Str_Of(lst.id) = lid')
            start=text.index(marker);end=text.index('\nend function',start)
            body=text[start:end].replace('j = ParseJson(r.body)','j = ParseJson(r.body)\n                print "GUIDERESP ";FormatJson({code:r.code,bytes:Len(r.body),kind:type(j),data:j})')
            text=text[:start]+body+text[end:]
            data = text.encode('utf8')
        if any(os.environ.get(key)=='1' for key in ['ROKU_GUIDE_CALENDAR_CHECK','ROKU_GUIDE_LAZY_CHECK','ROKU_GUIDE_PREVIEW_CHECK']):
            if name == 'components/views/LiveScreen.brs' and os.environ.get('ROKU_GUIDE_TRACE') == '1':
                text=data.decode('utf8').replace('\r\n','\n')
                marker='    if type(programme)<>"roAssociativeArray" then return invalid'
                assert text.count(marker)==1
                text=text.replace(marker,'    listIds=[] : for each source in Iptv_Lists() : listIds.Push({id:source.id,account:source.acct,epg:source.epg}) : end for\n    print "GUIDEAIR ";FormatJson({key:channel.k,guide:channel.e,programme:programme,now:Live_Now(),focus:m.focusT,lists:listIds})\n'+marker)
                data=text.encode('utf8')
            if name == 'components/Sheet.brs':
                text=data.decode('utf8').replace('\r\n','\n')
                marker='    m.sheet.setFocus(true)'
                assert text.count(marker)==1
                data=text.replace(marker,marker+'\n    print "GUIDESHEET ";FormatJson({handler:handler,config:cfg})').encode('utf8')
            if name == 'components/views/ActionSheet.brs':
                text=data.decode('utf8').replace('\r\n','\n')
                marker='    m.top.focusIndex = m.index'
                assert text.count(marker)==1
                data=text.replace(marker,marker+'\n    print "GUIDEFOCUS ";m.index').encode('utf8')
            if name == 'components/LiveUi.brs':
                text=data.decode('utf8').replace('\r\n','\n')
                marker='    else if action = "watch"'
                assert text.count(marker)==1
                data=text.replace(marker,marker+'\n        print "GUIDEWATCH ";FormatJson({on:ev.on})').encode('utf8')
            if name == 'components/views/ProgrammeCalendar.brs':
                text=data.decode('utf8').replace('\r\n','\n')
                marker='    m.fonts={}'
                assert text.count(marker)==1
                text=text.replace(marker,marker+'\n    observer=CreateObject("roSGNode","Timer") : observer.duration=0.2 : observer.repeat=true\n    observer.observeField("fire","GuideCalendarObserve") : m.top.appendChild(observer) : observer.control="START"')
                text+='\nsub GuideCalendarObserve()\n    if m.top.visible and m.top.isInFocusChain() then print "GUIDECALSTATE ";FormatJson({count:m.indices.Count(),entries:m.entries.Count(),kind:m.kind,entry:m.entry,title:m.cards[0].title.text})\nend sub\n'
                data=text.encode('utf8')
        if name == 'source/main.brs' and os.environ.get('ROKU_TEST_BASE_SCENE') == '1':
            text = data.decode('utf8')
            marker = '    scene = screen.CreateScene(sceneName)'
            assert text.count(marker) == 1
            data = text.replace(marker, '    scene = screen.CreateScene("MainSceneBase")').encode('utf8')
        target.writestr(name, data)
print(output)
