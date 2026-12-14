import { supabase } from "./supabase-client.js";
const byId=id=>document.getElementById(id);
const countryFlags={"Czechy":"🇨🇿","Polska":"🇵🇱","Niemcy":"🇩🇪","Austria":"🇦🇹","Francja":"🇫🇷","Japonia":"🇯🇵","Włochy":"🇮🇹","Rosja":"🇷🇺","USA":"🇺🇸","Norwegia":"🇳🇴","Słowenia":"🇸🇮","Finlandia":"🇫🇮"};
const eventLabels={qualification:"Kwalifikacje",saturday:"I konkurs",sunday:"II konkurs"};
const statusLabels={setup:"Przygotowanie",running:"W trakcie",completed:"Zakończono",scheduled:"Zaplanowano",live:"Na żywo"};
function setText(id,value){const el=byId(id);if(el)el.textContent=value??"";}
function formatDate(value){const d=new Date(value);return Number.isNaN(d.getTime())?"—":new Intl.DateTimeFormat("pl-PL",{weekday:"short",day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit",timeZone:"Europe/Warsaw"}).format(d);}
function formatDay(value){if(!value)return "—";const p=value.split("-");return p[2]+"."+p[1]+"."+p[0];}
function addCell(row,value){const td=document.createElement("td");td.textContent=value==null?"—":String(value);row.append(td);}
async function renderCalendar(){
 const body=byId("season-calendar-body");if(!body)return;
 const {data,error}=await supabase.rpc("get_public_season_calendar",{p_season_number:null});
 if(error){setText("calendar-season-meta","Nie udało się pobrać kalendarza. Odśwież stronę za chwilę.");console.error("Kalendarz sezonu:",error);return;}
 body.replaceChildren();
 if(!data?.length){setText("calendar-season-meta","Brak zapisanego kalendarza sezonu.");return;}
 const season=data[0],weekends=new Set(data.map(e=>e.week_number)).size;
 setText("calendar-season-meta","Sezon "+season.season_number+" · "+(statusLabels[season.season_status]||season.season_status)+" · "+formatDay(season.starts_on)+"–"+formatDay(season.ends_on)+" · "+weekends+" weekendy / "+data.length+" wydarzeń");
 data.forEach((event,index)=>{
  const row=document.createElement("tr");if(index%2)row.style.backgroundColor="#d4d2d2";
  addCell(row,formatDate(event.scheduled_at));addCell(row,event.city);
  addCell(row,(countryFlags[event.host_country]||"🏳️")+" "+(event.host_country||"—"));
  addCell(row,(event.hill_name||"—")+" · K-"+(event.k_point??"—"));
  addCell(row,eventLabels[event.event_type]||event.event_type);
  addCell(row,statusLabels[event.event_status]||event.event_status);
  const action=document.createElement("td");
  if(event.event_status==="completed"||event.event_status==="live"){
   const a=document.createElement("a");
   a.href=event.event_status==="completed"?"wyniki.html?event="+encodeURIComponent(event.event_id):"transmisja.html";
   a.className="calendar-results-link";
   a.textContent=event.event_status==="completed"?"WYNIKI · RETRANSMISJA":"TRANSMISJA LIVE";
   action.append(a);
  }else action.textContent="—";
  row.append(action);body.append(row);
 });
}
renderCalendar();