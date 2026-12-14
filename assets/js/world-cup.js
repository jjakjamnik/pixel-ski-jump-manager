import { supabase } from "./supabase-client.js";

const byId=id=>document.getElementById(id);
const flags={"Polska":"🇵🇱","Czechy":"🇨🇿","Niemcy":"🇩🇪","Austria":"🇦🇹","Francja":"🇫🇷","Japonia":"🇯🇵","Włochy":"🇮🇹","Rosja":"🇷🇺","USA":"🇺🇸","Norwegia":"🇳🇴","Słowenia":"🇸🇮","Finlandia":"🇫🇮"};
const statusLabels={setup:"Przygotowanie",running:"W trakcie",completed:"Zakończony"};
const eventLabels={saturday:"Konkurs sobotni",sunday:"Konkurs niedzielny"};
const fmt=(value,digits=1)=>value==null?"—":Number(value).toLocaleString("pl-PL",{minimumFractionDigits:digits,maximumFractionDigits:digits});
const setText=(id,value)=>{const el=byId(id);if(el)el.textContent=value??"";};
function cell(row,value,header=false){
  const el=document.createElement(header?"th":"td");
  el.textContent=value==null?"—":String(value);
  row.append(el);
}
function rowFor(body,values,index){
  const row=document.createElement("tr");
  if(index%2)row.style.backgroundColor="#d4d2d2";
  values.forEach(value=>cell(row,value));
  body.append(row);
}
function formatDate(value){
  const date=new Date(value);
  return Number.isNaN(date.getTime())?"—":new Intl.DateTimeFormat("pl-PL",{day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit",timeZone:"Europe/Warsaw"}).format(date);
}
async function renderStandings(){
  const body=byId("world-cup-standings-body");
  const {data,error}=await supabase.rpc("get_public_world_cup_standings",{p_season_number:null});
  if(error){setText("world-cup-season-meta","Nie udało się pobrać klasyfikacji.");console.error("Klasyfikacja PŚ:",error);return;}
  body.replaceChildren();
  if(!data?.length){setText("world-cup-season-meta","Brak składu sezonu.");return;}
  const season=data[0];
  setText("world-cup-season-meta",`Sezon ${season.season_number} · ${statusLabels[season.season_status]||season.season_status} · ${data.length} zawodników`);
  data.forEach((athlete,index)=>{
    const name=`${athlete.first_name} ${athlete.last_name}${athlete.is_player?" (GRACZ)":""}`;
    rowFor(body,[athlete.place,name,`${flags[athlete.nationality]||"🏳️"} ${athlete.nationality}`,athlete.age,fmt(athlete.season_points,1)],index);
  });
}
async function renderLatestResults(){
  const body=byId("world-cup-results-body");
  const {data,error}=await supabase.rpc("get_public_latest_competition_results",{p_season_number:null});
  if(error){setText("world-cup-latest-meta","Nie udało się pobrać ostatnich wyników.");console.error("Wyniki PŚ:",error);return;}
  body.replaceChildren();
  if(!data?.length){setText("world-cup-latest-meta","Pierwsze zawody sezonu jeszcze się nie odbyły.");return;}
  const event=data[0];
  setText("world-cup-latest-meta",`${eventLabels[event.event_type]||"Konkurs"} · ${event.city}, ${event.host_country} · ${event.hill_name} K-${event.k_point} · ${formatDate(event.scheduled_at)}`);
  data.forEach((athlete,index)=>{
    rowFor(body,[
      athlete.place,athlete.start_number,`${athlete.first_name} ${athlete.last_name}`,
      `${flags[athlete.nationality]||"🏳️"} ${athlete.nationality}`,
      `${fmt(athlete.distance_m)} m`,`${fmt(athlete.wind_ms)} m/s`,
      fmt(athlete.distance_points),fmt(athlete.wind_points),
      [athlete.judge_a,athlete.judge_b,athlete.judge_c,athlete.judge_d,athlete.judge_e].map(v=>fmt(v)).join(" / "),
      fmt(athlete.judge_total),fmt(athlete.total_points),athlete.fell?"UPADEK":"—"
    ],index);
  });
}
await Promise.all([renderStandings(),renderLatestResults()]);
