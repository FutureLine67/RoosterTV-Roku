const assert=require("node:assert/strict");

function createObserver({sheets,matches,onFocus}) {
 const state={layout:null,focusId:"",inNav:false,releases:0};
 state.accept=raw=>{
  if(raw.startsWith("SPORTS_NAV"))state.inNav=true;
  if(raw.startsWith("SPORTS_RELEASE"))state.releases++;
  if(raw.startsWith("SPORTS_MATCH "))matches.push(JSON.parse(raw.slice(13).trim()));
  if(raw.startsWith("SPORTS_SHEET "))sheets.push(JSON.parse(raw.slice(13).trim()));
  if(raw.startsWith("SPORTS_FOCUS "))onFocus(Number(raw.slice(13).trim()));
  if(raw.startsWith("SPORTS_LAYOUT "))state.layout=JSON.parse(raw.slice(14).trim());
  if(raw.startsWith("SPORTS_VIEW_FOCUS ")&&state.layout){
   const focus=JSON.parse(raw.slice(18).trim());state.focusId=focus.id;state.inNav=false;onFocus(focus.index);
   sheets.push({handler:"rsEvents",view:true,...state.layout,rendered:focus});
  }
 };
 return state;
}

function pathTo(graph,from,to) {
 const nodes=new Map(graph.map(node=>[node.id,node])),queue=[[from,[]]],seen=new Set([from]);
 while(queue.length){
  const [id,path]=queue.shift();if(id===to)return path;
  const node=nodes.get(id);if(!node)continue;
  for(const dir of ["up","down","left","right"]){
   const next=node[dir];if(!next||next==="@nav"||seen.has(next))continue;
   seen.add(next);queue.push([next,[...path,dir]]);
  }
 }
 return null;
}

function makeChoose({current,sheets,observer,getFocus,key,wait}) {
 return async (requested,{activate=true}={})=>{
  for(let attempt=0;attempt<240;attempt++){
   const snapshot=current();assert.ok(snapshot,"A real Sports view must be observed before input");
   let id=requested;
   if(snapshot.view){
    if(requested==="allEvents")id="events";
    if(requested==="nextDay")id="day:"+(snapshot.config.day+1);
    if(requested==="previousDay")id="day:"+(snapshot.config.day-1);
    if(requested==="today")id="day:0";
    const path=pathTo(snapshot.graph,observer.focusId,id);
    assert.ok(path,`No remote path from ${observer.focusId} to ${id}`);
    if(path.length){
     const before=observer.focusId;
     await key("Arrow"+path[0][0].toUpperCase()+path[0].slice(1));
     await wait(()=>observer.focusId!==before,"Spatial remote focus moved");
     continue;
    }
   } else {
    const index=snapshot.config?.items?.findIndex(item=>item.id===id)??-1;
    assert.ok(index>=0,`Missing ${id} in ${snapshot.handler}`);
    if(getFocus()!==index){
     const before=getFocus();await key(before<index?"ArrowDown":"ArrowUp");
     await wait(()=>getFocus()!==before,"List remote focus moved");continue;
    }
   }
   if(!activate)return;
   const before=sheets.length;await key("Enter");await wait(()=>sheets.length>before,"Action "+id+" rendered");return;
  }
  throw new Error("Could not focus "+requested);
 };
}

module.exports={createObserver,makeChoose};
