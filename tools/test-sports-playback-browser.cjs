const fs=require("fs"),http=require("http"),path=require("path"),{chromium}=require("playwright");
if(!process.env.ROKU_SPORTS_ZIP) {
 process.env.ROKU_SPORTS_ZIP=require("node:child_process").execFileSync("python",[path.join(__dirname,"sports_network_browser_fixture.py")],{encoding:"utf8"}).trim();
}
const discovery=process.env.ROKU_SPORTS_DISCOVERY_CHECK==='1',categoryReads=[];
const mySportsCheck=process.env.ROKU_MYSPORTS_CHECK==='1',coldMySports=process.env.ROKU_MYSPORTS_COLD==='1',teamScheduleCalls=[];let holdTeamSchedule=false,releaseTeamSchedule;
const seasonCheck=process.env.ROKU_MYSPORTS_SEASON==='1',upcomingPerTeam=process.env.ROKU_MYSPORTS_SEASON==='1'?100:12;
const followedTeamCount=Number(process.env.ROKU_MYSPORTS_TEAMS||9);
const toolbarCheck=process.env.ROKU_MYSPORTS_TOOLBAR==='1';
const extraSports=[...new Map(JSON.parse(fs.readFileSync(path.resolve(__dirname,'../assets/sports-leagues.json'),'utf8')).filter(x=>x.espnPath&&!['American Football','Hockey','Basketball'].includes(x.sport)).map(x=>[x.sport,x.id])).values()];
const categoryCount=Number(process.env.ROKU_SPORTS_DISCOVERY_CATEGORIES||12),categoryRows=Number(process.env.ROKU_SPORTS_DISCOVERY_ROWS||25);
let holdCategory=false,releaseCategory,failCategory=false,ticketChannel=null;
const dayRequests=[], errors=[], matches=[], sheets=[], scheduleCalls=[]; let focus=0,pending=0,peak=0,slow=false;const assert=require("node:assert/strict");
const {createObserver,makeChoose}=require("./sports_browser_navigation.cjs");
const observer=createObserver({sheets,matches,onFocus:value=>focus=value});
const eng=path.join(process.env.USERPROFILE,"node_modules/brs-engine");
const sg=path.join(process.env.USERPROFILE,"node_modules/brs-scenegraph");
const resources={"/channel.zip":path.resolve(process.env.ROKU_SPORTS_ZIP || path.resolve(__dirname,"../dist/roostertv-roku-store-candidate.zip")),"/lib/brs-sg.js":path.join(sg,"lib/brs-sg.js"),"/assets/common.zip":path.join(sg,"assets/common.zip")};
const html='<body style="background:black;margin:0"><canvas id="display" width="1280" height="720"></canvas><video id="player" style="display:none"></video><script src="/lib/brs.api.js"></script>';
const server=http.createServer((req,res)=>{const u=req.url.split("?")[0];res.setHeader("Cross-Origin-Opener-Policy","same-origin");res.setHeader("Cross-Origin-Embedder-Policy","require-corp");if(u==="/"){res.setHeader("Content-Type","text/html");return res.end(html)} if(u==="/list.m3u"){console.log("served playlist");return res.end('#EXTM3U\n'+["ESPN", "ESPN+", "FOX News", "FOX Sports 1", "KTVI FOX", "NFL Network"].map((name,i)=>'#EXTINF:-1 tvg-id="'+(i===4?'station':'other'+i)+'",'+name+'\nhttp://127.0.0.1:'+server.address().port+'/stream.m3u8').join('\n')+'\n')}
if(u==="/guide.xml"){console.log("served schedule");const stamp=t=>new Date(t).toISOString().replace(/[-:T]/g,"").slice(0,14)+" +0000";let xml="<tv><channel id='station'><display-name>KTVI FOX</display-name></channel>";for(let i=-1;i<5;i++)xml+="<programme channel='station' start='"+stamp(Date.now()+i*1800000)+"' stop='"+stamp(Date.now()+(i+1)*1800000)+"'><title>Fixture News "+i+"</title></programme>";return res.end(xml+"</tv>")}if(u==="/stream.m3u8"||/^\/clip[\w-]*\.ts$/.test(u)){const name=u==="/stream.m3u8"?"watch.m3u8":u.slice(1);res.setHeader("content-type",u.endsWith(".ts")?"video/mp2t":"application/vnd.apple.mpegurl");return res.end(fs.readFileSync(path.join(__dirname,"fixtures/calendar-video",name)))}const f=resources[u]||(/^\/(lib|assets)\/[\w.-]+$/.test(u)?path.join(eng,u):null);if(f&&fs.existsSync(f)){if(u.endsWith(".js"))res.setHeader("Content-Type","text/javascript");fs.createReadStream(f).pipe(res)}else{console.log("missing",u);res.writeHead(404);res.end()}});
(async()=>{await new Promise(r=>server.listen(0,"127.0.0.1",r)); const b=await chromium.launch({headless:true,channel:"msedge"});try{const page=await b.newPage({viewport:{width:1280,height:720},timezoneId:"America/Chicago"});page.on("requestfailed",r=>console.log("failed",new URL(r.url()).hostname,r.failure()?.errorText));page.on("pageerror",e=>errors.push(e.message));page.on("console",m=>{observer.accept(m.text());console.log(m.type(),m.text().slice(0,280))});await page.context().route("https://**/*",async r=>{const u=new URL(r.request().url());if(u.hostname==="images.fixture.test")return r.fulfill({body:fs.readFileSync(path.resolve(__dirname,"../images/sports-eye.png")),contentType:"image/png",headers:{"Access-Control-Allow-Origin":"*","Cross-Origin-Resource-Policy":"cross-origin"}});if(discovery&&u.pathname.endsWith('/catalog')){
 assert.equal(r.request().headers().authorization,'Bearer test-fixture-token');
 assert.equal(u.searchParams.get('playlistId'),'provider');let json=[];
 if(u.searchParams.get('action')==='get_live_categories')json=Array.from({length:categoryCount},(_,i)=>({category_id:String(i+1),category_name:'Category '+(i+1)}));
 if(u.searchParams.get('action')==='get_live_streams'){
  const category=u.searchParams.get('category_id');assert.ok(category,'No unfiltered lineup read');categoryReads.push(category);
  if(holdCategory){holdCategory=false;await new Promise(resolve=>releaseCategory=resolve);}
  if(failCategory){failCategory=false;return r.fulfill({status:503,json:[],headers:{'Access-Control-Allow-Origin':'*'}}).catch(()=>{});}
  const names=category===String(categoryCount)?['FOX News','FOX Sports 1','FOX Replay',...Array.from({length:12},(_,i)=>'KTVI FOX Feed '+i)]:Array.from({length:categoryRows},(_,i)=>'Unrelated '+i);
  json=names.map((name,i)=>({stream_id:Number(category)*1000+i,name,category_id:category}));
 }
 return r.fulfill({json,headers:{'Access-Control-Allow-Origin':'*'}}).catch(()=>{});
}
if((discovery||mySportsCheck)&&u.pathname.endsWith('/stream-ticket')){ticketChannel=u.searchParams.get('id');return r.fulfill({json:{ticket:'approved-fixture'},headers:{'Access-Control-Allow-Origin':'*'}});}
if((discovery||mySportsCheck)&&(u.pathname.endsWith('/hls')||/\/clip\d+\.ts$/.test(u.pathname))){
 assert.equal(r.request().headers().authorization,undefined);
 const name=u.pathname.endsWith('/hls')?'watch.m3u8':u.pathname.split('/').pop();
 return r.fulfill({body:fs.readFileSync(path.join(__dirname,'fixtures/calendar-video',name)),contentType:name.endsWith('.m3u8')?'application/vnd.apple.mpegurl':'video/mp2t',headers:{'Access-Control-Allow-Origin':'*','Cross-Origin-Resource-Policy':'cross-origin'}});
}
if(mySportsCheck&&u.pathname.endsWith('/schedule')){
 const team=u.pathname.split('/teams/')[1].split('/')[0];teamScheduleCalls.push(team);
 if(holdTeamSchedule){holdTeamSchedule=false;await new Promise(resolve=>releaseTeamSchedule=resolve);}
 const events=Array.from({length:seasonCheck?200:12},(_,i)=>({id:team+'-'+i,date:new Date(Date.now()+(i===0?-60000:seasonCheck?(i<100?180*86400000+i*60000:-180*86400000-i*60000):90*86400000+i*60000)+Number(team)*1000).toISOString(),status:{type:{state:i===0?'in':seasonCheck&&i>=100?'post':'pre'}},competitions:[{broadcasts:[{names:['FOX']}],competitors:[{homeAway:'away',score:'7',team:{id:team,shortDisplayName:'Team '+team,color:['c63a20','1d6da5','c8102e','007a33'][Number(team)%4],logo:'https://images.fixture.test/team'+team+'.png'}},{homeAway:'home',score:'10',team:{id:'99',shortDisplayName:'Rivals',color:'52356f',logo:'https://images.fixture.test/rival.png'}}]}]}));
 return r.fulfill({json:{events},headers:{'Access-Control-Allow-Origin':'*','Cross-Origin-Resource-Policy':'cross-origin'}});
}
if(mySportsCheck&&!discovery&&u.pathname.endsWith('/catalog')&&u.searchParams.get('kind')==='m3u'){
 const text='#EXTM3U\n'+['ESPN','ESPN+','FOX News','FOX Sports 1','KTVI FOX','NFL Network'].map((name,i)=>'#EXTINF:-1 tvg-id="'+(i===4?'station':'other'+i)+'",'+name+'\nhttp://127.0.0.1:'+server.address().port+'/stream.m3u8').join('\n')+'\n';
 return r.fulfill({json:{text},headers:{'Access-Control-Allow-Origin':'*'}});
}
if(u.pathname.endsWith("/scoreboard")&&u.searchParams.has("dates"))dayRequests.push(u.searchParams.get("dates"));if(u.pathname.endsWith("/scoreboard")&&u.searchParams.get("limit")==="1000"){
 const id=u.pathname.split("/sports/")[1].replace("/scoreboard","");
 scheduleCalls.push({id,date:u.searchParams.get("dates"),query:u.searchParams.get("groups")});peak=Math.max(peak,++pending);
 await new Promise(resolve=>setTimeout(resolve,slow?3000:20));
 const count=id==="basketball/nba"?65:1;
 const stamp=u.searchParams.get("dates"),base=new Date(Number(stamp.slice(0,4)),Number(stamp.slice(4,6))-1,Number(stamp.slice(6,8)),18).getTime();
 const events=Array.from({length:count},(_,i)=>({id:String(i),date:new Date(base+i*60000).toISOString(),status:{type:{state:"pre"}},competitions:[{broadcasts:[{names:i===1?[]:["FOX"]}],competitors:[{team:{id:"7",shortDisplayName:"Test team",logo:"https://images.fixture.test/"+id+"/away/"+i+".png"},records:[{type:"total",summary:"6-2"}],homeAway:"away"},{team:{id:"8",shortDisplayName:"Rivals "+i,logo:"https://images.fixture.test/"+id+"/home/"+i+".png"},records:[{type:"total",summary:"7-1"}],homeAway:"home"}]}]}));
 pending--;return r.fulfill({status:id==="basketball/wnba"?503:200,json:{events},headers:{"Access-Control-Allow-Origin":"*","Cross-Origin-Resource-Policy":"cross-origin"}}).catch(()=>{});
}if(u.pathname.endsWith("/standings"))return r.fulfill({json:{children:[{name:"Fixture Conference",standings:{entries:['0','1','2','3','4','5','6','7','8','9','98','99'].map(id=>({team:{id,displayName:id==='99'?'Rivals':'Team '+id},stats:[{name:'wins',abbreviation:'W',displayValue:'8'},{name:'losses',abbreviation:'L',displayValue:'2'}]}))}}]},headers:{"Access-Control-Allow-Origin":"*","Cross-Origin-Resource-Policy":"cross-origin"}});
const team={id:"7",n:"Test team",a:"TEST",l:"football/nfl",k:"NFL"};const away={team:{id:"7",shortDisplayName:"Test team"},score:"7",homeAway:"away"},home={team:{id:"8",shortDisplayName:"Rivals"},score:"10",homeAway:"home"};const reply=u.pathname.endsWith("/local-channels")?{zip:"62232",stations:[{callsign:"KTVI",channel:"2",network:"FOX",location:"St Louis, MO"}]}:u.pathname.endsWith("/setup")?{revision:1,data:{playlists:{t:"str",v:JSON.stringify([{id:"provider",type:discovery?"xtream":"m3u",url:(discovery||coldMySports)?"":"http://127.0.0.1:"+server.address().port+"/list.m3u"}])},sports_mine:{t:"str",v:JSON.stringify({teams:mySportsCheck?Array.from({length:followedTeamCount},(_,i)=>({...team,id:String(i+1),n:'Team '+(i+1),l:i===1?'hockey/nhl':i===8?'basketball/nba':toolbarCheck&&i>=9?extraSports[(i-9)%extraSports.length]:team.l})):[team]})}}}:u.pathname.endsWith("/scoreboard")?{events:[{id:"testgame",date:new Date().toISOString(),competitions:[{broadcasts:[{names:["FOX"]}],competitors:[away,home]}]}]}:u.pathname.endsWith("/teams")?{sports:[{leagues:[{teams:[away,home]}]}]}:u.pathname.endsWith("/playlists")?{playlists:[{id:"provider",name:"Approved fixture",type:discovery?"xtream":"m3u",enabled:true}]}:[];console.log("fixture request",u.pathname);await r.fulfill({json:reply,headers:{"Access-Control-Allow-Origin":"*","Access-Control-Allow-Headers":"*","Cross-Origin-Resource-Policy":"cross-origin"}})});await page.goto("http://127.0.0.1:"+server.address().port);await page.evaluate(async({discovery,coldMySports})=>{brs.subscribe("observe",(e,d)=>{if(["error","warning","loaded","started","closed","debug"].includes(e))console.log(e,typeof d==="object"? (d.content||d.id||""):String(d))});const prefix=brs.deviceData.developerId+".nuviotv.";for(const key of ["integrations","integ_p1"])localStorage.setItem(prefix+key,JSON.stringify({nuvioAccess:"test-fixture-token"}));localStorage.setItem(prefix+"iptvLists",JSON.stringify(coldMySports?[]:[{id:discovery?"acct_provider":"fixture",acct:discovery?"provider":"",account:discovery,type:discovery?"xtream":"m3u",name:"Fixture",on:true,url:discovery?"":location.origin+"/list.m3u",server:"",user:"",pass:"",epg:location.origin+"/guide.xml"}]));await brs.initialize({extensions:new Map([[brs.SupportedExtension.SceneGraph,"./brs-sg.js"]])},{debugToConsole:true});brs.execute("RoosterTV.zip",await (await fetch("/channel.zip")).arrayBuffer(),{clearDisplayOnExit:false})},{discovery,coldMySports});await page.waitForTimeout(12500);
const key=async value=>{await page.keyboard.press(value);await page.waitForTimeout(100)};
const wait=async (check,label)=>{for(let i=0;i<(discovery?1600:600)&&!check();i++){await page.waitForTimeout(150);if(i%200===199)console.log('WAIT',label,JSON.stringify({handler:sheets.at(-1)?.handler,subtitle:sheets.at(-1)?.config?.subtitle,calls:scheduleCalls.length}));}assert.ok(check(),label+"; "+JSON.stringify({handler:sheets.at(-1)?.handler,subtitle:sheets.at(-1)?.config?.subtitle,calls:scheduleCalls.length}))};
const current=()=>sheets.at(-1);
const choose=makeChoose({current,sheets,observer,getFocus:()=>focus,key,wait});
const ready=async total=>wait(()=>current()?.handler==="rsEvents"&&current().config.subtitle.includes(`${total}/${total} leagues loaded`),"All active feeds completed");
const count=()=>current().config.items.filter(item=>item.id.startsWith("event:")).length;
for(const value of ["Enter","ArrowLeft",...Array(6).fill("ArrowDown"),"Enter"])await key(value);
await wait(()=>(current()?.handler==="rstvSports"||current()?.config?.mySports),"My Sports opened");
if(mySportsCheck){
 assert.equal(teamScheduleCalls.length,8);
 assert.equal(current().config.rows.length,5);
 assert.equal(current().config.rows[0].count,4*upcomingPerTeam);
 assert.equal(current().pool,20);
 await wait(()=>current().config.standings.length===4,'My Sports contextual standings');
 assert.ok(current().config.standings.filter(x=>x.selected).length===2);
 await page.waitForTimeout(450);
 fs.writeFileSync(path.join(process.env.TEMP,'rooster-my-sports-state.json'),JSON.stringify(current(),null,2));
 await page.screenshot({path:path.join(process.env.TEMP,'rooster-my-sports-first.png')});
 if(toolbarCheck){
  assert.ok(current().config.sports.length>8,'Many followed sports fixture');
  await choose('refresh',{activate:false});
  assert.ok(current().config.items.some(x=>x.id==='refresh'),'Last toolbar control is rendered');
  await page.screenshot({path:path.join(process.env.TEMP,'rooster-my-sports-toolbar.png')});
  await choose('my',{activate:false});
  assert.ok(current().config.items.some(x=>x.id==='my'),'First toolbar control restored');
 }
 await choose('scores');
 await wait(()=>current().config.hideScores===true,'My Sports hidden scores');
 assert.ok(current().rendered.slots.every(x=>x.away===''&&x.home===''));
 await choose('scores');
 assert.ok(current().config.sports.includes('Basketball'),'Sport beyond first team page remains selectable');
 await choose('sport:Basketball');
 await wait(()=>current()?.config?.sport==='Basketball'&&current().config.rows[0].count===upcomingPerTeam,'Sport searches all followed pages');
 assert.equal(current().config.rows[1].title,'Team 9');
 const otherSport=current().config.sports.find(x=>x==='Hockey');
 assert.ok(otherSport,'Mixed followed sports fixture');
 await choose('sport:'+otherSport);
 await wait(()=>current().config.sport===otherSport&&current().config.rows[0].count===upcomingPerTeam,'Followed sport filter');
 assert.equal(current().config.rows.length,2);
 await choose('sport:all');
 await wait(()=>current()?.config?.mySports&&current().config.sport==='all','All followed sports restored');
 if(seasonCheck){
  assert.equal(current().config.rows[1].count,150,'First season page bound');
  await choose('gamesNext');
  await wait(()=>current()?.config?.mySports&&current().config.schedulePage===1,'Second season page');
  assert.equal(current().config.rows.length,4,'History page has team rows');
  assert.equal(current().config.rows[0].count,50,'Final fifty games remain reachable');
  assert.ok(Date.parse(current().config.hero.start)<Date.now()-120*86400000,'Full season history survives Calendar window');
  assert.ok(!current().config.items.some(x=>x.id==='gamesNext'),'No repeated final season page');
  await page.screenshot({path:path.join(process.env.TEMP,'rooster-my-sports-season.png')});
  await choose('gamesPrevious');
  await wait(()=>current()?.config?.mySports&&current().config.schedulePage===0,'First season page restored');
  assert.equal(current().config.rows[0].count,400);
  console.log('Roku My Sports full 200-game season, beyond-window history and bounded continuation passed');
 }
 const firstPageCalls=teamScheduleCalls.length;
 await choose('row:0:0');
 await wait(()=>current()?.handler==='rstvGame','My Sports game details');
 const myChannel=current().config.items.find(x=>x.id.startsWith('ch:'));assert.ok(myChannel,'My Sports channel matching');
 await choose(myChannel.id,{activate:false});await key('Enter');
 await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
 if(coldMySports)assert.ok(matches.at(-1)?.matches?.[0]?.key?.startsWith('acct_provider:'),'Cold start uses account source');
 await key('Escape');await page.waitForTimeout(400);await key('Escape');
 await wait(()=>current()?.config?.mySports&&observer.focusId==='row:0:0','My Sports exact playback return');
 console.log('Roku My Sports score visibility, sport filter and exact HLS return passed');
 await choose('row:0:0',{activate:false});
 for(let i=0;i<8;i++){await key('ArrowRight');await wait(()=>observer.focusId==='row:0:'+(i+1),'My Sports horizontal focus');}
 assert.equal(observer.focusId,'row:0:8');
 assert.ok(current().starts.upcoming>0);
 assert.equal(teamScheduleCalls.length,firstPageCalls);
 await choose('teamsNext');
 await wait(()=>current()?.config?.mySports&&current().config.teamPage===1,'Second followed-team schedules');
 assert.deepEqual([...new Set(teamScheduleCalls.slice(firstPageCalls))],['5','6','7','8']);
 for(let teamPage=2;teamPage<Math.ceil(followedTeamCount/4);teamPage++){
  const beforeCalls=teamScheduleCalls.length;
  await choose('teamsNext');
  await wait(()=>current()?.config?.mySports&&current().config.teamPage===teamPage,'Followed-team page '+teamPage);
  const expected=Array.from({length:Math.min(4,followedTeamCount-teamPage*4)},(_,i)=>String(teamPage*4+i+1));
  assert.deepEqual([...new Set(teamScheduleCalls.slice(beforeCalls))],expected);
  assert.equal(current().config.rows[0].count,expected.length*upcomingPerTeam,'Previous team schedules are released');
  assert.equal(current().pool,20,'Card pool stays bounded across all follows');
 }
 assert.equal(current().config.rows[0].count,((followedTeamCount-1)%4+1)*upcomingPerTeam);
 assert.ok(!current().config.items.some(x=>x.id==='teamsNext'));
 await page.screenshot({path:path.join(process.env.TEMP,'rooster-my-sports.png')});
 console.log('Roku My Sports future schedules, bounded team/game pages and endpoint dedup passed');
 if(followedTeamCount>9){assert.deepEqual(errors,[]);console.log('Roku My Sports all '+followedTeamCount+' followed teams reachable with four schedules per page');return;}
}
await choose("allEvents");
const catalog=JSON.parse(fs.readFileSync(path.resolve(__dirname,"../assets/sports-leagues.json"),"utf8"));
const feeds=catalog.filter(l=>l.regions.includes("US")&&l.espnPath);
await ready(feeds.length);
assert.equal(scheduleCalls.length,feeds.length);assert.equal(peak,1);
assert.equal(count(),30);assert.ok(current().config.subtitle.includes(`${65+feeds.length-2} games`));
assert.ok(current().config.subtitle.includes("1 unavailable"));
assert.ok(scheduleCalls.some(call=>call.id==="basketball/mens-college-basketball"&&call.query==="50"));
console.log("Roku combined regional schedule loaded with one feed at a time, college query and partial-failure recovery");
await page.waitForTimeout(400);await page.screenshot({path:path.join(process.env.TEMP,"rooster-sports-all-events.png")});
const selectedGame=current().config.items.find(item=>item.id.startsWith("event:")).id;
if(discovery)assert.equal(categoryReads.length,0,'Guide startup reads category metadata only');
await choose(selectedGame);await wait(()=>current()?.handler==='rstvGame'&&matches.length>0,"Game matched");
if(discovery){
 assert.equal(categoryReads.length,categoryCount);assert.equal(matches.at(-1).matches.length,8);
 assert.ok(matches.at(-1).matches.every(row=>row.state==='plausible'&&row.category.cat===String(categoryCount)));
 assert.ok(!current().config.items.some(item=>/FOX News|FOX Sports 1|FOX Replay/.test(item.label)));
 const before=categoryReads.length;await choose('close');await choose(selectedGame);
 await wait(()=>current()?.handler==='rstvGame','Warm game cache');assert.equal(categoryReads.length,before);
 // Back out while a real category request is pending; its completion must not queue more work.
 holdCategory=true;await choose('retry');await wait(()=>!!releaseCategory,'Discovery request held');
 await key('Escape');await wait(()=>current()?.handler==='rsEvents','Cancelled discovery returns to Sports');
 const cancelledReads=categoryReads.length;releaseCategory();releaseCategory=null;await page.waitForTimeout(1800);
 assert.equal(categoryReads.length,cancelledReads,'Closed discovery cannot queue another category');
 await choose(selectedGame);await wait(()=>current()?.handler==='rstvGame','Cached game survives cancellation');
 if(categoryCount<=20){
  failCategory=true;await choose('retry');await wait(()=>current()?.handler==='rstvGame','Partial discovery completes');
  assert.ok(current().config.subtitle.includes('could not load'));
  await choose('retry');await wait(()=>current()?.handler==='rstvGame','Retry recovers failed category');
  assert.ok(!current().config.subtitle.includes('could not load'));
  console.log('Sports discovery: late category, eight compact hits, exclusions, warm cache, Back cancellation and retry passed');
 }else console.log('Sports discovery: 80 categories, 20000 unrelated feeds, eight retained hits, cache and Back cancellation passed');
 await page.waitForTimeout(300);await page.screenshot({path:path.join(process.env.TEMP,'rooster-sports-discovery-game.png')});
}
const channel=current().config.items.find(item=>item.id.startsWith("ch:"));assert.ok(channel,"Actual channel suggestion");for(let i=0;i<current().config.items.length+1 && focus!==current().config.items.indexOf(channel);i++)await key("ArrowUp");await key("Enter");
if(discovery)await wait(()=>ticketChannel!==null,'Account playback ticket requested');
await page.waitForFunction(()=>!document.querySelector("video").paused&&!document.querySelector("video").ended&&document.querySelector("video").currentTime>1,{}, {timeout:25000});
if(discovery){assert.equal(ticketChannel,String(categoryCount*1000+3));assert.equal(categoryReads.at(-1),String(categoryCount));}
await key("Escape");await page.waitForTimeout(400);await key("Escape");await wait(()=>current()?.handler==="rsEvents","Sports restored after playback");
assert.equal(current().config.items[focus].id,selectedGame);
const dialogs=sheets.filter(sheet=>sheet.handler==="rstvGame").length;
await choose(selectedGame,{activate:false});await page.keyboard.down("Enter");await page.waitForTimeout(950);await page.keyboard.up("Enter");
await page.waitForFunction(()=>!document.querySelector("video").paused&&document.querySelector("video").currentTime>1,{}, {timeout:25000});
assert.equal(sheets.filter(sheet=>sheet.handler==="rstvGame").length,dialogs,"Hold OK tunes directly without opening game info");
await key("Escape");await page.waitForTimeout(400);await key("Escape");await wait(()=>current()?.view&&current().config.items[focus]?.id===selectedGame,"Hold OK playback restores selected game");
console.log("Hold OK tuned the best matched channel directly and restored Sports after playback");
if(mySportsCheck){
 holdTeamSchedule=true;await choose('my');
 await wait(()=>current()?.handler==='rstvSportsLoading'&&releaseTeamSchedule,'Held My Sports schedule');
 await choose('cancel',{activate:false});await key('Enter');
 const calls=teamScheduleCalls.length,completed=sheets.filter(x=>x.config?.mySports).length;
 releaseTeamSchedule();await page.waitForTimeout(1800);
 assert.equal(teamScheduleCalls.length,calls,'Cancelled My Sports cannot request another schedule');
 assert.equal(sheets.filter(x=>x.config?.mySports).length,completed,'Cancelled My Sports cannot reopen its sheet');
 console.log('Roku My Sports Cancel stops pending schedule work without reopening');
}
assert.deepEqual(errors,[]);console.log("Roku All Events played fixture HLS beyond one second and restored the exact selected game on Back");
}finally{await b.close();server.close()}})().catch(e=>{console.error(e);process.exitCode=1;server.close()});
