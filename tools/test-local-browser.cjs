const fs=require('fs'),http=require('http'),path=require('path'),assert=require('node:assert/strict'),{chromium}=require('playwright');
const fixture=require('node:child_process').execFileSync('python',[path.join(__dirname,'local_browser_fixture.py')],{encoding:'utf8'}).trim();
const engine=path.join(process.env.USERPROFILE,'node_modules/brs-engine'),sg=path.join(process.env.USERPROFILE,'node_modules/brs-scenegraph');
const states=[],errors=[];let releases=0,localCalls=0,responseMode='ok',watching=false,navState;
const accountM3u=process.env.ROKU_LOCAL_ACCOUNT_M3U_CHECK==='1';
const discovery=process.env.ROKU_LOCAL_DISCOVERY_CHECK==='1'||accountM3u,categoryReads=[];let ticketChannel=null,m3uReads=0;
const categoryCount=Number(process.env.ROKU_LOCAL_DISCOVERY_CATEGORIES||80),discoveryRows=Number(process.env.ROKU_LOCAL_DISCOVERY_ROWS||250);
let holdCategory=false,releaseCategory,failPlayback=false,oversizeCategory=false;
const names=['KMOV HD','KMOV SD','KSDK HD','KTVI FOX HD','NBC Chicago','KSDKDT2',...Array.from({length:151},(_,i)=>'Search Feed '+i),...Array.from({length:350},(_,i)=>'Other Channel '+i)];
const playlistText=()=> '#EXTM3U\n'+[...names,...(accountM3u?Array.from({length:2000},(_,i)=>'Extra M3U channel '+i):[])].map((name,i)=>`#EXTINF:-1 tvg-id="c${i}" group-title="${i<6?'Local':'Other'}",${name}\nhttp://127.0.0.1:${server.address().port}/stream.m3u8`).join('\n')+'\n';
const stations=[{callsign:'KMOV',channel:'4',network:'CBS'},{callsign:'KSDK',channel:'5',network:'NBC'},{callsign:'KTVI',channel:'2',network:'FOX'},...Array.from({length:18},(_,i)=>({callsign:'KZZ'+i,channel:''+(10+i),network:'Independent'}))].map(row=>({...row,location:'St Louis, MO',distance:'12.4 mi'}));
const html='<body style="background:black;margin:0"><canvas id="display" width="1280" height="720"></canvas><video id="player" style="display:none"></video><script src="/lib/brs.api.js"></script>';
const server=http.createServer((req,res)=>{
 const u=req.url.split('?')[0];res.setHeader('Cross-Origin-Opener-Policy','same-origin');res.setHeader('Cross-Origin-Embedder-Policy','require-corp');
 if(u==='/'){res.setHeader('Content-Type','text/html');return res.end(html)}
 if(u==='/list.m3u'){console.log('Fixture playlist served');return res.end(playlistText())}
 if(u==='/guide.xml')return res.end('<tv/>');
 if(u==='/stream.m3u8'||/^\/clip[\w-]*\.ts$/.test(u)){res.setHeader('Content-Type',u.endsWith('.m3u8')?'application/vnd.apple.mpegurl':'video/mp2t');return res.end(fs.readFileSync(path.join(__dirname,'fixtures/calendar-video',u==='/stream.m3u8'?'watch.m3u8':u.slice(1))))}
 const known={'/channel.zip':fixture,'/lib/brs-sg.js':path.join(sg,'lib/brs-sg.js'),'/assets/common.zip':path.join(sg,'assets/common.zip')};
 const file=known[u]||(/^\/(lib|assets)\/[\w.-]+$/.test(u)?path.join(engine,u):null);
 if(file&&fs.existsSync(file)){if(u.endsWith('.js'))res.setHeader('Content-Type','text/javascript');return fs.createReadStream(file).pipe(res)}res.writeHead(404);res.end();
});
(async()=>{
 await new Promise(r=>server.listen(0,'127.0.0.1',r));const browser=await chromium.launch({headless:true,channel:'msedge'});
 try{
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  page.on('pageerror',error=>errors.push(error.message));
  page.on('console',message=>{
   const raw=message.text(),at=raw.indexOf('LOCAL_STATE ');
   const nav=raw.indexOf('LOCAL_NAV_STATE ');if(nav>=0){navState=JSON.parse(raw.slice(nav+16).trim());return;}
   const watch=raw.indexOf('LOCAL_WATCH ');if(watch>=0)watching=JSON.parse(raw.slice(watch+12).trim()).on;
   if(at>=0){states.push(JSON.parse(raw.slice(at+12).trim()));return}
   if(raw.includes('LOCAL_RELEASE'))releases++;
   if(process.env.ROKU_LOCAL_TRACE&&/LOCAL_/.test(raw))console.log(raw);
   if(/error|exception|runtime|type mismatch/i.test(raw))console.log(raw.slice(0,900));
   if(/runtime error|type mismatch|SyntaxError/i.test(raw))errors.push(raw);
  });
  await page.context().route('https://**/*',async route=>{
   const u=new URL(route.request().url());let reply=[],heldForCancel=false;
   console.log('Fixture request',u.pathname);
   if(u.pathname.endsWith('/local-channels')){
    localCalls++;const mode=responseMode;
    if(mode==='slow')await new Promise(r=>setTimeout(r,2500));
    if(mode==='fail')return route.fulfill({status:503,json:{error:'Fixture unavailable'},headers:{'Access-Control-Allow-Origin':'*'}});
    reply={zip:'62232',area:'Fixture City, IL',stations};
   }else if(u.pathname.endsWith('/setup'))reply={revision:1,data:{playlists:{t:'str',v:JSON.stringify([{id:'provider',type:'m3u',url:`http://127.0.0.1:${server.address().port}/list.m3u`}])}}};
   else if(u.pathname.endsWith('/playlists'))reply={playlists:[{id:'provider',name:'Approved fixture',type:'m3u',enabled:true}]};
   const sourceRows=[{id:'provider',name:'Approved fixture',type:accountM3u?'m3u':'xtream',enabled:true},...(accountM3u?[{id:'unused',name:'Other source',type:'xtream',enabled:true}]:[])];
   if(discovery&&u.pathname.endsWith('/setup'))reply={revision:1,data:{playlists:{t:'str',v:JSON.stringify(sourceRows)}}};
   if(discovery&&u.pathname.endsWith('/playlists'))reply={playlists:sourceRows};
   if(discovery&&u.pathname.endsWith('/catalog')){
    assert.equal(route.request().headers().authorization,'Bearer test-fixture-token','Account catalog reads keep account authorization');
    assert.equal(u.searchParams.get('playlistId'),accountM3u&&u.searchParams.get('kind')!=='m3u'?'unused':'provider');
    if(u.searchParams.get('kind')==='m3u'){m3uReads++;reply={text:playlistText()};}
    else if(u.searchParams.get('action')==='get_live_categories')reply=Array.from({length:categoryCount},(_,i)=>({category_id:String(i+1),category_name:'Category '+(i+1)}));
    else if(u.searchParams.get('action')==='get_live_streams'){
     const category=u.searchParams.get('category_id');assert.ok(category,'Local discovery never requests an unfiltered lineup');categoryReads.push(category);
     if(failPlayback){failPlayback=false;return route.fulfill({status:503,json:{error:'Fixture provider unavailable'},headers:{'Access-Control-Allow-Origin':'*'}});}
     if(oversizeCategory){oversizeCategory=false;return route.fulfill({json:[{stream_id:999999,category_id:category,name:'Oversized unrelated record',unusedPayload:'x'.repeat(4*1024*1024)}],headers:{'Access-Control-Allow-Origin':'*'}});}
     if(holdCategory){holdCategory=false;heldForCancel=true;await new Promise(resolve=>{releaseCategory=resolve});}
     reply=(!accountM3u&&category===String(categoryCount)?names:Array.from({length:discoveryRows},(_,i)=>'Unrelated feed '+i)).map((name,i)=>({stream_id:Number(category)*1000+i,name,category_id:category,epg_channel_id:'c'+i}));
    }
   }
   if(discovery&&u.pathname.endsWith('/stream-ticket')){ticketChannel=u.searchParams.get('id');assert.equal(u.searchParams.get('playlistId'),'provider');reply={ticket:'approved-fixture'};}
   if(discovery&&(u.pathname.endsWith('/hls')||/\/clip\d+\.ts$/.test(u.pathname))){
    assert.equal(route.request().headers().authorization,undefined,'Video uses the signed ticket without an account header');
    const name=u.pathname.endsWith('/hls')?'watch.m3u8':u.pathname.split('/').pop();
    return route.fulfill({body:fs.readFileSync(path.join(__dirname,'fixtures/calendar-video',name)),contentType:name.endsWith('.m3u8')?'application/vnd.apple.mpegurl':'video/mp2t',headers:{'Access-Control-Allow-Origin':'*','Cross-Origin-Resource-Policy':'cross-origin'}});
   }
   await route.fulfill({json:reply,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Cross-Origin-Resource-Policy':'cross-origin'}}).catch(error=>{if(!heldForCancel)throw error});
  });
  await page.goto(`http://127.0.0.1:${server.address().port}`);
  await page.evaluate(async({discovery,accountM3u})=>{
   brs.subscribe('observe',(e,d)=>{if(['error','warning','debug'].includes(e))console.log(e,typeof d==='object'?(d.content||d.id||''):String(d))});
   const prefix=brs.deviceData.developerId+'.nuviotv.';
   localStorage.setItem(prefix+'profiles',JSON.stringify([{id:'n1',name:'Fixture',remote:1,color:'',avatar:'',pin:false}]));
   localStorage.setItem(prefix+'settings',JSON.stringify({active:'n1',shared:true}));
   for(const key of ['integrations','integ_n1'])localStorage.setItem(prefix+key,JSON.stringify({nuvioAccess:'test-fixture-token'}));
   localStorage.setItem(prefix+'iptvLists',JSON.stringify([{id:'acct_provider',acct:'provider',account:true,type:discovery&&!accountM3u?'xtream':'m3u',name:'Fixture',on:true,url:discovery?'':location.origin+'/list.m3u',server:'',user:'',pass:'',epg:location.origin+'/guide.xml'},...(accountM3u?[{id:'acct_unused',acct:'unused',account:true,type:'xtream',name:'Other source',on:true,url:'',server:'',user:'',pass:''}]:[])]));
   await brs.initialize({extensions:new Map([[brs.SupportedExtension.SceneGraph,'./brs-sg.js']])},{debugToConsole:true});
   brs.execute('RoosterTV.zip',await(await fetch('/channel.zip')).arrayBuffer(),{clearDisplayOnExit:false});
  },{discovery,accountM3u});
  await page.waitForTimeout(12500);
  const current=()=>states.at(-1),key=async value=>{await page.keyboard.press(value);await page.waitForTimeout(130)};
  const wait=async(check,label)=>{for(let i=0;i<(discovery?1800:400)&&!check();i++)await page.waitForTimeout(100);if(!check())await page.screenshot({path:path.join(process.env.TEMP,'rooster-local-failure.png')});assert.ok(check(),label+' '+JSON.stringify(current()))};
  const choose=async(id,activate=true)=>{
   for(let i=0;i<220;i++){
    const s=current();assert.ok(s,'Local view rendered');if(s.focus===id){if(activate)await key('Enter');return}
    const row=s.config.items.findIndex(item=>item.id===id),action=s.config.actions.findIndex(item=>item.id===id);
    assert.ok(row>=0||action>=0,'Control '+id+' exists');
    if(row>=0)await key(s.index<row?'ArrowDown':'ArrowUp');
    else if(s.index>=0)await key('ArrowUp');
    else await key(s.config.actions.findIndex(item=>item.id===s.focus)<action?'ArrowRight':'ArrowLeft');
   }throw new Error('Could not focus '+id);
  };
  const navigate=async id=>{
   await page.waitForTimeout(250);
   for(let i=0;i<4&&!navState?.focused;i++)await key('ArrowLeft');
   await wait(()=>navState?.focused,'Navigation focused');
   const target=navState.ids.indexOf(id);assert.ok(target>=0,'Navigation route '+id);
   for(let i=0;i<30&&navState.index!==target;i++){
    const before=navState.index;await key(before<target?'ArrowDown':'ArrowUp');
    await wait(()=>navState.index!==before,'Navigation moved');
   }
   assert.equal(navState.index,target);await key('Enter');
  };
  for(const value of ['Enter','ArrowLeft',...Array(5).fill('ArrowDown'),'Enter'])await key(value);
  await wait(()=>current()?.config.status==='3 matched · 21 stations and subchannels','Station ranking finished');
  if(discovery)assert.equal(categoryReads.length,categoryCount,'All unopened categories were scanned once');
  assert.equal(current().config.items[0].action,'2 feeds');assert.equal(current().config.items[1].action,'Play');assert.equal(current().pool,5);
  await page.screenshot({path:path.join(process.env.TEMP,'rooster-local-rows.png')});
  await choose('station:0');await wait(()=>current().config.title==='KMOV  CBS','Multi-feed picker');
  assert.equal(current().config.items.length,2);const feed=current().config.items[1].id;
  if(discovery&&!accountM3u&&process.env.ROKU_LOCAL_PLAY_FAILURE_CHECK==='1'){
   failPlayback=true;await choose(feed);await wait(()=>current().config.status.includes('Channel unavailable'),'Failed category returns to Local with retry');
   assert.equal(watching,false);assert.equal(ticketChannel,null);
  }
  if(discovery&&!accountM3u&&process.env.ROKU_LOCAL_PLAY_CANCEL_CHECK==='1'){
   holdCategory=true;releaseCategory=null;await choose(feed);await wait(()=>Boolean(releaseCategory),'Playback category request held');
   const atCancel=categoryReads.length,releaseBefore=releases;
   await navigate('home');
   await wait(()=>releases>releaseBefore,'Leaving a pending Local playback releases its view');
   releaseCategory();await page.waitForTimeout(700);
   assert.equal(watching,false,'A released category response must not start playback');
   assert.equal(categoryReads.length,atCancel);assert.equal(ticketChannel,null);
   const stateBefore=states.length;
   await navigate('local');
   await wait(()=>states.length>stateBefore&&current().config.status==='3 matched · 21 stations and subchannels','Return after abandoned playback');
   await choose('station:0');await wait(()=>current().config.title==='KMOV  CBS','Picker after abandoned playback');
  }
  await choose(feed);await wait(()=>watching,'Selected Local feed opens fullscreen');
  await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
  const beforeReturn=states.length;
  for(let attempt=0;attempt<2&&watching;attempt++){
   await key('Escape');for(let i=0;i<15&&watching;i++)await page.waitForTimeout(100);
  }
  await wait(()=>!watching&&states.length>beforeReturn&&current().focus===feed,'Playback restores selected feed');
  if(discovery&&!accountM3u){assert.equal(ticketChannel,String(categoryCount*1000+1));assert.equal(categoryReads.filter(id=>id===String(categoryCount)).length,2+(process.env.ROKU_LOCAL_PLAY_CANCEL_CHECK==='1'?1:0)+(process.env.ROKU_LOCAL_PLAY_FAILURE_CHECK==='1'?1:0),'Playback loads only its selected category');}
  if(accountM3u){assert.equal(ticketChannel,null);assert.ok(m3uReads>=2,'Discovery and selected-category playback unwrap account M3U text');}
  await page.waitForTimeout(350);
  await key('Escape');await wait(()=>current().focus==='station:0','Back restores station');
  await choose('station:20');await wait(()=>current().config.title.startsWith('KZZ17'),'Unmatched station');
  const beforeSearchReads=categoryReads.length;
  await choose('search');await wait(()=>current().config.items.length===150&&(!current().config.status||current().config.status.includes('first matching')),'Search cap');
  if(discovery&&!accountM3u)assert.equal(categoryReads.length,beforeSearchReads+1,'Search starts with the known Local category and stops at 150');
  assert.equal(current().pool,5);await choose(current().config.items[149].id,false);assert.equal(current().first,146);
  await page.screenshot({path:path.join(process.env.TEMP,'rooster-local-search-last.png')});
  await key('Escape');await wait(()=>current().focus==='station:20','Offscreen station focus restored');
  if(discovery){
   const before=categoryReads.length,callsBefore=localCalls,stateBefore=states.length;
   await navigate('local');
   await wait(()=>states.length>stateBefore&&current().config.status==='3 matched · 21 stations and subchannels','Warm Local entry');
   assert.equal(localCalls,callsBefore+1);assert.equal(categoryReads.length,before,'Warm Local entry reuses compact station matches');
   if(process.env.ROKU_LOCAL_QUEUE_CHECK==='1'){
    holdCategory=true;releaseCategory=null;await choose('retry');await wait(()=>Boolean(releaseCategory),'Category scan request held');
    const atCancel=categoryReads.length,releaseBefore=releases;
    await navigate('home');
    await wait(()=>releases>releaseBefore,'Leaving Local stops category discovery');
    releaseCategory();await page.waitForTimeout(700);
    assert.equal(categoryReads.length,atCancel,'A stopped discovery queue must not request the next category');
    const stateBefore=states.length;
    await navigate('local');
    await wait(()=>states.length>stateBefore&&current().config.status==='3 matched · 21 stations and subchannels','Return after queue cancellation');
    assert.equal(categoryReads.length,atCancel,'Returning uses the last completed compact cache');
   }
  }
  if(discovery&&process.env.ROKU_LOCAL_BOUNDS_CHECK==='1'){
   oversizeCategory=true;await choose('retry');
   await wait(()=>current().config.status.includes('Some categories could not load'),'Oversized category rejected');
   assert.equal(current().config.items.length,21,'A failed category keeps the station list usable');
   await choose('retry');await wait(()=>current().config.status==='3 matched · 21 stations and subchannels','Oversized category retry recovers');
  }
  const beforeRecovery=categoryReads.length;
  responseMode='fail';await choose('retry');await wait(()=>current().config.status.includes('Could not load stations'),'Failed request visible');
  responseMode='ok';await choose('retry');await wait(()=>current().config.status==='3 matched · 21 stations and subchannels','Retry recovers');
  if(discovery)assert.equal(categoryReads.length,beforeRecovery+categoryCount,'Refresh bypasses the compact cache');
  responseMode='slow';const beforeCalls=localCalls;await choose('retry');await wait(()=>localCalls>beforeCalls,'Slow request started');const calls=localCalls,releaseBefore=releases;
  await key('Escape');await key('ArrowUp');await key('Enter');
  await wait(()=>releases>releaseBefore,'Leaving Local releases view and task');
  const before=states.length;await page.waitForTimeout(3200);assert.equal(states.length,before,'Stale result cannot reopen Local');
  assert.ok(calls>=4);assert.deepEqual(errors,[]);
  console.log('Roku Local: 21 stations, ranked multi-feed picker, HLS playback/Back, 150-result search, five pooled rows, retry, and cancellation passed');
  if(discovery)console.log('Roku Local unopened-category discovery, category-scoped playback and exact source/channel passed');
  if(accountM3u)console.log('Roku account M3U JSON streaming, mixed sources, exact HLS playback and Back passed');
  if(process.env.ROKU_LOCAL_QUEUE_CHECK==='1')console.log('Roku leaving Local cancels a held category queue and preserves the completed compact cache');
  if(process.env.ROKU_LOCAL_PLAY_CANCEL_CHECK==='1')console.log('Roku leaving pending Local playback rejects late category results and permits a fresh exact playback');
  if(process.env.ROKU_LOCAL_PLAY_FAILURE_CHECK==='1')console.log('Roku failed category playback returns to Local and can be retried');
  if(process.env.ROKU_LOCAL_BOUNDS_CHECK==='1')console.log('Roku rejects category replies over 4 MiB, retains other matches and recovers on refresh');
 }finally{await browser.close();server.close()}
})().catch(error=>{console.error(error);process.exitCode=1;server.close()});
