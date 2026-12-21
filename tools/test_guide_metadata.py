"""Run the production Guide metadata parser in the BrightScript interpreter."""
from pathlib import Path
import re, shutil, subprocess, tempfile

root=Path(__file__).resolve().parents[1]
source=(root/'components/Iptv.brs').read_text(encoding='utf8')
util=(root/'components/Util.brs').read_text(encoding='utf8')
helpers='\n'.join(re.search(r'(?ms)^function '+name+r'\(.*?^end function',util).group() for name in ['IsStr','Str_Of','ToInt'])
view=(root/'components/views/LiveScreen.brs').read_text(encoding='utf8')
helpers+='\n'+re.search(r'(?ms)^sub onArtImg\(.*?^end sub',view).group()+'\n'+re.search(r'(?ms)^sub onGroupDone\(.*?^end sub',view).group()
runner=r'''
sub Main()
 row={start_timestamp:100,stop_timestamp:200,title:"Test show",description:"Programme description",category:"Drama",episode_num:"S2E5",cover:"https://fixture.test/poster.png"}
 parsed=Iptv_ShortParse(FormatJson({epg_listings:[row]}),10,0)
 if parsed.Count()<>1 then print "FAIL valid programme missing" : return
 p=parsed[0]
 if p.t<>"Test show" or p.d<>"Programme description" or p.a<>110 then print "FAIL original text/time behavior"
 if p.c<>"Drama" or p.e<>"S2E5" or p.i<>"https://fixture.test/poster.png" then print "FAIL Xtream metadata discarded"
 if Iptv_XmltvEp("1.4.")<>"S2E5" then print "FAIL Android episode format"
 if Iptv_XmltvEp("1/10.4/20.")<>"S2E5" then print "FAIL XMLTV episode totals"
 if Iptv_XmltvEp("bad.4.")<>"" or Iptv_XmltvEp("-1.4.")<>"" then print "FAIL malformed episode accepted"
 xml="<episode-num system='xmltv_ns'>1.4.</episode-num><episode-num system='onscreen'><![CDATA[S2E5 Finale]]></episode-num>"
 if Iptv_GuideEpisode(xml)<>"S2E5 Finale" then print "FAIL onscreen episode priority"
 if Iptv_GuideEpisode("<episode-num system='xmltv_ns'>1.4.</episode-num>")<>"S2E5" then print "FAIL XMLTV system conversion"
 if Iptv_GuideEpisode("<episode-num system='dd_progid'>EP1234.0001</episode-num>")<>"" then print "FAIL provider programme ID shown as episode"
 if Iptv_GuideEpisode("<episode-num system='onscreen'>Season 2 &amp; finale</episode-num>")<>"Season 2 & finale" then print "FAIL episode entity decode"
 row.cover="file:///tmp/poster.png" : row.icon="https://fixture.test/fallback.png"
 row.category=String(150,"c") : row.episode_num=String(100,"e")
 row.title=String(600,"t")+" end" : row.description=String(400,"d")+" end"
 p=Iptv_ShortParse(FormatJson({epg_listings:[row]}),0,0)[0]
 if Len(p.t)<>512 or Len(p.d)<>320 or Len(p.c)<>128 or Len(p.e)<>80 then print "FAIL metadata limits"
 if p.i<>row.icon then print "FAIL artwork fallback"
 for each url in ["javascript:bad","https://user:password@fixture.test/image","https://fixture.test/"+String(2048,"x"),"https://fixture.test/"+Chr(10)+"image"]
  if Iptv_GuideArtwork(url)<>"" then print "FAIL invalid artwork retained"
 end for
 row.stop_timestamp=100
 if Iptv_ShortParse(FormatJson({epg_listings:[row]}),0,0).Count()<>0 then print "FAIL invalid time range retained"
 lists=[{id:"acct_one",type:"xtream",acct:"one"},{id:"acct_one:child",type:"xtream",acct:"child"},{id:"local",type:"xtream",server:"https://provider.test",user:"fixture",pass:"fixture"}]
 job=Iptv_ShortTarget({key:"acct_one:child:42",id:"guide42"},lists)
 if not job.account or job.id<>"guide42" or Instr(1,job.url,"playlistId=child&kind=xtream&action=get_short_epg&stream_id=42&limit=12")=0 then print "FAIL account EPG identity"
 job=Iptv_ShortTarget({key:"local:9",id:"g9"},lists)
 if job.account or Instr(1,job.url,"https://provider.test/player_api.php?")<>1 or Instr(1,job.url,"stream_id=9&limit=12")=0 then print "FAIL local EPG route"
 if Iptv_ShortTarget({key:"unknown:1",id:"x"},lists)<>invalid then print "FAIL unknown playlist route"
 if Iptv_ShortTarget({key:"acct_one:",id:"x"},lists)<>invalid then print "FAIL empty stream ID"
 m.global={setField:NoOp} : m.artEpg=true : m.artBad={} : m.artLogo={visible:false}
 m.artImg={uri:"https://fixture.test/wide.png",loadStatus:"ready",bitmapWidth:1920,bitmapHeight:1080,visible:true}
 onArtImg()
 if not m.artImg.visible or m.artBad.Count()<>0 then print "FAIL valid landscape artwork discarded"
 m.artImg.bitmapWidth=80 : m.artImg.bitmapHeight=120
 onArtImg()
 if not m.artImg.visible then print "FAIL small valid poster discarded"
 m.artImg.loadStatus="failed" : onArtImg()
 if m.artImg.visible or not m.artLogo.visible then print "FAIL failed artwork fallback"
 m.loadTask={isSameNode:SameTask,same:true} : m.same=true : m.queued=false : m.requests=0 : m.all=[1]
 m.epgLoading=true : m.epgReady=false
 onGroupDone({getRoSGNode:EventNode,task:m.loadTask})
 if m.epgLoading or not m.epgReady or m.requests<>1 then print "FAIL category EPG gate never released"
 m.loadTask.same=false : onGroupDone({getRoSGNode:EventNode,task:m.loadTask})
 if m.requests<>1 then print "FAIL stale category requested EPG"
 m.loadTask.same=true : m.queued=true : onGroupDone({getRoSGNode:EventNode,task:m.loadTask})
 if m.requests<>1 then print "FAIL queued refresh requested stale EPG"
 print "Roku Guide metadata checks passed"
end sub
function Rs_Base() as string
 return "https://account.test"
end function
function SameTask(task as object) as boolean
 return m.same
end function
function EventNode() as object
 return m.task
end function
function Live_RunQueuedRefresh() as boolean
 return m.queued
end function
sub Live_AskGuide()
 m.requests++
 if m.epgLoading then print "FAIL Guide requested before category EPG gate released"
end sub
sub Live_Render()
end sub
sub NoOp(name as string,value as dynamic)
end sub
'''
with tempfile.TemporaryDirectory(prefix='rooster-guide-metadata-') as folder:
    p=Path(folder,'main.brs');p.write_text(helpers+'\n'+runner,encoding='utf8')
    result=subprocess.run([shutil.which('brs') or 'brs',str(root/'components/Iptv.brs'),str(p)],capture_output=True,text=True)
    output=result.stdout+result.stderr;print(output)
    if result.returncode or 'FAIL' in output or 'metadata checks passed' not in output:raise SystemExit('Guide metadata checks failed')
