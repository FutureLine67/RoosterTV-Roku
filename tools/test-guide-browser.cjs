const saveRaceCheck=process.env.ROKU_GUIDE_SAVE_RACE_CHECK==='1';let holdCalendarWrite=false,releaseCalendarWrite,calendarWritesCompleted=0;
const toggleCheck=process.env.ROKU_GUIDE_CALENDAR_TOGGLE_CHECK==='1';let calendarConflict=false,calendarConflicts=0,calendarReadFailure=false,holdCalendarRead=false,releaseCalendarRead;
if(toggleCheck)process.env.ROKU_GUIDE_CALENDAR_CHECK='1';
const previewCheck=process.env.ROKU_GUIDE_PREVIEW_CHECK==='1';
const accountXtreamCheck=process.env.ROKU_GUIDE_ACCOUNT_XTREAM_CHECK==='1';let accountEpgReads=0;
const metadataCheck=process.env.ROKU_GUIDE_METADATA_CHECK==='1';
if(metadataCheck)process.env.ROKU_GUIDE_CALENDAR_CHECK='1';
const accountHistoryCheck=process.env.ROKU_GUIDE_HISTORY_CHECK==='1';let accountHistoryPuts=0,accountHistoryConflicts=0;
const calendarCheck=process.env.ROKU_GUIDE_CALENDAR_CHECK==='1'||metadataCheck;let setupDocument=null,setupWrites=0,sheet=null,sheetFocus=0,watching=false,streamRequests=0;const calendarStates=[];
const fs=require('fs'),http=require('http'),path=require('path'),assert=require('node:assert/strict'),{chromium}=require('playwright');
const fixture=require('node:child_process').execFileSync('python',[path.join(__dirname,'guide_browser_fixture.py')],{encoding:'utf8'}).trim();
const toolRoot=process.env.ROKU_TOOLS_ROOT||path.join(process.env.USERPROFILE,'node_modules');
const engine=path.join(toolRoot,'brs-engine'),sg=path.join(toolRoot,'brs-scenegraph');
const history=[];let guideReads=0;
const states=[],errors=[],categoryReads=[],navigation=[];const lazy=process.env.ROKU_GUIDE_LAZY_CHECK==='1';
const names=['KMOV HD','KMOV SD','KSDK HD','KTVI FOX HD',...Array.from({length:76},(_,i)=>'Other Channel '+i)];
const html='<body style="background:black;margin:0"><canvas id="display" width="1280" height="720"></canvas><video id="player" style="display:none"></video><script src="/lib/brs.api.js"></script>';
const server=http.createServer((req,res)=>{
 const u=req.url.split('?')[0];res.setHeader('Cross-Origin-Opener-Policy','same-origin');res.setHeader('Cross-Origin-Embedder-Policy','require-corp');
 if(u==='/'){res.setHeader('Content-Type','text/html');return res.end(html)}
 if(u==='/list.m3u')return res.end(`#EXTM3U x-tvg-url="http://127.0.0.1:${server.address().port}/guide.xml"\n`+names.map((name,i)=>`#EXTINF:-1 tvg-id="c${i}" group-title="${i<4?'Local':'Category '+i}",${name}\nhttp://127.0.0.1:${server.address().port}/stream.m3u8`).join('\n')+'\n');
 if(u==='/guide.xml'){
  guideReads++;
  if(calendarCheck)console.log('Guide fixture XML requested');
  if(!calendarCheck)return res.end('<tv/>');
  const stamp=value=>new Date(value).toISOString().replace(/[-:T]/g,'').slice(0,14)+' +0000';
  const base=Math.floor(Date.now()/1800000)*1800000;let xml='<tv>';
  names.forEach((name,index)=>{xml+=`<channel id="c${index}"><display-name>${name}</display-name></channel>`;for(let slot=-1;slot<5;slot++)xml+=`<programme channel="c${index}" start="${stamp(base+slot*1800000)}" stop="${stamp(base+(slot+1)*1800000)}"><title>Guide programme ${index} slot ${slot}</title>${metadataCheck?`<desc>Programme description from the provider.</desc><category>Drama</category><episode-num system="xmltv_ns">1.4.</episode-num><episode-num system="onscreen">S2E5 Finale</episode-num><icon src="http://127.0.0.1:${server.address().port}/poster.png"/>`:""}</programme>`});
  return res.end(xml+'</tv>');
 }
 if(u==='/player_api.php'){
  const params=new URL(req.url,'http://fixture.test').searchParams,action=params.get('action');res.setHeader('Content-Type','application/json');
  if(process.env.ROKU_GUIDE_TRACE)console.log('GUIDEHTTP',action,params.get('category_id'));
  if(metadataCheck&&action==='get_short_epg'){
   const now=Math.floor(Date.now()/1800000)*1800,b64=text=>Buffer.from(text).toString('base64');
   return res.end(JSON.stringify({epg_listings:[{start_timestamp:now-1800,stop_timestamp:now+7200,title:b64('Xtream programme'),description:b64('Xtream provider description.'),category:'Sports',episode:'S3E7',cover:`http://127.0.0.1:${server.address().port}/poster.png`}]}));
  }
  if(action==='get_live_categories')return res.end(JSON.stringify(Array.from({length:80},(_,i)=>({category_id:String(i),category_name:'Category '+i}))));
  if(action==='get_live_streams'){
   const category=params.get('category_id');assert.ok(category,'Lazy Guide never requests the entire provider lineup');categoryReads.push(category);
   return res.end(JSON.stringify(['KSDK','KMOV','Other'].map((name,i)=>({stream_id:Number(category)*10+i+1,name:name+' category '+category,epg_channel_id:'c'+i,category_id:category}))));
  }
  return res.end('{}');
 }
 if(u==='/stream.m3u8'||/^\/clip[\w-]*\.ts$/.test(u)){if(u==='/stream.m3u8')streamRequests++;res.setHeader('Content-Type',u.endsWith('.m3u8')?'application/vnd.apple.mpegurl':'video/mp2t');return res.end(fs.readFileSync(path.join(__dirname,'fixtures/calendar-video',u==='/stream.m3u8'?'watch.m3u8':u.slice(1))))}
 const known={'/poster.png':path.join(__dirname,'../images/icon_hd.png'),'/channel.zip':fixture,'/lib/brs-sg.js':path.join(sg,'lib/brs-sg.js'),'/assets/common.zip':path.join(sg,'assets/common.zip')};
 const file=known[u]||(/^\/(lib|assets)\/[\w.-]+$/.test(u)?path.join(engine,u):null);
 if(file&&fs.existsSync(file)){if(u.endsWith('.js'))res.setHeader('Content-Type','text/javascript');return fs.createReadStream(file).pipe(res)}res.writeHead(404);res.end();
});
(async()=>{
 await new Promise(r=>server.listen(0,'127.0.0.1',r));const browser=await chromium.launch({headless:true,channel:'msedge'});
 try{
  const page=await browser.newPage({viewport:{width:1280,height:720}});
  page.on('pageerror',error=>errors.push(error.message));
  page.on('console',message=>{const raw=message.text().trim();if(raw.startsWith('GUIDEHISTORY '))history.push(JSON.parse(raw.slice(13).trim()));});
  page.on('console',message=>{const raw=message.text();if(raw.startsWith('GUIDECALWRITE completed'))calendarWritesCompleted++;const at=raw.indexOf('GUIDESTATE '),nav=raw.indexOf('GUIDE_NAV_ORDER ');const sh=raw.indexOf('GUIDESHEET '),fo=raw.indexOf('GUIDEFOCUS '),wa=raw.indexOf('GUIDEWATCH '),ca=raw.indexOf('GUIDECALSTATE ');if(sh>=0)sheet=JSON.parse(raw.slice(sh+11).trim());if(fo>=0)sheetFocus=parseInt(raw.slice(fo+11).trim(),10);if(wa>=0)watching=JSON.parse(raw.slice(wa+11).trim()).on;if(ca>=0)calendarStates.push(JSON.parse(raw.slice(ca+14).trim()));if(nav>=0)navigation.push(JSON.parse(raw.slice(nav+16).trim()));if(process.env.ROKU_GUIDE_TRACE&&/GUIDE|ERROR/.test(raw))console.log(raw);if(at>=0){states.push(JSON.parse(raw.slice(at+11).trim()));return}if(/runtime error|type mismatch|SyntaxError/i.test(raw))errors.push(raw);});
  await page.context().route('https://**/*',async route=>{
   const u=new URL(route.request().url());let reply=[];
   if(accountXtreamCheck&&u.pathname.endsWith('/catalog')){
    assert.equal(u.searchParams.get('playlistId'),'provider');
    assert.match(route.request().headers().authorization||'',/^Bearer /);
    const action=u.searchParams.get('action');
    assert.ok(['get_live_categories','get_live_streams','get_short_epg'].includes(action));
    if(action==='get_short_epg')accountEpgReads++;
    const result=await fetch(`http://127.0.0.1:${server.address().port}/player_api.php?`+u.searchParams.toString());
    return route.fulfill({json:await result.json(),headers:{'Access-Control-Allow-Origin':'*'}});
   }
if(route.request().method()==='OPTIONS')return route.fulfill({status:204,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'GET, POST, PUT, OPTIONS'}});
   if(u.pathname.endsWith('/setup'))reply={revision:1,data:lazy?{}:{playlists:{t:'str',v:JSON.stringify([{id:'provider',type:'m3u',url:`http://127.0.0.1:${server.address().port}/list.m3u`}])}}};
   else if(u.pathname.endsWith('/playlists'))reply={playlists:accountXtreamCheck?[{id:'provider',name:'Approved fixture',type:'xtream',enabled:true}]:lazy?[]:[{id:'provider',name:'Approved fixture',type:'m3u',enabled:true}]};
   if(accountHistoryCheck&&u.pathname.endsWith('/setup')){
    if(!setupDocument){setupDocument=reply;Object.assign(setupDocument.data,{recent:{t:'str',v:JSON.stringify(['provider|c0|KMOV HD'])},last_channel:{t:'str',v:'provider|c0|KMOV HD'},recent_p2:{t:'str',v:'["other-profile"]'},unrelated:{t:'str',v:'keep'}})}
    if(route.request().method()==='PUT'){
     const body=route.request().postDataJSON();assert.equal(body.baseRevision,setupDocument.revision);
     assert.equal(body.data.unrelated.v,'keep');assert.equal(body.data.recent_p2.v,'["other-profile"]');
     if(body.data.last_channel?.v==='provider|c2|KSDK HD'){
      accountHistoryPuts++;
      if(!accountHistoryConflicts++){
       setupDocument.revision++;setupDocument.data.remoteEdit={t:'str',v:'preserve concurrent change'};
       return route.fulfill({status:409,json:{error:'Conflict'},headers:{'Access-Control-Allow-Origin':'*'}});
      }
      assert.equal(body.data.remoteEdit.v,'preserve concurrent change');
     }
     setupDocument={revision:setupDocument.revision+1,data:body.data};
    }
    reply=setupDocument;
   }
   if(calendarCheck&&u.pathname.endsWith('/setup')){
    if(route.request().method()==='PUT'&&holdCalendarWrite){holdCalendarWrite=false;await new Promise(resolve=>releaseCalendarWrite=resolve);}
    if(route.request().method()==='GET'&&calendarReadFailure)return route.fulfill({status:503,json:{error:'Read unavailable'},headers:{'Access-Control-Allow-Origin':'*'}});
    if(route.request().method()==='GET'&&holdCalendarRead){holdCalendarRead=false;await new Promise(resolve=>releaseCalendarRead=resolve);}

    if(calendarConflict&&route.request().method()==='PUT'){calendarConflicts++;return route.fulfill({status:409,json:{error:'Calendar conflict'},headers:{'Access-Control-Allow-Origin':'*'}})}

    if(!setupDocument){setupDocument=reply;setupDocument.data.unrelated={t:'str',v:'keep'}}
    if(route.request().method()==='PUT'){
     const body=route.request().postDataJSON();assert.equal(body.baseRevision,setupDocument.revision);assert.equal(body.data.unrelated.v,'keep');
     setupDocument={revision:setupDocument.revision+1,data:body.data};setupWrites++;
    }
    reply=setupDocument;
   }
   await route.fulfill({json:reply,headers:{'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'*','Access-Control-Allow-Methods':'GET, POST, PUT, OPTIONS','Cross-Origin-Resource-Policy':'cross-origin'}});
  });
  await page.goto(`http://127.0.0.1:${server.address().port}`);
  await page.evaluate(async ({lazy,calendarCheck,accountHistoryCheck,accountXtreamCheck})=>{
   brs.subscribe('observe',(e,d)=>{if(['error','warning','debug'].includes(e))console.log(e,typeof d==='object'?(d.content||d.id||''):String(d))});
   const prefix=brs.deviceData.developerId+'.nuviotv.';
   if(calendarCheck||accountHistoryCheck){localStorage.setItem(prefix+'profiles',JSON.stringify([{id:'n1',name:'Fixture',remote:1,color:'',avatar:'',pin:false}]));localStorage.setItem(prefix+'settings',JSON.stringify({active:'n1',shared:true}))}
   const fixtureToken=(accountHistoryCheck||accountXtreamCheck)?'eyJhbGciOiJub25lIn0.'+btoa(JSON.stringify({sub:'history-fixture',exp:4102444800}))+'.fixture':'test-fixture-token';
   for(const key of ['integrations',(calendarCheck||accountHistoryCheck)?'integ_n1':'integ_p1'])localStorage.setItem(prefix+key,JSON.stringify({nuvioAccess:fixtureToken}));
   localStorage.setItem(prefix+'iptvLists',JSON.stringify([accountXtreamCheck?{id:'acct_provider',acct:'provider',account:true,type:'xtream',name:'Approved fixture',on:true}:lazy?{id:'fixture',type:'xtream',name:'Fixture',on:true,owner:'fixture-owner',shared:true,server:location.origin,user:'fixture',pass:'fixture'}:{id:calendarCheck?'acct_provider':'fixture',...(calendarCheck?{acct:'provider',account:true}:{}),type:'m3u',name:'Fixture',on:true,url:location.origin+'/list.m3u',epg:location.origin+'/guide.xml'}]));
   await brs.initialize({extensions:new Map([[brs.SupportedExtension.SceneGraph,'./brs-sg.js']])},{debugToConsole:true});
   brs.execute('RoosterTV.zip',await(await fetch('/channel.zip')).arrayBuffer(),{clearDisplayOnExit:false});
  },{lazy,calendarCheck,accountHistoryCheck,accountXtreamCheck});
  await page.waitForTimeout(12500);
  assert.deepEqual(navigation.at(-1)?.map(item=>item.id),['profile','home','search','library','calendar','live','local','sports','settings'],'Sidebar follows the installed Android TV order');
  for(const id of ['calendar','local','sports'])assert.equal(navigation.at(-1).find(item=>item.id===id).icon,'pkg:/images/ic_'+id+'.png','Sidebar icon for '+id);
  const current=()=>states.at(-1),key=async value=>{await page.keyboard.press(value);await page.waitForTimeout(250)};
  const wait=async(check,label)=>{for(let i=0;i<200&&!check();i++)await page.waitForTimeout(100);assert.ok(check(),label+' '+JSON.stringify(current()))};
  for(const value of ['Enter','ArrowLeft',...Array(4).fill('ArrowDown'),'Enter'])await key(value);
  if(lazy){
   const rail=async()=>{for(let i=0;i<8&&current()?.zone!=='rail';i++)await key('ArrowLeft');assert.equal(current().zone,'rail','Left reaches category rail across programme cells');};
   await wait(()=>current()?.active&&current().groups===82,'Lazy categories loaded');assert.equal(categoryReads.length,0);
   assert.equal(current().railPool,8);if(current().zone!=='rail')await rail();
   await key('ArrowDown');await key('ArrowDown');await key('Enter');
   await wait(()=>current().count===3&&current().group===2,'First category loads alone');assert.deepEqual(categoryReads,['0']);
   if(metadataCheck){
    await wait(()=>current()?.infoLine?.includes('S3E7')&&current()?.infoLine?.includes('Sports'),'Xtream episode and category reach header');
    await page.waitForTimeout(500);await key('ArrowDown');await key('ArrowUp');
    await wait(()=>!current().loading&&current().infoDesc==='Xtream provider description.','Xtream metadata survives startup refresh');
    await wait(()=>current()?.artStatus==='ready'&&current()?.artVisible,'Xtream artwork visible');
    await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-xtream-metadata.png')});
    console.log('Roku packaged Xtream decoded metadata and artwork passed with one loaded category');
   }

   if(accountXtreamCheck){await page.waitForTimeout(1800);await wait(()=>!current().loading,'Startup account refresh completed');}
   const beforeReuse=categoryReads.length;
   assert.ok(categoryReads.every(id=>id==='0'),'Initial refresh stays in the selected category');
   await rail();await key('Enter');await page.waitForTimeout(400);assert.equal(categoryReads.length,beforeReuse,'Current category is reused');
   await rail();await key('ArrowDown');await key('Enter');
   await wait(()=>current().count===3&&current().group===3,'Next category replaces loaded channels');assert.equal(categoryReads.length,beforeReuse+1);assert.equal(categoryReads.at(-1),'1');
   await rail();for(let i=0;i<10&&current().railIndex!==-1;i++)await key('ArrowUp');await key('Enter');
   await wait(()=>current().query==='KSDK'&&current().count===1,'Search stays within the loaded category');
   await page.waitForTimeout(1500);
   await wait(()=>current().query==='KSDK'&&current().count===1&&!current().loading,'Late account refresh retains category search');
   assert.ok(categoryReads.every(id=>id==='0'||id==='1'),'Refresh never reads unopened categories');
   await page.evaluate(()=>brs.sendKeyPress('info',0));await wait(()=>sheet?.handler==='liveOpts','Lazy channel options');
   const refresh=sheet.config.items.findIndex(item=>item.id==='refresh');assert.ok(refresh>=0);
   for(let i=0;i<refresh;i++)await key('ArrowDown');
   const beforeRefresh=categoryReads.length;await key('Enter');
   await wait(()=>categoryReads.length>beforeRefresh&&!current().loading&&current().query==='KSDK'&&current().count===1&&current().group===3,'Explicit refresh retains the selected source/category and search');
   assert.equal(categoryReads.length,beforeRefresh+1,'Refresh reads only the selected category');assert.equal(categoryReads.at(-1),'1');assert.deepEqual(errors,[]);
   if(metadataCheck)await wait(()=>current()?.infoLine?.includes('S3E7'),'Xtream metadata returns after explicit refresh');
   if(accountXtreamCheck){assert.ok(accountEpgReads>0);console.log('Account-managed Xtream EPG uses authenticated catalog without provider credentials');}
   console.log('Roku Guide lazy Xtream: 80 categories, zero eager channel reads, one category at a time, reuse and scoped search passed');return;
  }
  await wait(()=>current()?.active&&current().count===80,'Guide loaded');
  if(previewCheck){
   const choosePreview=async()=>{
    sheet=null;sheetFocus=-1;
    await page.evaluate(()=>brs.sendKeyPress('info'));
    await wait(()=>sheet?.handler==='liveOpts'&&sheet.config.items.some(item=>item.id==='preview'),'Guide preview control available');
    const index=sheet.config.items.findIndex(item=>item.id==='preview');
    for(let i=0;i<30&&sheetFocus!==index;i++)await key(sheetFocus<index?'ArrowDown':'ArrowUp');
    assert.equal(sheetFocus,index);await key('Enter');
   };
   await key('ArrowDown');await key('ArrowDown');await key('Enter');
   await wait(()=>current().playing!==''&&current().mode==='guide','Channel previews');
   await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
   assert.equal(history.length,0);
   const rows=current().rowPool;
   await choosePreview();
   await wait(()=>!current().previewEnabled&&!current().previewFrame&&!current().videoVisible&&current().playing===''&&current().infoWidth===1440,'Preview off releases video and widens header');
   assert.ok(await page.evaluate(()=>document.querySelector('video').paused));assert.equal(current().rowPool,rows);
   await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-preview-off.png')});
   await key('Enter');await wait(()=>watching,'Preview-off OK opens fullscreen');
   await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
   await wait(()=>history.length===1,'Fullscreen writes confirmed history');
   for(let i=0;i<2&&watching;i++){await key('Escape');await page.waitForTimeout(350)}
   await wait(()=>!watching&&current().mode==='guide'&&!current().previewEnabled&&!current().videoVisible,'Back respects disabled preview');
   for(let i=0;i<8&&current().zone!=='rail';i++)await key('ArrowLeft');
   await key('ArrowLeft');for(let i=0;i<4;i++)await key('ArrowUp');await key('Enter');
   const beforeReturn=states.length;await key('ArrowLeft');for(let i=0;i<4;i++)await key('ArrowDown');await key('Enter');
   await wait(()=>states.length>beforeReturn&&current().active&&current().count>0&&!current().previewEnabled,'Reopened Guide retains preview preference');
   await choosePreview();await wait(()=>current().previewEnabled&&current().previewFrame&&current().infoWidth===930,'Preview reenabled without a row-layout change');
   await key('Enter');await wait(()=>current().playing!==''&&current().mode==='guide','Reenabled preview starts again');
   await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
   assert.equal(watching,false);assert.equal(history.length,1,'Reenabled preview does not write history');
   await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-preview-on.png')});
   assert.deepEqual(errors,[]);
   console.log('Guide preview toggle stops decoder, preserves row pool, opens fullscreen directly, survives Back/reopen and reenables preview');return;
  }
  if(calendarCheck){
   if(metadataCheck){
    await wait(()=>current()?.infoLine?.includes('S2E5 Finale')&&current()?.infoLine?.includes('Drama'),'XMLTV episode and category reach Guide header');
    assert.equal(current().infoDesc,'Programme description from the provider.');
    await page.waitForTimeout(500);await key('ArrowDown');await key('ArrowUp');
    await wait(()=>current()?.artStatus==='ready','Programme artwork loaded');
    assert.match(current().artUri,/\/poster\.png$/);
    assert.equal(current().artVisible,true,'Provider artwork stays visible after loading');
    await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-metadata.png')});
    console.log('Roku packaged XMLTV onscreen episode, category, description and loaded artwork passed');
   }
   const choose=async id=>{for(let i=0;i<50;i++){
    const index=sheet?.config?.items?.findIndex(item=>item.id===id);assert.ok(index>=0,'Sheet choice '+id+' '+JSON.stringify(sheet));
    if(index===sheetFocus){await key('Enter');return}await key(sheetFocus<index?'ArrowDown':'ArrowUp');
   }throw new Error('Could not focus '+id)};
   if(metadataCheck){
    await page.evaluate(()=>brs.sendKeyPress('info'));
    await wait(()=>sheet?.handler==='liveOpts','Guide options before explicit metadata refresh');
    const beforeGuideRefresh=guideReads;await choose('refresh');
    await wait(()=>guideReads>beforeGuideRefresh&&!current().loading&&current().infoLine.includes('S2E5 Finale'),'Guide metadata returns after explicit XMLTV refresh');
   }
   for(let attempt=0;attempt<25;attempt++){
    if(metadataCheck)await wait(()=>!current().loading&&current().infoLine.includes('S2E5 Finale'),'Programme ready for Calendar action');
    await page.evaluate(()=>brs.sendKeyPress('info'));await page.waitForTimeout(350);
    if(sheet?.handler==='guideCalendarLoading')await wait(()=>sheet?.handler==='liveOpts','Calendar state finishes before selecting an action');
    if(sheet?.config.items.some(item=>item.id==='calendar'))break;
    await key('Escape');await page.waitForTimeout(250);
   }
   assert.ok(sheet?.config.items.some(item=>item.id==='calendar'),'Selected programme can be saved '+JSON.stringify(sheet));
   if(saveRaceCheck)holdCalendarWrite=true;
   await choose('calendar');
   if(saveRaceCheck){
    await wait(()=>releaseCalendarWrite,'Calendar save pending');sheet=null;
    await page.evaluate(()=>brs.sendKeyPress('info'));await page.waitForTimeout(1200);
    const reopened=sheet;releaseCalendarWrite();
    assert.equal(reopened,null,'Opening options during a save must not replace its task with a stale read');
    console.log('Guide menu reopen preserves pending Calendar write');
   }
   await wait(()=>setupWrites===1,'Guide airing written');
   if(saveRaceCheck)await wait(()=>calendarWritesCompleted===1,'Original save completion retained');
   const saved=JSON.parse(setupDocument.data.calendar_follows.v);
   assert.equal(saved.length,1);assert.equal(saved[0].type,'airing');assert.equal(saved[0].ch,'provider|c0|KMOV HD');
   assert.equal(saved[0].id,'air|'+saved[0].ch+'|'+saved[0].start);assert.match(saved[0].name,/Guide programme 0 slot/);
   assert.ok(saved[0].stop>saved[0].start);assert.equal(setupDocument.data.unrelated.v,'keep');
   if(toggleCheck){
    const reopen=async()=>{if(saveRaceCheck)await wait(()=>calendarWritesCompleted>=setupWrites,'Calendar write callback before reopening');sheet=null;await page.evaluate(()=>brs.sendKeyPress('info'));await wait(()=>sheet?.handler==='liveOpts'&&sheet.config.items.some(item=>item.id==='calendar'),'Guide Calendar state loaded');};
    calendarReadFailure=true;await reopen();assert.equal(sheet.config.items.find(item=>item.id==='calendar').label,'Retry Calendar');
    calendarReadFailure=false;await choose('calendar');await wait(()=>sheet?.handler==='liveOpts'&&sheet.config.items.find(item=>item.id==='calendar')?.label==='Remove from Calendar','Failed read retry');
    await key('Escape');holdCalendarRead=true;sheet=null;await page.evaluate(()=>brs.sendKeyPress('info'));
    await wait(()=>sheet?.handler==='guideCalendarLoading'&&releaseCalendarRead,'Held Calendar read');
    await key('Escape');sheet=null;releaseCalendarRead();await page.waitForTimeout(900);assert.equal(sheet,null,'Cancelled read must not reopen a menu');
    await reopen();assert.equal(sheet.config.items.find(item=>item.id==='calendar').label,'Remove from Calendar');
    console.log('Guide Calendar failed-read retry and cancelled-read late-reply guards passed');
    calendarConflict=true;await choose('calendar');await wait(()=>calendarConflicts===1,'Rejected removal');
    assert.deepEqual(JSON.parse(setupDocument.data.calendar_follows.v),saved);assert.equal(setupWrites,1);
    calendarConflict=false;await page.waitForTimeout(500);await reopen();await choose('calendar');await wait(()=>setupWrites===2,'Guide airing removed');
    assert.deepEqual(JSON.parse(setupDocument.data.calendar_follows.v),[]);
    await reopen();assert.equal(sheet.config.items.find(item=>item.id==='calendar').label,'Add to Calendar');
    await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-calendar-toggle-removed.png')});
    await choose('calendar');await wait(()=>setupWrites===3,'Guide airing re-added');
    await reopen();assert.equal(sheet.config.items.find(item=>item.id==='calendar').label,'Remove from Calendar');
    await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-calendar-toggle-saved.png')});
    await key('Escape');
    console.log('Guide saved-state load, removal conflict/retry and re-add passed');
   }
   // Future programmes use the reminder menu and must save through the same
   // Android-compatible channel identity, without replacing the current airing.
   await key('ArrowRight');await key('Enter');
   await wait(()=>sheet?.handler==='liveRemind'&&sheet.config.items.some(item=>item.id==='calendar'),'Future programme has Calendar action');
   await choose('calendar');await wait(()=>setupWrites===(toggleCheck?4:2),'Future Guide airing written');
   const both=JSON.parse(setupDocument.data.calendar_follows.v);
   assert.equal(both.length,2);assert.ok(both[1].start>both[0].start);
   assert.equal(both[1].ch,saved[0].ch);assert.equal(both[1].id,'air|'+both[1].ch+'|'+both[1].start);
   await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-calendar-saved.png')});
   for(let i=0;i<30&&current().zone!=='rail';i++)await key('ArrowLeft');
   assert.equal(current().zone,'rail');await key('ArrowLeft');await key('ArrowUp');await key('Enter');
   await wait(()=>calendarStates.at(-1)?.count===2,'Saved Guide programmes appear in Calendar');
   await key('ArrowDown');await key('ArrowRight');await key('ArrowRight');await key('Enter');
   await wait(()=>calendarStates.at(-1)?.kind==='movies'&&calendarStates.at(-1)?.count===2,'Saved guide airings are in Movies without a metadata key');
   await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-calendar-entry.png')});
   await key('ArrowDown');await key('Enter');
   await wait(()=>watching&&streamRequests>0,'Calendar opens the saved provider channel');
   await page.waitForFunction(()=>!document.querySelector('video').paused&&document.querySelector('video').currentTime>1,{}, {timeout:25000});
   const beforeReturn=calendarStates.length;
   for(let attempt=0;attempt<2&&watching;attempt++){await key('Escape');for(let i=0;i<15&&watching;i++)await page.waitForTimeout(100)}
   await wait(()=>!watching&&calendarStates.length>beforeReturn&&calendarStates.at(-1)?.kind==='movies'&&calendarStates.at(-1)?.entry===0,'Playback Back restores the saved Calendar entry');
   assert.equal(setupWrites,toggleCheck?4:2);assert.deepEqual(errors,[]);
   console.log('Current/future Guide Add to Calendar, Android source key, keyless Movies, actual HLS playback and exact Back passed');return;
  }
  assert.equal(current().railPool,8,'Guide keeps eight category rows beside the timeline');
  assert.ok(current().rowX>=550,'Channel column leaves space for category rail');
  assert.ok(current().rowPool<=10,'Channel rows remain bounded');
  await page.waitForTimeout(1700);assert.equal(current().playing,'','Focus alone does not start preview');
  await key('ArrowLeft');await wait(()=>current().zone==='rail','Left enters category rail');
  await key('ArrowUp');await key('ArrowUp');await key('Enter');await wait(()=>current().group===0&&current().count===0,'Empty Favorites stays navigable');
  await key('ArrowLeft');await key('ArrowDown');await key('Enter');await wait(()=>current().group===1&&current().count===(accountHistoryCheck?1:0),'Recently watched account or empty group');
  await key('ArrowLeft');for(let i=0;i<22;i++)await key('ArrowDown');assert.ok(current().railFirst>0,'Categories scroll through pooled rows');
  await key('Escape');await key('ArrowLeft');
  for(let i=0;i<100&&current().railIndex!==-1;i++)await key('ArrowUp');
  await key('Enter');await wait(()=>current().query==='KSDK'&&current().count===1,'Guide channel search');
  await page.screenshot({path:path.join(process.env.TEMP,'rooster-guide-search.png')});
  await key('Enter');await wait(()=>current().playing!==''&&current().mode==='guide','First OK previews inside Guide');
  await page.waitForFunction(()=>document.querySelector('video').currentTime>1,{}, {timeout:25000});
  assert.equal(history.length,0,'A successfully playing preview does not enter Recently watched');
  await key('Enter');await page.waitForTimeout(500);const beforeBack=states.length;
  await wait(()=>history.length===1,'Already-playing preview records once when entering fullscreen');
  await key('Escape');await key('Escape');
  await wait(()=>states.length>beforeBack&&current().mode==='guide'&&current().query==='KSDK','Full-screen Back retains Guide search');
  await page.evaluate(()=>brs.sendKeyPress('info'));await page.waitForTimeout(500);await key('Enter');
  await wait(()=>current().favorites===1,'Channel options adds a Favorite');
  await key('ArrowLeft');for(let i=0;i<10&&current().railIndex!==0;i++)await key('ArrowUp');
  await key('Enter');await wait(()=>current().group===0&&current().count===1,'Favorite channel remains available');
  await key('ArrowLeft');await key('ArrowDown');await key('Enter');
  await wait(()=>current().group===1&&current().count===(accountHistoryCheck?2:1),'Watched channel appears in Recently watched');
  assert.equal(history.length,1,'Back and guide navigation do not duplicate history writes');
  if(accountHistoryCheck){
   await wait(()=>accountHistoryPuts===2,'History conflict retried once');
   assert.deepEqual(JSON.parse(setupDocument.data.recent.v),['provider|c2|KSDK HD','provider|c0|KMOV HD']);
   assert.equal(setupDocument.data.previous_channel.v,'provider|c0|KMOV HD');
   console.log('Roku account Recent loads Android keys; actual playback merges history after conflict without touching another profile');
  }

  assert.deepEqual(errors,[]);
  console.log('Roku Guide: eight pooled categories, Favorites/Recent, category scroll, search, explicit preview, fullscreen and Back passed');
 }finally{await browser.close();server.close()}
})().catch(error=>{console.error(error);process.exitCode=1;server.close()});
