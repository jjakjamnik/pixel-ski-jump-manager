import { supabase } from "./supabase-client.js";
import { generateLiveCommentarySegment } from "./live-commentary.mjs";
const $=id=>document.getElementById(id),eventId=new URLSearchParams(location.search).get("event");
const flagPaths={"Polska":"../assets/source/flags/POL.png","Bułgaria":"../assets/source/flags/BUL.png","Estonia":"../assets/source/flags/EST.png","Korea Południowa":"../assets/source/flags/KOR.png","Rosja":"../assets/source/flags/RUS.png","Turcja":"../assets/source/flags/TUR.png","Ukraina":"../assets/source/flags/UKR.png","Czechy":"../assets/source/flags/CZE.png","Niemcy":"../assets/images/flags/GER.svg","Austria":"../assets/source/flags/AUT.png","Francja":"../assets/source/flags/FRA.png","Japonia":"../assets/images/flags/JPN.svg","Włochy":"../assets/source/flags/ITA.png","USA":"../assets/source/flags/USA.png","Norwegia":"../assets/source/flags/NOR.png","Słowenia":"../assets/images/flags/SLO.svg","Finlandia":"../assets/source/flags/FIN.png","Kanada":"../assets/source/flags/CAN.png","Rumunia":"../assets/source/flags/ROM.png","Szwajcaria":"../assets/source/flags/SUI.png","Szwecja":"../assets/images/flags/SWE.svg"};
function flagImage(nationality){const img=document.createElement("img");img.className="nationality-flag";img.alt="Flaga: "+(nationality||"");img.width=24;img.height=16;img.loading="lazy";img.src=flagPaths[nationality]||"";return img;}

const phases=[[0,"opening"],[3,"approach"],[6,"takeoff"],[9,"flight"],[12,"distance"],[15,"wind"],[18,"style"],[21,"landing"],[24,"judges"],[27,"total"],[29,"ranking"]];
const state={jumps:[],time:0,playing:false,speed:1,lastFrame:0,commentaryPhase:-1,timer:null,renderedCompletedCount:-1};
const fmt=(v,d=1)=>v==null?"—":Number(v).toLocaleString("pl-PL",{minimumFractionDigits:d,maximumFractionDigits:d});
const text=(id,value)=>{const el=$(id);if(el)el.textContent=value??"—";};
const duration=()=>state.jumps.length*30;
function clock(s){const n=Math.max(0,Math.ceil(s));return String(Math.floor(n/60)).padStart(2,"0")+":"+String(n%60).padStart(2,"0");}
function completedJumpCount(){
 if(!state.jumps.length||state.time<=0)return 0;
 const index=Math.min(state.jumps.length-1,Math.floor(state.time/30));
 const seconds=state.time>=duration()?30:Math.floor(state.time%30);
 return Math.min(state.jumps.length,index+(seconds>=29?1:0));
}
function renderTable(force=false){
 const body=$("event-results-body"),completed=completedJumpCount();
 if(!force&&completed===state.renderedCompletedCount)return;
 state.renderedCompletedCount=completed;
 body.replaceChildren();
 const visibleJumps=state.jumps.slice(0,completed);
 const currentRound=visibleJumps.length?visibleJumps[visibleJumps.length-1].round_number:1;
 const roundOne=new Map(),roundTwo=new Map();
 for(const jump of visibleJumps){
  const target=jump.round_number===1?roundOne:roundTwo;
  target.set(Number(jump.start_number),jump);
 }
 const currentRows=currentRound===1?[...roundOne.values()]:[...roundTwo.values()];
 const ranked=currentRows.sort((a,b)=>Number(b.event_total_points??b.total_points??0)-Number(a.event_total_points??a.total_points??0)||a.start_number-b.start_number);
 if(!ranked.length){
  const tr=document.createElement("tr"),td=document.createElement("td");
  td.colSpan=7;td.textContent="Tabela na żywo — klasyfikacja pojawi się po pierwszym zakończonym skoku.";
  tr.append(td);body.append(tr);return;
 }
 ranked.forEach((r,i)=>{
  const tr=document.createElement("tr");
  const vals=[i+1,r.start_number,r.first_name+" "+r.last_name];
  vals.forEach(v=>{const td=document.createElement("td");td.textContent=String(v);tr.append(td);});
  const country=document.createElement("td");const flag=flagPaths[r.nationality];if(flag)country.append(flagImage(r.nationality));country.append(document.createTextNode(" "+(r.nationality||"—")));tr.append(country);
  const first=roundOne.get(Number(r.start_number)),second=roundTwo.get(Number(r.start_number));
  [first?.distance_m==null?"—":fmt(first.distance_m)+" m",second?.distance_m==null?"—":fmt(second.distance_m)+" m",fmt(r.event_total_points??r.total_points)+" pkt"].forEach(v=>{const td=document.createElement("td");td.textContent=String(v);tr.append(td);});
  body.append(tr);
 });
}
function renderJump(){
 if(!state.jumps.length)return;
 const index=Math.min(state.jumps.length-1,Math.floor(state.time/30)),j=state.jumps[index],sec=state.time>=duration()?30:Math.floor(state.time%30);
 text("replay-progress-text",(index+1)+" / "+state.jumps.length+" skoków · seria "+j.round_number);
 text("replay-clock",clock(30-sec));text("replay-round","SERIA "+j.round_number);text("replay-start-number",j.start_number);
 text("replay-athlete-name",j.first_name+" "+j.last_name);const nation=$("replay-nationality");nation.replaceChildren();if(flagPaths[j.nationality])nation.append(flagImage(j.nationality));nation.append(document.createTextNode(" "+(j.nationality||"—")));
 text("replay-wind",sec>=4?fmt(j.wind_ms)+" m/s":"—");text("replay-distance",sec>=10?fmt(j.distance_m)+" m":"—");
 text("replay-distance-points",sec>=12?fmt(j.distance_points)+" pkt":"—");text("replay-wind-points",sec>=6?fmt(j.wind_points)+" pkt":"—");
 ["a","b","c","d","e"].forEach((letter,i)=>text("replay-judge-"+letter,sec>=16+i*2?letter.toUpperCase()+" "+fmt(j["judge_"+letter]):letter.toUpperCase()+" —"));
 text("replay-total-points",sec>=27?fmt(j.event_total_points??j.total_points)+" pkt":"—");
 const active=phases.filter(p=>sec>=p[0]).at(-1);
 if(active){const phaseIndex=phases.indexOf(active);if(phaseIndex!==state.commentaryPhase){state.commentaryPhase=phaseIndex;const ctx={...j,firstName:j.first_name,lastName:j.last_name,distance:j.distance_m,distancePoints:j.distance_points,wind:j.wind_ms,windPoints:j.wind_points,judgeTotal:j.judge_total,totalPoints:j.event_total_points??j.total_points};text("replay-commentary",generateLiveCommentarySegment(ctx,active[1]));}}
 else{state.commentaryPhase=-1;text("replay-commentary","Zawodnik przygotowuje się do skoku.");}
 if(j.fell&&sec>=27)text("replay-commentary","UPADEK! Skok zakończony upadkiem.");
 $("replay-seek").value=String(Math.min(state.jumps.length-1,Math.floor(state.time/30)));
 renderTable();
 const rows=$("event-results-body").rows;for(const row of rows)row.classList.remove("is-replay-current");
 const match=[...rows].find(row=>Number(row.cells[1]?.textContent)===Number(j.start_number));if(match)match.classList.add("is-replay-current");
}
function tick(now){if(!state.playing)return;const delta=Math.max(0,(now-state.lastFrame)/1000);state.lastFrame=now;state.time=Math.min(duration(),state.time+delta*state.speed);if(state.time>=duration()){state.playing=false;$("replay-play").textContent="▶ ODTWÓRZ PONOWNIE";text("replay-state","ZAKOŃCZONA");}renderJump();}
function start(){if(!state.jumps.length)return;if(state.time>=duration())state.time=0;state.playing=true;state.lastFrame=performance.now();$("replay-play").textContent="Ⅱ PAUZA";text("replay-state","ODTWARZANIE");}
function pause(){state.playing=false;$("replay-play").textContent="▶ WZNÓW";text("replay-state","WSTRZYMANA");}
function bind(){
 $("replay-play").addEventListener("click",()=>state.playing?pause():start());
 $("replay-restart").addEventListener("click",()=>{state.playing=false;state.time=0;state.commentaryPhase=-1;$("replay-play").textContent="▶ ODTWÓRZ";text("replay-state","GOTOWA");renderJump();});
 $("replay-speed").addEventListener("change",e=>state.speed=Number(e.target.value)||1);
 $("replay-seek").addEventListener("input",e=>{state.time=Math.min(duration(),Number(e.target.value)*30);state.commentaryPhase=-1;renderJump();});
 state.timer=window.setInterval(()=>tick(performance.now()),200);
}
async function init(){
 if(!eventId){text("event-results-meta","Brak identyfikatora wydarzenia.");return;}
 const {data,error}=await supabase.rpc("get_public_competition_event_replay",{p_event_id:eventId});
 if(error){text("event-results-meta","Nie udało się pobrać wyników wydarzenia.");console.error(error);return;}
 if(!data?.length){text("event-results-meta","Wyniki będą dostępne po zakończeniu zawodów i zapisaniu wszystkich serii.");$("event-results-body").innerHTML='<tr><td colspan="6">Brak zapisanych wyników.</td></tr>';return;}
 state.jumps=data.map(r=>({...r,start_number:Number(r.start_number),round_number:Number(r.round_number)}));
 const {data:calendar}=await supabase.rpc("get_public_season_calendar",{p_season_number:null});
 const event=calendar?.find(item=>item.event_id===eventId);
 const eventName=event?(event.city+" · "+event.hill_name+" K-"+event.k_point+" · "+({qualification:"Kwalifikacje",saturday:"Konkurs sobotni",sunday:"Konkurs niedzielny"}[event.event_type]||"Zawody")):"Zapisane wydarzenie";
 text("event-title",eventName.toLocaleUpperCase("pl-PL"));
 text("event-results-meta",eventName+" · "+new Set(state.jumps.map(j=>j.round_number)).size+" serii · "+new Set(state.jumps.map(j=>j.start_number)).size+" zawodników · "+(state.jumps.length*30)+" sekund retransmisji w tempie 1×");
 $("replay-seek").max=String(Math.max(0,state.jumps.length-1));renderTable(true);bind();renderJump();
}
init();