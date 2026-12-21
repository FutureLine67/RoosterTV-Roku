const discoveryCheck=process.env.ROKU_CALENDAR_DISCOVERY_CHECK==='1',categoryReads=[];let ticketChannel=null,holdCategory=false,releaseCategory,failCategory=false;const categoryCount=8,calendarResolutions=[];
const removeAiringCheck=process.env.ROKU_CALENDAR_REMOVE_AIRING_CHECK==='1';
const privacyCheck=process.env.ROKU_CALENDAR_PRIVACY_CHECK==="1",preferencesCheck=process.env.ROKU_CALENDAR_PREFERENCES_CHECK==="1"||privacyCheck||removeAiringCheck;let calendarSetupCache=null,calendarPutConflict=false,calendarPuts=0,sheetFocus=0,calendarStreamRequests=0;const preferenceErrors=[],privateStates=[];
const sportCheck=process.env.ROKU_CALENDAR_SPORTS_CHECK==="1";let calendarScheduleCalls=0,slowCalendarGame=false,gameDetails=0,watching=false,sheet=null;
const fs=require("fs"),http=require("http"),path=require("path"),{chromium}=require("playwright");
const eng=path.join(process.env.USERPROFILE,"node_modules/brs-engine");
const sg=path.join(process.env.USERPROFILE,"node_modules/brs-scenegraph");
require('node:child_process').execFileSync('python',[path.join(__dirname,'calendar_browser_fixture.py'),process.env.ROKU_CALENDAR_SOURCE||path.resolve(__dirname,'../dist/roostertv-roku-store-candidate.zip'),path.join(process.env.TEMP,'rooster-calendar-fixture.zip')],{stdio:'pipe'});
const resources={"/channel.zip":path.join(process.env.TEMP,"rooster-calendar-fixture.zip"),"/lib/brs-sg.js":path.join(sg,"lib/brs-sg.js"),"/assets/common.zip":path.join(sg,"assets/common.zip")};
const html='<body style="background:black;margin:0"><canvas id="display" width="1280" height="720"></canvas><video id="player" style="display:none"></video><script src="/lib/brs.api.js"></script>';
const server=http.createServer((req,res)=>{const u=req.url.split("?")[0];res.setHeader("Cross-Origin-Opener-Policy","same-origin");res.setHeader("Cross-Origin-Embedder-Policy","require-corp");if(u==="/"){res.setHeader("Content-Type","text/html");return res.end(html)} if(u==="/list.m3u"){console.log("served playlist");return res.end('#EXTM3U\n#EXTINF:-1 tvg-id="station",KTVI FOX\nhttp://127.0.0.1:'+server.address().port+'/stream.m3u8\n')}
if(u==="/guide.xml"){console.log("served schedule");const stamp=t=>new Date(t).toISOString().replace(/[-:T]/g,"").slice(0,14)+" +0000";let xml="<tv><channel id='station'><display-name>KTVI FOX</display-name></channel>";for(let i=-1;i<5;i++)xml+="<programme channel='station' start='"+stamp(Date.now()+i*1800000)+"' stop='"+stamp(Date.now()+(i+1)*1800000)+"'><title>Fixture News "+i+"</title></programme>";return res.end(xml+"</tv>")}if(u==="/stream.m3u8"||/^\/clip[\w-]*\.ts$/.test(u)){if(u==="/stream.m3u8")calendarStreamRequests++;const name=u==="/stream.m3u8"?"watch.m3u8":u.slice(1);res.setHeader("content-type",u.endsWith(".ts")?"video/mp2t":"application/vnd.apple.mpegurl");return res.end(fs.readFileSync(path.join(__dirname,"fixtures/calendar-video",name)))}const f=resources[u]||(/^\/(lib|assets)\/[\w.-]+$/.test(u)?path.join(eng,u):null);if(f&&fs.existsSync(f)){if(u.endsWith(".js"))res.setHeader("Content-Type","text/javascript");fs.createReadStream(f).pipe(res)}else{console.log("missing",u);res.writeHead(404);res.end()}});
(async()=>{await new Promise(r=>server.listen(0,"127.0.0.1",r)); const snapshots=[];const b=await chromium.launch({headless:true,channel:"msedge"});try{const page=await b.newPage({viewport:{width:1280,height:720},timezoneId:"America/Chicago"});page.on("requestfailed",r=>console.log("failed",new URL(r.url()).hostname,r.failure()?.errorText));page.on("pageerror",e=>{preferenceErrors.push(e.message);console.log("EXCEPTION",e.message)});page.on("console",m=>{const raw=m.text(),at=raw.indexOf("CALSTATE ");const resolved=raw.indexOf("CALCHANNEL_READY ");if(resolved>=0)calendarResolutions.push(JSON.parse(raw.slice(resolved+17).trim()));const privacyAt=raw.indexOf("CALPRIVATE ");if(privacyAt>=0)privateStates.push(JSON.parse(raw.slice(privacyAt+11).trim()));const focusAt=raw.indexOf("CALFOCUS ");if(focusAt>=0)sheetFocus=parseInt(raw.slice(focusAt+9).trim(),10);if(raw.includes("CALGAMEDETAIL "))gameDetails++;const sheetAt=raw.indexOf("CALSHEET ");if(sheetAt>=0)sheet=JSON.parse(raw.slice(sheetAt+9).trim());const watch=raw.indexOf("CALWATCH ");if(watch>=0)watching=JSON.parse(raw.slice(watch+9).trim()).on;if(at>=0){try{snapshots.push(JSON.parse(raw.slice(at+9).trim()));}catch{}}console.log(m.type(),raw.slice(0,300))});await page.context().route("https://**/*",async r=>{const u=new URL(r.request().url());if(r.request().method()==="OPTIONS")return r.fulfill({status:204,headers:{"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"*","Access-Control-Allow-Methods":"GET, POST, PUT, OPTIONS"}});if(discoveryCheck&&u.pathname.endsWith('/catalog')){
 if(r.request().headers().authorization!=='Bearer test-fixture-token')throw new Error('Missing catalog authorization');
 let json=[];
 if(u.searchParams.get('action')==='get_live_categories')json=Array.from({length:categoryCount},(_,i)=>({category_id:String(i+1),category_name:'Category '+(i+1)}));
 if(u.searchParams.get('action')==='get_live_streams'){
  const category=u.searchParams.get('category_id');if(!category)throw new Error('Unfiltered Calendar read');categoryReads.push(category);
  if(holdCategory){holdCategory=false;await new Promise(resolve=>releaseCategory=resolve);}
  if(failCategory){failCategory=false;return r.fulfill({status:503,json:[],headers:{'Access-Control-Allow-Origin':'*'}}).catch(()=>{});}
  json=category===String(categoryCount)?[{stream_id:8000,name:'KTVI FOX',epg_channel_id:'wrong',category_id:category},{stream_id:8001,name:'KTVI FOX',epg_channel_id:'station',category_id:category}]:Array.from({length:30},(_,i)=>({stream_id:Number(category)*1000+i,name:'Unrelated '+i,category_id:category}));
 }
 return r.fulfill({json,headers:{'Access-Control-Allow-Origin':'*'}}).catch(()=>{});
}
if(discoveryCheck&&u.pathname.endsWith('/stream-ticket')){ticketChannel=u.searchParams.get('id');return r.fulfill({json:{ticket:'approved-fixture'},headers:{'Access-Control-Allow-Origin':'*'}});}
if(discoveryCheck&&(u.pathname.endsWith('/hls')||/\/clip\d+\.ts$/.test(u.pathname))){
 if(r.request().headers().authorization)throw new Error('Account token on video');
 const name=u.pathname.endsWith('/hls')?'watch.m3u8':u.pathname.split('/').pop();if(name==='watch.m3u8')calendarStreamRequests++;
 return r.fulfill({body:fs.readFileSync(path.join(__dirname,'fixtures/calendar-video',name)),contentType:name.endsWith('.m3u8')?'application/vnd.apple.mpegurl':'video/mp2t',headers:{'Access-Control-Allow-Origin':'*','Cross-Origin-Resource-Policy':'cross-origin'}});
}
const team=sportCheck?{id:"19",n:"Blues",a:"STL",l:"hockey/nhl",k:"NHL"}:{id:"7",n:"Test team",a:"TEST",l:"football/nfl",k:"NFL"};const away={team:{id:"7",shortDisplayName:"Test team"},score:"7",homeAway:"away"},home={team:{id:"8",shortDisplayName:"Rivals"},score:"10",homeAway:"home"};const maze=u.hostname==="api.tvmaze.com";const mazeReply=u.pathname.startsWith("/schedule")?[{season:1,number:1,name:"Daily episode",airstamp:new Date().toISOString(),show:{id:99,name:"Airing Today Fixture",externals:{imdb:"tt99999"},webChannel:{name:"Today Streaming"}}}]:u.pathname==="/lookup/shows"?{id:42,name:"Episode Fixture",externals:{imdb:"tt12345"},webChannel:{name:"Fixture Streaming"}}:u.pathname==="/shows/42/seasons"?[{id:7,premiereDate:new Date().toISOString().slice(0,10),episodeOrder:8}]:u.pathname==="/seasons/7/episodes"?[1,2].map(i=>({season:2,number:i,name:"Episode "+i,airstamp:new Date(Date.now()+i*3600000).toISOString(),runtime:45,summary:"<p>Fixture episode summary</p>"})):[];const espn=sportCheck&&u.hostname==="site.api.espn.com"&&u.pathname.endsWith("/teams/19/schedule");const game=(id,offset,state)=>({id,date:new Date(Date.now()+offset).toISOString().replace(/:\d{2}\.\d{3}Z$/,"Z"),competitions:[{status:{type:{state}},broadcasts:[{names:["FOX"]}],competitors:[{team:{id:"19",shortDisplayName:"Blues",color:"002f87"},homeAway:"away",score:{displayValue:"12"}},{team:{id:"23",shortDisplayName:"Capitals",color:"c8102e"},homeAway:"home",score:"34"}]}]});if(espn){calendarScheduleCalls++;if(slowCalendarGame)await new Promise(resolve=>setTimeout(resolve,700))}let reply=espn?{events:[game("live-calendar",-60000,"in"),game("future-calendar",60*86400000,"pre")],...(process.env.ROKU_CALENDAR_LARGE_SCHEDULE==="1"?{unusedStats:"x".repeat(3*1024*1024)}:{})}:maze?mazeReply:u.pathname.endsWith("/local-channels")?{zip:"62232",stations:[{callsign:"KTVI",channel:"2",network:"FOX",location:"St Louis, MO"}]}:u.pathname.endsWith("/setup")?{revision:1,data:{playlists:{t:"str",v:JSON.stringify([{id:"provider",type:discoveryCheck?"xtream":"m3u",url:discoveryCheck?"":"http://127.0.0.1:"+server.address().port+"/list.m3u"}])},sports_mine:{t:"str",v:JSON.stringify({teams:sportCheck?[team]:[]})},calendar_follows:{t:"str",v:JSON.stringify(Array.from({length:65},(_,i)=>({id:"event-"+i,type:"airing",name:"Fixture Programme "+i,start:Date.UTC(new Date().getFullYear(),new Date().getMonth(),new Date().getDate(),16,0+i),chName:"KTVI FOX",ch:(discoveryCheck?"provider":"fixture")+"|station|KTVI FOX"})).concat([{id:"tt12345",type:"series",name:"Episode Fixture"}],Array.from({length:34},(_,i)=>({id:"fixture-follow-"+i,type:"series",name:"Followed "+i}))))}}}:u.pathname.endsWith("/scoreboard")?{events:[{id:"testgame",date:new Date().toISOString(),competitions:[{broadcasts:[{names:["FOX"]}],competitors:[away,home]}]}]}:u.pathname.endsWith("/teams")?{sports:[{leagues:[{teams:[away,home]}]}]}:u.pathname.endsWith("/playlists")?{playlists:[{id:"provider",name:"Approved fixture",type:discoveryCheck?"xtream":"m3u",enabled:true}]}:[];if(privacyCheck){
 if(maze||u.hostname==="site.api.espn.com"){if(r.request().headers().authorization)throw new Error("Account token reached public metadata")}
 if(u.pathname.endsWith("/sync_pull_watch_progress")){
  if(r.request().headers().authorization!=="Bearer test-fixture-token")throw new Error("History request missing account authentication");
  reply=[{profile_id:1,content_id:"tt12345",content_type:"series",season:2,episode:2,progress_percent:10}];
 }
 if(maze&&u.pathname==="/seasons/7/episodes")reply=[[2,1,"Earlier watched",-6],[2,2,"Current episode",-5],[2,3,"Next episode",-4],[2,4,"Later reveal",1],[3,1,"Season start",2],[3,2,"Season secret",3]].map(([season,number,name,hours])=>({season,number,name,airstamp:new Date(Date.now()+hours*3600000).toISOString(),summary:"Secret for "+name,image:{medium:"https://art.test/still-"+season+"-"+number+".png"}}));
}
if(preferencesCheck&&u.pathname.endsWith("/setup")){
 if(!calendarSetupCache){calendarSetupCache=reply;calendarSetupCache.data.unrelated={t:"str",v:"keep"}}
 if(r.request().method()==="PUT"){
  calendarPuts++;if(calendarPutConflict)return r.fulfill({status:409,json:{error:"Conflict"},headers:{"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"*","Access-Control-Allow-Methods":"GET, POST, PUT, OPTIONS"}});
  const body=r.request().postDataJSON();if(body.baseRevision!==calendarSetupCache.revision||body.data.unrelated?.v!=="keep")throw new Error("Calendar setup revision/unrelated data changed");
  calendarSetupCache={revision:calendarSetupCache.revision+1,data:body.data};
 }
 reply=calendarSetupCache;
}
console.log("fixture request",u.pathname);await r.fulfill({json:reply,headers:{"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"*","Access-Control-Allow-Methods":"GET, POST, PUT, OPTIONS","Cross-Origin-Resource-Policy":"cross-origin"}})});await page.goto("http://127.0.0.1:"+server.address().port);await page.evaluate(async ({check,discoveryCheck})=>{brs.subscribe("observe",(e,d)=>{if(["error","warning","loaded","started","closed","debug"].includes(e))console.log(e,typeof d==="object"? (d.content||d.id||""):String(d))});const prefix=brs.deviceData.developerId+".nuviotv.";if(check)localStorage.setItem(prefix+"sportsHideScores_guest_1",JSON.stringify(true));localStorage.setItem(prefix+"profiles",JSON.stringify([{id:"n1",name:"Fixture",remote:1,color:"",avatar:"",pin:false}]));localStorage.setItem(prefix+"settings",JSON.stringify({active:"n1",shared:true}));for(const key of ["integrations","integ_n1"])localStorage.setItem(prefix+key,JSON.stringify({nuvioAccess:"test-fixture-token"}));localStorage.setItem(prefix+"iptvLists",JSON.stringify([{id:"acct_provider",acct:"provider",account:true,type:discoveryCheck?"xtream":"m3u",name:"Fixture",on:true,url:discoveryCheck?"":location.origin+"/list.m3u",server:"",user:"",pass:"",epg:location.origin+"/guide.xml"}]));await brs.initialize({extensions:new Map([[brs.SupportedExtension.SceneGraph,"./brs-sg.js"]])},{debugToConsole:true});brs.execute("RoosterTV.zip",await (await fetch("/channel.zip")).arrayBuffer(),{clearDisplayOnExit:false})},{check:sportCheck,discoveryCheck});await page.waitForTimeout(12500);
const keys=async values=>{for(const key of values){await page.keyboard.press(key);await page.waitForTimeout(350);const state=snapshots.at(-1);if(state?.active&&state.focusRects?.some(rect=>rect.y < -4||rect.y+rect.height>444))throw new Error('Focused Calendar card is clipped '+JSON.stringify(state))}};
const latest=()=>snapshots.at(-1);
await keys(["Enter","ArrowLeft",...Array(3).fill("ArrowDown"),"Enter"]);
for(let i=0;i<120&&!snapshots.some(s=>s.active&&s.entries===(sportCheck?69:privacyCheck?71:67));i++)await page.waitForTimeout(500);
if(!snapshots.some(s=>s.active&&s.entries===(sportCheck?69:privacyCheck?71:67)))throw new Error("Calendar did not load 65 programmes and two public episodes "+JSON.stringify(latest()));


if(removeAiringCheck){
 const wait=async(check,label)=>{for(let i=0;i<200&&!check();i++)await page.waitForTimeout(100);if(!check())throw new Error(label+' '+JSON.stringify({state:latest(),sheet}))};
 const choose=async id=>{for(let i=0;i<60;i++){
  const index=sheet?.config?.items?.findIndex(item=>item.id===id);if(!(index>=0))throw new Error('Missing '+id+' '+JSON.stringify(sheet));
  if(sheetFocus===index){await keys(['Enter']);return}await keys([sheetFocus<index?'ArrowDown':'ArrowUp']);
 }throw new Error('Could not focus '+id)};
 await keys(['ArrowDown','ArrowRight','ArrowRight','Enter','ArrowDown']);
 if(latest().kind!=='movies'||latest().count!==65)throw new Error('Saved airing fixture missing');
 await page.evaluate(()=>brs.sendKeyPress('info',0));
 await wait(()=>sheet?.handler==='calendarPreferences'&&sheet.config.items.some(x=>x.id==='removeAiring'),'Saved airing removal offered');
 await page.screenshot({path:path.join(process.env.TEMP,'rooster-calendar-remove-airing-before.png')});
 const before=JSON.parse(calendarSetupCache.data.calendar_follows.v);
 calendarPutConflict=true;await choose('removeAiring');
 await wait(()=>sheet?.config.body?.includes('Conflict'),'Conflict shown');
 if(JSON.stringify(JSON.parse(calendarSetupCache.data.calendar_follows.v))!==JSON.stringify(before))throw new Error('Failed removal changed follows');
 calendarPutConflict=false;await choose('removeAiring');
 await wait(()=>sheet?.config.subtitle!=='Saving...'&&!sheet?.config.items.some(x=>x.id==='removeAiring')&&JSON.parse(calendarSetupCache.data.calendar_follows.v).length===before.length-1,'Removal persisted');
 const after=JSON.parse(calendarSetupCache.data.calendar_follows.v);
 if(after.length!==before.length-1||after.some(x=>x.id==='event-0')||!require('node:util').isDeepStrictEqual(after,before.filter(x=>x.id!=='event-0')))throw new Error('Removal changed wrong saved item');
 await keys(['Escape']);await wait(()=>latest().active&&latest().kind==='movies'&&latest().count===64,'Calendar reload removes airing');
 if(!latest().firstTitle.includes('Fixture Programme 1'))throw new Error('Removed airing still rendered');
 await page.waitForTimeout(900);
 if(latest().count!==64||!latest().firstTitle.includes('Fixture Programme 1'))throw new Error('Removed airing returned after render');
 await page.screenshot({path:path.join(process.env.TEMP,'rooster-calendar-remove-airing-after.png')});
 if(preferenceErrors.length)throw new Error(JSON.stringify(preferenceErrors));
 console.log('Saved airing identity, remove action, conflict retry, other follows and refreshed Calendar passed');return;
}


if(privacyCheck){
 const wait=async(check,label)=>{for(let i=0;i<200&&!check();i++)await page.waitForTimeout(100);if(!check())throw new Error(label+' '+JSON.stringify({state:latest(),private:privateStates.at(-1),sheet}))};
 const choose=async id=>{for(let i=0;i<60;i++){
  const index=sheet?.config?.items?.findIndex(item=>item.id===id);if(!(index>=0))throw new Error('Missing '+id+' '+JSON.stringify(sheet));
  if(sheetFocus===index){await keys(['Enter']);return}await keys([sheetFocus<index?'ArrowDown':'ArrowUp']);
 }throw new Error('Could not focus '+id)};
 const rows=()=>privateStates.at(-1)?.rows||[],item=(s,e)=>rows().find(row=>row.season===s&&row.episode===e);
 await keys(['ArrowDown','ArrowRight','Enter','ArrowDown']);
 await wait(()=>latest().kind==='shows'&&latest().count===6&&rows().length===6,'Privacy episode inputs loaded');
 if(item(2,2).episodeTitle!=='Current episode'||item(2,3).episodeTitle!=='Next episode'||item(3,1).episodeTitle!=='Season start')throw new Error('Android next episode/season rule '+JSON.stringify(rows()));
 for(const [s,e] of [[2,4],[3,2]])if(!item(s,e).spoiler||item(s,e).episodeTitle||item(s,e).summary||item(s,e).background.includes('still-'))throw new Error('Later episode leaks '+JSON.stringify(item(s,e)));
 if(!item(2,1).watched||item(2,2).watched)throw new Error('Watched position rules');
 await keys(['ArrowDown','ArrowDown','ArrowDown']);
 if(privateStates.at(-1).summary||privateStates.at(-1).hero.includes('Later reveal')||privateStates.at(-1).art.includes('still-2-4'))throw new Error('Header leaks later episode');
 await page.screenshot({path:path.join(process.env.TEMP,'rooster-calendar-spoilers-roku.png')});
 if(process.env.ROKU_CALENDAR_VISIBILITY_CHECK==='1'){
  if(!latest().focusRects?.length)throw new Error('No focused artwork card bounds');
  console.log('Calendar later-episode privacy and fully visible focused artwork row passed');return;
 }
 await page.evaluate(()=>brs.sendKeyPress('info',0));await wait(()=>sheet?.handler==='calendarPreferences','Calendar options');
 await choose('hideSpoilers');await wait(()=>sheet.config.items.some(row=>row.label==='Hide spoilers Â· Off'),'Spoilers switch saves');
 if(calendarSetupCache.data.calendar_hide_spoilers.v!==false)throw new Error('Spoiler boolean wrapper');
 await keys(['Escape']);await wait(()=>item(2,4)?.episodeTitle==='Later reveal','Calendar reuses original metadata when spoiler hiding is off');
 await keys([...Array(20).fill('ArrowUp'),'ArrowRight','Enter']);
 await wait(()=>latest().tab==='recent'&&latest().count===3,'Recently aired inputs');
 await page.evaluate(()=>brs.sendKeyPress('info',0));await wait(()=>sheet?.handler==='calendarPreferences','Recent options');
 await choose('hideWatched');await wait(()=>sheet.config.items.some(row=>row.label==='Unwatched only Â· On'),'Unwatched switch saves');
 if(calendarSetupCache.data.calendar_hide_watched.v!==true)throw new Error('Unwatched boolean wrapper');
 await keys(['Escape']);await wait(()=>latest().count===2,'Unwatched recent filter');
 await keys([...Array(20).fill('ArrowUp'),'ArrowLeft','Enter']);await wait(()=>latest().tab==='upcoming'&&latest().count===6,'Unwatched only affects Recently aired');
 await page.evaluate(()=>brs.sendKeyPress('info',0));await wait(()=>sheet?.handler==='calendarPreferences','Spoiler restore options');
 await choose('hideSpoilers');await wait(()=>sheet.config.items.some(row=>row.label==='Hide spoilers Â· On'),'Spoilers can be restored');
 await keys(['Escape']);await wait(()=>item(2,4)?.spoiler,'Spoiler setting restored');
 for(const [steps,mode] of [[5,'week'],[1,'month']]){
  await keys([...Array(20).fill('ArrowUp'),...Array(steps).fill('ArrowRight'),'Enter']);await wait(()=>latest().mode===mode,'Calendar '+mode);
  const state=privateStates.at(-1);if(state.cards.some(card=>/Later reveal|Season secret/.test(card.text)||card.image.includes('still-2-4')||card.image.includes('still-3-2')))throw new Error(mode+' card leaks');
 }
 if(JSON.parse(calendarSetupCache.data.calendar_follows.v).filter(row=>row.type==='airing').length!==65||preferenceErrors.length)throw new Error('Saved airings or runtime regression');
 console.log('Calendar Android spoiler/next-episode rules, private header/Agenda/Week/Month, unwatched Recent and profile boolean writes passed');return;
}
if(preferencesCheck){
 const wait=async(check,label)=>{for(let i=0;i<200&&!check();i++)await page.waitForTimeout(100);if(!check())throw new Error(label+" "+JSON.stringify({state:latest(),sheet,focus:sheetFocus}))};
 const has=id=>sheet?.config?.items?.some(item=>item.id===id);
 const choose=async id=>{for(let i=0;i<80;i++){
  const index=sheet?.config?.items?.findIndex(item=>item.id===id);if(!(index>=0))throw new Error("Missing preference choice "+id+" "+JSON.stringify(sheet));
  if(sheetFocus===index){await keys(["Enter"]);return}await keys([sheetFocus<index?"ArrowDown":"ArrowUp"]);
 }throw new Error("Could not focus "+id)};
 await keys([...Array(3).fill("ArrowRight"),"Enter","ArrowDown","ArrowDown"]);
 if(latest().tab!=="following"||latest().count!==35)throw new Error("Following fixture missing");
 await page.keyboard.down("Enter");await page.waitForTimeout(700);await page.keyboard.up("Enter");
 await wait(()=>sheet?.handler==="calendarPreferences"&&has("bell"),"Hold OK opens Calendar actions");
 if(!sheet.config.items.find(item=>item.id==="bell").label.includes("Remove"))throw new Error("Existing bell not recognized");
 await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-preferences-roku.png")});
 await choose("hide");await wait(()=>has("unhide:0"),"Hidden item shown");
 if(JSON.parse(calendarSetupCache.data.calendar_hidden_shows.v)[0].id!=="tt12345")throw new Error("Hide identity mismatch");
 calendarPutConflict=true;await choose("unhide:0");await wait(()=>sheet?.config.body?.includes("Conflict"),"Revision conflict visible");
 if(JSON.parse(calendarSetupCache.data.calendar_hidden_shows.v).length!==1)throw new Error("Failed write changed hidden list");
 calendarPutConflict=false;await choose("unhide:0");await wait(()=>sheet?.config.subtitle==="No hidden shows or movies.","Unhide retry succeeds");
 await keys(["Escape"]);await wait(()=>latest().active&&latest().tab==="following"&&latest().count===35&&latest().entries===67,"Back reloads Calendar with cached dates");
 await page.evaluate(()=>brs.sendKeyPress("info",0));await wait(()=>sheet?.handler==="calendarPreferences"&&has("bell"),"Info opens Calendar actions");
 await choose("bell");await wait(()=>sheet?.config.items?.find(item=>item.id==="bell")?.label==="Ring bell","Bell can be removed");
 calendarSetupCache.data.calendar_hidden_shows={t:"str",v:JSON.stringify([...Array.from({length:25},(_,i)=>({id:"hidden-"+i,name:"Hidden show "+i})),{id:"tt12345",name:"Episode Fixture"}])};
 await choose("bell");await wait(()=>sheet?.config.items?.find(item=>item.id==="bell")?.label==="Remove bell","Bell can be rung again");
 if(JSON.parse(calendarSetupCache.data.calendar_hidden_shows.v).length!==25)throw new Error("Ringing the bell did not unhide only its target");
 if(JSON.parse(calendarSetupCache.data.calendar_follows.v).filter(row=>row.type==="airing").length!==65)throw new Error("Saved guide movies changed");
 await choose("hidden");if(sheet.config.items.filter(item=>item.id.startsWith("unhide:")).length!==20)throw new Error("Hidden page exceeds pool bound");
 await choose("next");if(sheet.config.items.filter(item=>item.id.startsWith("unhide:")).length!==5)throw new Error("Hidden second page incorrect");
 await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-hidden-roku.png")});
 await keys(["Escape"]);await wait(()=>latest().active&&latest().count===35&&latest().entry===34,"Following identity restored after reordered bell");
 await keys([...Array(20).fill("ArrowUp"),...Array(3).fill("ArrowLeft"),"Enter","ArrowDown","ArrowRight","Enter","ArrowDown","Enter"]);
 await wait(()=>sheet?.handler==="calendarEpisode","Short OK opens the episode actions");
 await keys(["Escape"]);if(!latest().active)throw new Error("Episode Back left Calendar");
 if(calendarPuts<5||preferenceErrors.length)throw new Error("Preference checks incomplete "+JSON.stringify(preferenceErrors));
 console.log("Calendar hold/short OK, Info, bells, hidden paging, conflict retry, saved airings and Following identity return passed");return;
}

if(sportCheck){
 await keys(["ArrowDown",...Array(3).fill("ArrowRight"),"Enter","ArrowDown"]);
 if(latest().kind!=="sports"||latest().count!==2||!latest().scoresHidden||latest().firstScore!=="")throw new Error("Sports filter/score privacy "+JSON.stringify(latest()));
 await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-games-roku.png")});
 await keys(["ArrowDown","Enter"]);
 for(let i=0;i<20&&!gameDetails;i++)await page.waitForTimeout(200);
 if(!gameDetails)throw new Error("Future game details did not open");
 await keys(["Escape"]);
 if(!latest().active||latest().entry!==1)throw new Error("Future game Back lost exact Calendar focus "+JSON.stringify(latest()));
 await keys(["ArrowUp","Enter"]);
 if(sheet?.handler!=="rstvGame")throw new Error("Live game details missing "+JSON.stringify(sheet));
 const channelIndex=sheet.config.items.findIndex(item=>item.id.startsWith("ch:"));
 if(channelIndex<0)throw new Error("Calendar game has no fixture channel "+JSON.stringify(sheet));
 await keys([...Array(sheet.config.items.length).fill("ArrowUp"),...Array(channelIndex).fill("ArrowDown"),"Enter"]);
 const beforePlayback=snapshots.length;
 for(let i=0;i<100&&!watching;i++)await page.waitForTimeout(100);
 if(!watching)throw new Error("Game did not enter fullscreen playback");
 await page.waitForFunction(()=>!document.querySelector("video").paused&&document.querySelector("video").currentTime>1,{}, {timeout:25000});
 for(let attempt=0;attempt<2&&watching;attempt++){
  await keys(["Escape"]);for(let i=0;i<15&&watching;i++)await page.waitForTimeout(100);
 }
 for(let i=0;i<30&&!snapshots.slice(beforePlayback).some(s=>s.active&&s.entry===0);i++)await page.waitForTimeout(350);
 if(!snapshots.slice(beforePlayback).some(s=>s.active&&s.entry===0))throw new Error("Game playback did not return to Calendar");
 await keys(["ArrowUp","ArrowUp",...Array(7).fill("ArrowRight")]);
 slowCalendarGame=true;const before=calendarScheduleCalls;
 await keys(["Enter"]);
 for(let i=0;i<200&&calendarScheduleCalls===before;i++)await page.waitForTimeout(100);
 if(calendarScheduleCalls!==before+1)throw new Error("Team schedule refresh did not start");
 await keys(["Escape"]);await page.waitForTimeout(1000);
 if(calendarScheduleCalls!==before+1)throw new Error("Closing Calendar did not cancel the remaining team request");
 console.log("Calendar team schedules, colored pooled game cards, hidden scores, future details, HLS playback/Back and cancellation passed");return;
}
const initial=latest();
if(initial.mode!=="agenda"||initial.tab!=="upcoming"||initial.count!==67||initial.cards!==14)throw new Error("Unexpected initial layout "+JSON.stringify(initial));
await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-agenda.png")});
await keys(["ArrowDown","ArrowDown",...Array(21).fill("ArrowDown"),"ArrowRight"]);
if(latest().entry!==64||!latest().focusRects?.length)throw new Error("Cannot reach fully visible saved entry 65 "+JSON.stringify(latest()));
if(discoveryCheck){
 const wait=async(check,label)=>{for(let i=0;i<700&&!check();i++)await page.waitForTimeout(100);if(!check())throw new Error(label+' '+JSON.stringify({state:latest(),reads:categoryReads,sheet}));};
 if(categoryReads.length!==0)throw new Error('Calendar startup eagerly read channels');
 holdCategory=true;await keys(['Enter']);await wait(()=>!!releaseCategory,'Calendar discovery request held');
 await keys(['Escape']);const before=categoryReads.length;releaseCategory();releaseCategory=null;await page.waitForTimeout(1800);
 if(categoryReads.length!==before||!latest().active||ticketChannel!==null)throw new Error('Cancelled Calendar scan queued reads/playback');
 failCategory=true;await keys(['Enter']);await wait(()=>categoryReads.length>=before+categoryCount,'Partial source scan completed');
 await wait(()=>calendarResolutions.length>0,'Calendar failure returns to view');if(calendarResolutions.at(-1).matched)throw new Error('Incomplete canonical scan matched');
 if(ticketChannel!==null||watching)throw new Error('Partial canonical scan tuned a possibly wrong duplicate');
 console.log('Saved Calendar discovery cancellation and partial-source failure preserve the selected entry');
}
const beforePlayback=snapshots.length;
await keys(["Enter"]);
for(let i=0;i<(discoveryCheck?700:100)&&!(watching&&calendarStreamRequests>0);i++)await page.waitForTimeout(100);
if(!watching||!calendarStreamRequests)throw new Error("Saved guide airing did not start actual fullscreen HLS playback");
if(discoveryCheck&&(ticketChannel!=='8001'||categoryReads.at(-1)!==String(categoryCount)))throw new Error('Saved Calendar tuned the wrong source/channel');
if(discoveryCheck)console.log('Saved Calendar resolved an unopened source category and requested the exact account stream ticket');
await page.waitForFunction(()=>!document.querySelector("video").paused&&document.querySelector("video").currentTime>1,{}, {timeout:25000});
for(let attempt=0;attempt<2&&watching;attempt++){
 await keys(["Escape"]);for(let i=0;i<15&&watching;i++)await page.waitForTimeout(100);
}
for(let i=0;i<30&&!snapshots.slice(beforePlayback).some(s=>s.active&&s.entry===64);i++)await page.waitForTimeout(350);
if(watching||!snapshots.slice(beforePlayback).some(s=>s.active&&s.entry===64))throw new Error("Fresh Back render lost exact Calendar focus");
await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-last-entry.png")});
await keys(["ArrowRight","ArrowRight","Enter"]);
await page.waitForTimeout(500);
await keys(["Escape"]);
await keys([...Array(24).fill("ArrowUp")]);
// Clamp at the toolbar, then choose Shows and verify only the two new episodes.
await keys(["ArrowDown","ArrowRight","Enter"]);
if(latest().kind!=="shows"||latest().count!==2)throw new Error("Shows filter "+JSON.stringify(latest()));
await keys(["ArrowRight","Enter"]);
if(latest().kind!=="movies"||latest().count!==65)throw new Error("Saved guide airings must appear under Movies without a metadata key "+JSON.stringify(latest()));
await keys(["ArrowLeft","Enter"]);
await keys(["ArrowLeft","Enter","ArrowUp",...Array(5).fill("ArrowRight"),"Enter"]);
if(latest().mode!=="week")throw new Error("Week view missing");
await keys(["ArrowDown",...Array(7).fill("ArrowRight"),"Enter"]);
await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-week.png")});
await keys(["ArrowUp","ArrowRight","Enter"]);
if(latest().mode!=="month")throw new Error("Month view missing");
await keys(["ArrowDown","ArrowLeft","Enter"]);
if(latest().selected!==initial.selected)throw new Error("Today did not restore selected date");
await keys(["ArrowLeft","Enter"]);
if(latest().month===initial.month)throw new Error("Previous month did not move");
await keys(["ArrowRight","ArrowRight","Enter"]);
if(latest().month!==initial.month)throw new Error("Next month did not return");
await keys(["Enter"]);
if(latest().month!==1||latest().year!==initial.year+1)throw new Error("December-January rollover");
await keys(["ArrowLeft","Enter","ArrowDown"]);
await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-month.png")});
await keys([...Array(7).fill("ArrowUp"),"ArrowUp",...Array(7).fill("ArrowLeft"),...Array(3).fill("ArrowRight"),"Enter"]);
if(latest().tab!=="following"||latest().count!==35)throw new Error("Following missing "+JSON.stringify(latest()));
await keys(["ArrowDown","ArrowDown",...Array(11).fill("ArrowDown"),"ArrowRight"]);
if(latest().entry!==34)throw new Error("Following last row unreachable "+JSON.stringify(latest()));
await keys([...Array(13).fill("ArrowUp"),...Array(7).fill("ArrowRight"),"Enter"]);
for(let i=0;i<100&&latest().entries!==67;i++)await page.waitForTimeout(250);
if(latest().entries!==67)throw new Error("Refresh lost entries");
await keys([...Array(5).fill("ArrowLeft"),"Enter"]);
for(let i=0;i<40&&!(latest().tab==="airing"&&latest().count===1);i++)await page.waitForTimeout(250);
if(latest().tab!=="airing"||latest().count!==1)throw new Error("Independent Airing Today did not load "+JSON.stringify(latest()));
await page.screenshot({path:path.join(process.env.TEMP,"rooster-calendar-airing.png")});
await keys(["Escape"]);
if(latest().active)throw new Error("Back did not close Calendar");
console.log("Public episode feed, 67-entry pooled Agenda, exact Back restoration, show filter, Week, Month, 35 Following items refresh and independent Airing Today passed");
}finally{await b.close();server.close()}})().catch(e=>{console.error(e);process.exitCode=1;server.close()});
