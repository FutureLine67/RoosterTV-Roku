"""Android seen/spoiler rules and bounded profile history, using production reducers."""
from pathlib import Path
import re,shutil,subprocess,tempfile
root=Path(__file__).resolve().parents[1]
read=re.search(r'(?ms)^function CalSeen_Read\(.*?^end function',(root/'components/CalendarHistory.brs').read_text(encoding='utf-8')).group()
runner=r'''
sub Main()
    state=CalSeen_Local([{content_id:"tt1",content_type:"series",season:2,episode:3,progress_percent:10}],{})
    vectors=[[1,9,true,false],[2,2,true,false],[2,3,false,false],[2,4,false,false],[2,5,false,true],[3,1,false,false],[3,2,false,true],[4,1,false,true]]
    for each vector in vectors
        row=Episode(vector[0],vector[1]) : result=CalSeen_Private(row,state,true)
        if result.watched<>vector[2] or result.spoiler<>vector[3] then print "FAIL Android seen vector ";FormatJson(vector)
    end for
    raw=Episode(2,5) : hidden=CalSeen_Private(raw,state,true)
    if hidden.episodeTitle<>"" or hidden.summary<>"" or hidden.background<>"series-art" then print "FAIL Calendar spoiler fields"
    if raw.episodeTitle<>"Later reveal" or raw.background<>"episode-still" then print "FAIL mutated cached metadata"
    if CalSeen_Private(raw,state,false).episodeTitle<>"Later reveal" then print "FAIL disabled spoiler control"
    if not CalSeen_Private(raw,invalid,true).spoiler or CalSeen_Private(raw,CalSeen_Empty(),true).spoiler then print "FAIL pending versus known empty history"
    if not CalSeen_Completed({progress_percent:90}) or CalSeen_Completed({source:"simkl_playback",progress_percent:99}) then print "FAIL completion rules"
    if CalSeen_Completed({position:0,duration:0}) then print "FAIL zero duration"
    if not CalSeen_Completed({position:90,duration:100}) then print "FAIL legacy progress ratio"
    marks=CalSeen_Empty() : marks["tmdb:42:2:1"]={k:"series"} : marks["film"]={k:"movie"}
    watched=CalSeen_Local([],marks)
    item=Episode(2,1) : item.content="tmdb:42"
    if not CalSeen_Private(item,watched,true).watched then print "FAIL colon content identity"
    if not CalSeen_Private({id:"film-date",content:"film",type:"movie"},watched,true).watched then print "FAIL movie history mark"
    if CalSeen_Private({id:"saved",type:"airing",calendarChannel:"fixture|id|film"},watched,true).watched then print "FAIL saved Guide movie history"
    m.signed=true : m.calls=[] : m.bad=false : m.huge=false : m.long=false
    m.progress=[{content_id:"tt1",content_type:"series",season:2,episode:9,progress_percent:10,profile_id:2},{content_id:"tt1",content_type:"series",season:9,episode:9,progress_percent:100,profile_id:3}]
    m.watched=[{content_id:"tt1",content_type:"series",season:2,episode:9,profile_id:2}]
    m.ops=[{op:"del",id:"tt1",season:2,episode:9}] : m.drops=[]
    result=CalSeen_Read({profile:"p2",scope:"fixture"})
    if not result.ok or m.calls.Count()<>2 then print "FAIL bounded history reads"
    if CalSeen_Private(Episode(2,9),result.state,true).watched then print "FAIL pending unwatch operation"
    if CalSeen_Private(Episode(2,10),result.state,true).spoiler then print "FAIL foreign profile history"
    m.bad=true
    if CalSeen_Read({profile:"p2",scope:"fixture"}).ok then print "FAIL failed history accepted"
    m.bad=false : m.huge=true
    if CalSeen_Read({profile:"p2",scope:"fixture"}).ok then print "FAIL progress row bound"
    m.huge=false : m.long=true : m.calls=[]
    if CalSeen_Read({profile:"p2",scope:"fixture"}).ok or m.calls.Count()<>7 then print "FAIL history paging bound"
    print "Calendar seen positions, spoiler privacy, pending operations, profile guards and history bounds passed"
end sub
function Episode(season as integer,episode as integer) as object
    return {id:"ep|tt1|"+season.ToStr()+"|"+episode.ToStr(),content:"tt1",type:"episode",season:season,episode:episode,episodeTitle:"Later reveal",summary:"Secret plot",background:"episode-still",seriesArtwork:"series-art",poster:"series-poster"}
end function
function St_Progress() as object
    return []
end function
function St_Watched() as object
    return {}
end function
function St_ReadFile(name as string) as dynamic
    if Left(name,8)="watchops" then return m.ops
    return m.drops
end function
function St_WatchedKey(id as string,season as dynamic,episode as dynamic) as string
    if season<>invalid and episode<>invalid then return id+":"+season.ToStr()+":"+episode.ToStr()
    return id
end function
function Rs_ProfileIndex() as integer
    return 2
end function
function Rs_SignedIn() as boolean
    return m.signed
end function
function CalSeen_Rpc(name as string,body as object,p as object) as object
    m.calls.Push(name)
    if m.bad then return {ok:false,rows:invalid}
    if name="sync_pull_watch_progress"
        if m.huge
            rows=[]
            for i=0 to 5000
                rows.Push({})
            end for
            return {ok:true,rows:rows}
        end if
        return {ok:true,rows:m.progress}
    end if
    if body.p_profile_id<>2 or body.p_page>6 or body.p_page_size<>900 then print "FAIL history request scope"
    if m.long
        rows=[]
        for i=0 to 899
            rows.Push(m.watched[0])
        end for
        return {ok:true,rows:rows}
    end if
    return {ok:true,rows:m.watched}
end function
'''
with tempfile.TemporaryDirectory(prefix='rooster-calendar-seen-') as folder:
    script=Path(folder,'main.brs');script.write_text(read+'\n'+runner,encoding='utf-8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/CalendarDates.brs'),str(root/'components/CalendarSeen.brs'),str(script)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'history bounds passed' not in output:raise SystemExit('Calendar seen models failed')
