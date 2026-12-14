import { flagImage } from "./flag-assets.js";
const byId=id=>document.getElementById(id);
const events=[
["25.12.2026","Liberec","Czechy","Kwalifikacje"],
["26.12.2026","Liberec","Czechy","I konkurs"],
["27.12.2026","Liberec","Czechy","II konkurs"],
["01.01.2027","Zakopane","Polska","Kwalifikacje"],
["02.01.2027","Zakopane","Polska","I konkurs"],
["03.01.2027","Zakopane","Polska","II konkurs"],
["06.01.2027","Oberstdorf","Niemcy","Turniej Czterech Skoczni · konkurs 1/4"],
["09.01.2027","Garmisch-Partenkirchen","Niemcy","Turniej Czterech Skoczni · konkurs 2/4"],
["13.01.2027","Innsbruck","Austria","Turniej Czterech Skoczni · konkurs 3/4"],
["16.01.2027","Bischofshofen","Austria","Turniej Czterech Skoczni · konkurs 4/4"],
["22.01.2027","Courchevel","Francja","Kwalifikacje"],
["23.01.2027","Courchevel","Francja","I konkurs"],
["24.01.2027","Courchevel","Francja","II konkurs"],
["29.01.2027","Sapporo","Japonia","Kwalifikacje"],
["30.01.2027","Sapporo","Japonia","I konkurs"],
["31.01.2027","Sapporo","Japonia","II konkurs"],
["05.02.2027","Predazzo","Włochy","Kwalifikacje"],
["06.02.2027","Predazzo","Włochy","Konkurs"],
["12.02.2027","Nizhny Tagil","Rosja","Kwalifikacje"],
["13.02.2027","Nizhny Tagil","Rosja","I konkurs"],
["14.02.2027","Nizhny Tagil","Rosja","II konkurs"],
["20.02.2027","Salt Lake City","USA","Mistrzostwa Świata · I konkurs"],
["21.02.2027","Salt Lake City","USA","Mistrzostwa Świata · II konkurs"],
["26.02.2027","Oslo","Norwegia","Kwalifikacje"],
["27.02.2027","Oslo","Norwegia","I konkurs"],
["28.02.2027","Oslo","Norwegia","II konkurs"],
["06.03.2027","Kuopio","Finlandia","Kwalifikacje"],
["07.03.2027","Kuopio","Finlandia","I konkurs"],
["08.03.2027","Kuopio","Finlandia","II konkurs"],
["14.03.2027","Planica","Słowenia","Loty narciarskie · I konkurs"],
["15.03.2027","Planica","Słowenia","Loty narciarskie · II konkurs"]
];

function cell(row,value){const td=document.createElement("td");if(value instanceof Node)td.append(value);else td.textContent=value;row.append(td);}
function countryLabel(country){const span=document.createElement("span");const flag=flagImage(country);if(flag)span.append(flag);span.append(document.createTextNode(country||"—"));return span;}
function renderCalendar(){
 const body=byId("season-calendar-body");if(!body)return;
 body.replaceChildren();
 events.forEach((event,index)=>{
  const row=document.createElement("tr");
  if(index===0)row.classList.add("calendar-season-opening");
  if(event[1]==="Planica")row.classList.add("calendar-season-finale");
  cell(row,event[0]);cell(row,event[1]);cell(row,countryLabel(event[2]));cell(row,event[3]);
  body.append(row);
 });
 const meta=byId("calendar-season-meta");
 if(meta)meta.textContent="PUCHAR ŚWIATA 2026/2027 · 14 przystanków · "+events.length+" wydarzeń";
}
renderCalendar();