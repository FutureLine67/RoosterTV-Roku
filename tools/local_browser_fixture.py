"""Observe a copy of the packaged Local view; keep production code uninstrumented."""
from pathlib import Path
import os, zipfile
root=Path(__file__).resolve().parents[1]
source=Path(os.environ.get('ROKU_LOCAL_SOURCE') or root/'dist/roostertv-roku-store-candidate.zip')
output=Path(os.environ['TEMP'],'rooster-local-fixture.zip')
with zipfile.ZipFile(source) as original, zipfile.ZipFile(output,'w',zipfile.ZIP_DEFLATED) as target:
    for name in original.namelist():
        data=original.read(name)
        if name=='components/views/LocalStationsView.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            init_end=text.index('\nend sub',text.index('sub init()'))
            text=text[:init_end]+'\n    probe=m.top.createChild("Timer") : probe.duration=0.2 : probe.repeat=true\n    probe.observeField("fire","Local_TestObserve") : probe.control="start"\n'+text[init_end:]
            start=text.index('sub paint()'); end=text.index('\nend sub',start)
            observation='''
    if m.top.visible and m.top.isInFocusChain()
        posters=0
        for each slot in m.rows
            if slot.group.visible and slot.logo.uri<>"" then posters++
        end for
        print "LOCAL_STATE ";FormatJson({config:m.cfg,index:m.index,first:m.first,focus:m.top.focusId,pool:m.rows.Count(),posters:posters})
    end if'''
            text=text[:end]+observation+text[end:]+'\nsub Local_TestObserve()\n'+observation+'\nend sub\n'
            if os.environ.get('ROKU_LOCAL_TRACE')=='1':
                text=text.replace('function onKeyEvent(key as string,press as boolean) as boolean','function onKeyEvent(key as string,press as boolean) as boolean\n    print "LOCAL_KEY ";FormatJson({key:key,press:press,focus:m.top.focusId})')
            data=text.encode('utf8')
        if name=='components/views/NavRail.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            end=text.index('\nend sub',text.index('sub init()'))
            text=text[:end]+'\n    navProbe=m.top.createChild("Timer") : navProbe.duration=0.1 : navProbe.repeat=true\n    navProbe.observeField("fire","Local_TestNav") : navProbe.control="start"\n    m.localTestNavSignature=""\n'+text[end:]
            text+='''
sub Local_TestNav()
    ids=[]
    for each row in m.defs
        ids.Push(row.id)
    end for
    signature=FormatJson({index:m.index,focused:m.top.isInFocusChain(),ids:ids})
    if signature<>m.localTestNavSignature
        print "LOCAL_NAV_STATE ";signature
        m.localTestNavSignature=signature
    end if
end sub
'''
            data=text.encode('utf8')
        if name=='components/MainScene.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            marker='sub showKeyboard(kind as string, title as string, text as string, data as object)'
            assert text.count(marker)==1
            text=text.replace(marker,marker+'\n    if kind="localSearch" then handleKeyboard(kind,"Search Feed",data) : return')
            if os.environ.get('ROKU_LOCAL_TRACE')=='1':
                text=text.replace('sub onNavChosen()','sub onNavChosen()\n    print "LOCAL_NAV ";m.nav.chosen')
                text=text.replace('    if changed then Local_Reset()','    if changed then print "LOCAL_PROFILECHANGE"\n    if changed then Local_Reset()')
            data=text.encode('utf8')
        if name=='components/LocalTVUi.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('    m.local=invalid : m.localReturn=false : m.localPlayed=false','    m.local=invalid : m.localReturn=false : m.localPlayed=false\n    print "LOCAL_RELEASE"')
            if os.environ.get('ROKU_LOCAL_TRACE')=='1':
                text=text.replace('sub Local_Play(key as string)','sub Local_Play(key as string)\n    print "LOCAL_PLAY ";FormatJson({key:key,profile:Iptv_Pid(),owned:Local_Owned()})')
                text=text.replace('sub onLocalChosen(event as object)','sub onLocalChosen(event as object)\n    if m.localView<>invalid then print "LOCAL_CHOICE ";FormatJson({choice:m.localView.chosen,owned:Local_Owned(),profile:Iptv_Pid()})')
            data=text.encode('utf8')
        if name=='components/LocalDiscovery.brs' and os.environ.get('ROKU_LOCAL_TRACE')=='1':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('    state=LocalDiscovery_New(p) : failures=0 : completed=0','    print "LOCAL_DISCOVERY_START ";FormatJson({owned:LocalDiscovery_Owned(p),profile:p.profile,pid:Iptv_Pid()})\n    state=LocalDiscovery_New(p) : failures=0 : completed=0')
            text=text.replace('    if transfer.AsyncGetToFile(path)','    print "LOCAL_FETCH_START ";FormatJson({account:account,owned:LocalDiscovery_Owned(p)})\n    if transfer.AsyncGetToFile(path)')
            text=text.replace('    ok=code>=200','    print "LOCAL_FETCH_END ";FormatJson({code:code,elapsed:clock.TotalMilliseconds(),owned:LocalDiscovery_Owned(p),info:info})\n    ok=code>=200')
            text=text.replace('    DeleteFile(reply.path)\n    return {ok:reply.ok','    print "LOCAL_JSON ";FormatJson({ok:reply.ok,kind:type(data)})\n    DeleteFile(reply.path)\n    return {ok:reply.ok')
            data=text.encode('utf8')
        if name=='components/LiveUi.brs':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('    else if action = "watch"','    else if action = "watch"\n        print "LOCAL_WATCH ";FormatJson({on:ev.on,returning:m.localReturn,played:m.localPlayed,owned:Local_Owned(),page:m.page})')
            data=text.encode('utf8')
        if name=='components/views/LiveWatch.brs' and os.environ.get('ROKU_LOCAL_TRACE')=='1':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('function Watch_Key(key as string) as boolean','function Watch_Key(key as string) as boolean\n    print "LOCAL_WATCHKEY ";FormatJson({key:key,mode:m.mode,bar:m.bar.visible,overlay:m.ovOpen})')
            data=text.encode('utf8')
        if name=='components/views/LiveScreen.brs' and os.environ.get('ROKU_LOCAL_TRACE')=='1':
            text=data.decode('utf8').replace('\r\n','\n')
            text=text.replace('sub Live_PlayKey(key as string)','sub Live_PlayKey(key as string)\n    print "LOCAL_LIVEPLAY ";FormatJson({key:key,loaded:m.loaded,profile:St_ActiveProfile().id,channels:m.all.Count()})')
            data=text.encode('utf8')
        if name=='source/main.brs' and os.environ.get('ROKU_TEST_BASE_SCENE')=='1':
            text=data.decode('utf8');marker='    scene = screen.CreateScene(sceneName)';assert text.count(marker)==1
            data=text.replace(marker,'    scene = screen.CreateScene("MainSceneBase")').encode('utf8')
        target.writestr(name,data)
print(output)
