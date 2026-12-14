import { supabase } from "./supabase-client.js";

const byId = (id) => document.getElementById(id);
const countryFlags = {
  "Czechy":"🇨🇿","Polska":"🇵🇱","Niemcy":"🇩🇪","Austria":"🇦🇹","Francja":"🇫🇷",
  "Japonia":"🇯🇵","Włochy":"🇮🇹","Rosja":"🇷🇺","USA":"🇺🇸","Norwegia":"🇳🇴",
  "Słowenia":"🇸🇮","Finlandia":"🇫🇮"
};
const eventLabels = { qualification:"Kwalifikacje",saturday:"I konkurs",sunday:"II konkurs" };
const statusLabels = { setup:"Przygotowanie",running:"W trakcie",completed:"Zakończony",scheduled:"Zaplanowane",live:"Na żywo" };

function setText(id,value){const element=byId(id);if(element)element.textContent=value??"";}
function formatDate(value){
  const date=new Date(value);
  if(Number.isNaN(date.getTime()))return "—";
  return new Intl.DateTimeFormat("pl-PL",{weekday:"short",day:"2-digit",month:"2-digit",year:"numeric",hour:"2-digit",minute:"2-digit",timeZone:"Europe/Warsaw"}).format(date);
}
function formatDay(value){if(!value)return "—";const [year,month,day]=value.split("-");return `${day}.${month}.${year}`;}
function addCell(row,value){const cell=document.createElement("td");cell.textContent=value==null?"—":String(value);row.append(cell);}
async function renderCalendar(){
  const body=byId("season-calendar-body");if(!body)return;
  const {data,error}=await supabase.rpc("get_public_season_calendar",{p_season_number:null});
  if(error){setText("calendar-season-meta","Nie udało się pobrać kalendarza. Odśwież stronę za chwilę.");console.error("Kalendarz sezonu:",error);return;}
  body.replaceChildren();
  if(!data?.length){setText("calendar-season-meta","Brak zapisanego kalendarza sezonu.");return;}
  const season=data[0];
  const weekendCount = new Set(data.map((event) => event.week_number)).size;\n  const eventCount = data.length;\n  setText("calendar-season-meta",`Sezon ${season.season_number} · ${statusLabels[season.season_status]||season.season_status} · ${formatDay(season.starts_on)}–${formatDay(season.ends_on)} · ${weekendCount} weekendy / ${eventCount} wydarzeń`);
  data.forEach((event,index)=>{
    const row=document.createElement("tr");if(index%2)row.style.backgroundColor="#d4d2d2";
    addCell(row,formatDate(event.scheduled_at));addCell(row,event.city);
    addCell(row,`${countryFlags[event.host_country]||"🏳️"} ${event.host_country||"—"}`);
    addCell(row,`${event.hill_name||"—"} · K-${event.k_point??"—"}`);
    addCell(row,eventLabels[event.event_type]||event.event_type);
    addCell(row,statusLabels[event.event_status]||event.event_status);
    body.append(row);
  });
}
renderCalendar();
