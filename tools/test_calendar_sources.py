"""Exercise production episode-date selection without a device or account."""
from pathlib import Path
import subprocess, tempfile, shutil, re

root = Path(__file__).resolve().parents[1]
source = (root / 'components/CalendarSources.brs').read_text()
# The only substitute is the network boundary; date and episode models are real.
source = re.sub(r'(?ms)^function Cal_MazeRead\(.*?^end function', '', source)
utilities=(root/'components/Util.brs').read_text(encoding='utf8')
source+='\n'+'\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',utilities).group() for name in ['IsStr','Str_Of','ToInt'])
ui=(root/'components/CalendarFeedUi.brs').read_text(encoding='utf8')
source+='\n'+re.search(r'(?ms)^function CalendarPlaySelection\(.*?^end function',ui).group()
playback=(root/'components/Playback.brs').read_text(encoding='utf8')
source+='\n'+re.search(r'(?ms)^sub playMain\(.*?^end sub',playback).group()
runner = r'''
sub Main()
    now = 1797613200
    follows = [{id:"tt12345",type:"series",name:"Bell"},{id:"movie",type:"movie",name:"Movie"}]
    library = [{id:"tt12345",type:"series",name:"Duplicate"},{id:"tt67890",type:"tv",name:"Library"}]
    progress = [{metaId:"tt33333",kind:"series",updated:now,name:"Watching"},{metaId:"tt44444",kind:"series",updated:1}]
    seeds = Cal_Targets(follows,library,progress,now)
    if seeds.Count()<>4 or seeds[0].name<>"Bell" or seeds[2].id<>"tt33333" or seeds[3].reason<>"Library" then print "FAIL target order/dedup"
    for i=0 to 199
        library.Push({id:"tt"+i.ToStr(),type:"series"})
    end for
    if Cal_Targets(follows,library,[],now).Count()<>150 then print "FAIL target bound"
    m.show={id:42,name:"Fixture",externals:{imdb:"tt12345"},webChannel:{name:"Streaming"},image:{medium:"poster"}}
    m.episodes=[{season:2,number:1,airstamp:"2026-12-18T21:00:00Z",name:"First",summary:"<p>Test &amp; summary</p>",runtime:45},{season:2,number:invalid,airdate:"2026-12-18"}]
    m.calls=[]
    result=Cal_MazeSchedule(seeds[0],now)
    if not result.ok or result.entries.Count()<>1 then print "FAIL episode source"
    item=result.entries[0]
    if item.content<>"tt12345" or item.season<>2 or item.episode<>1 or item.channel<>"Streaming" or not item.streaming then print "FAIL episode metadata"
    if item.time<>1797627600 or item.summary<>"Test & summary" or item.tags[0]<>"Season premiere" then print "FAIL date/summary/tags"
    if m.calls.Count()<>3 or m.calls[2]<>"/seasons/7/episodes" then print "FAIL bounded endpoint selection"
    m.show.externals.imdb="tt99999"
    if Cal_MazeSchedule(seeds[0],now).entries.Count()<>0 then print "FAIL identity check"
    many=[]
    for i=1 to 200
        many.Push({season:2,number:i,airstamp:"2026-12-18T21:00:00Z"})
    end for
    m.show.externals.imdb="tt12345" : m.episodes=many
    if Cal_MazeSchedule(seeds[0],now).entries.Count()<>60 then print "FAIL episode bound"
    seasons=Cal_LastSeasons([{id:1,premiereDate:"2020-01-01",endDate:"2020-02-01"},{id:2,premiereDate:"2026-11-01"},{id:3,premiereDate:"2026-12-01"},{id:4,premiereDate:"2027-01-01"},{id:5,premiereDate:"2030-01-01"}],now)
    if seasons.Count()<>2 or seasons[0].id<>3 or seasons[1].id<>4 then print "FAIL season window"
    m.calls=[]
    m.episodes=[{season:2,number:1,airstamp:"2026-12-18T21:00:00Z",show:m.show}]
    airing=Cal_MazeAiring("2026-12-18","US")
    if not airing.ok or airing.entries.Count()<>1 or m.calls.Count()<>3 then print "FAIL independent daily feeds/dedup"
    if m.calls[2]<>"/schedule/web?country=&date=2026-12-18" then print "FAIL global streaming endpoint"
    if Cal_MazeAiring("bad","US").ok or Cal_MazeAiring("2026-12-18","bad").ok then print "FAIL daily input validation"
    m.ctx={calendarVideo:"iptvs:fixture~2026:2:8",calendarLabel:"Episode 8",seasons:[{season:2,episodes:[{id:"canonical-episode",season:2,episode:8}]}]}
    playMain()
    if m.picked<>"canonical-episode" or m.ctx.calendarVideo<>"iptvs:fixture~2026:2:8" then print "FAIL exact provider episode selection"
    m.ctx.seasons=[] : m.streamCalls=0
    playMain()
    if m.video<>"iptvs:fixture~2026:2:8" or m.ctx.epSeason<>2 or m.ctx.epEpisode<>8 or m.streamCalls<>1 then print "FAIL exact episode fallback"
    m.ctx.calendarVideo=""
    if CalendarPlaySelection() then print "FAIL ordinary playback intercepted"
    print "Calendar public episode models passed"
end sub
function Cal_MazeRead(path as string) as object
    m.calls.Push(path)
    if Left(path,9)="/schedule" then return {ok:true,data:m.episodes}
    if Left(path,7)="/lookup" then return {ok:true,data:m.show}
    if path="/shows/42/seasons" then return {ok:true,data:[{id:7,premiereDate:"2026-12-01",episodeOrder:8}]}
    if path="/seasons/7/episodes" then return {ok:true,data:m.episodes}
    return {ok:false,data:invalid}
end function
sub sleep(milliseconds as integer)
    ' Interpreter has no device sleep; fixture responses are synchronous.
end sub
sub pickEpisodeVideo(group as object,row as object)
    m.picked=row.id : m.ctx.calendarVideo=""
end sub
sub setVideo(video as string,ids as object)
    m.video=video
end sub
sub fetchStreams()
    m.streamCalls++
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-calendar-source-') as folder:
    script=Path(folder,'main.brs');script.write_text(source+'\n'+runner)
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/CalendarDates.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'Calendar public episode models passed' not in output:
        raise SystemExit('Calendar public episode checks failed')
