/* Wspólna nawigacja boczna dla ekranów transmisji i archiwum. */
(() => {
 const shell=document.querySelector(".broadcast-shell");
 if(!shell || shell.querySelector(".psjm-broadcast-grid")) return;
 const nav=shell.querySelector(".broadcast-nav");
 const main=shell.querySelector(".broadcast-main");
 if(!nav || !main) return;
 const root="../";
 const groups=[
  ["Start",[["Home",root+"index.html"],["Podręcznik","podrecznik.html"],["News","news.html"]]],
  ["Zawodnik",[["Dane","dane.html"],["Kariera","kariera.html"],["Trening","trening.html"]]],
  ["Świat",[["Kalendarz","kalendarz.html"],["Puchar Świata","pucharswiata.html"],["Rekordy skoczni","skocznie.html"],["Transmisja LIVE","transmisja.html"],["Archiwum wyników","wyniki.html"]]],
  ["Sklep",[["Kombinezon","kombinezon.html"],["Spodnie","spodnie.html"],["Narty","narty.html"],["Kask","kask.html"],["Gogle","gogle.html"]]]
 ];
 const grid=document.createElement("div");grid.className="psjm-broadcast-grid";
 const side=document.createElement("aside");side.className="psjm-broadcast-sidebar";side.setAttribute("aria-label","Menu główne");
 groups.forEach(([heading,items])=>{
  const section=document.createElement("section");section.className="MENU";
  const title=document.createElement("div");title.className="NAGLOWEK";title.textContent=heading;section.append(title);
  const list=document.createElement("ul");
  items.forEach(([label,path])=>{
   const href=path.startsWith("../")?path:root+"pages/"+path;
   const li=document.createElement("li"),a=document.createElement("a");a.href=href;a.textContent=label;
   const current=new URL(a.href,location.href).pathname.replace(/\/+$/,"");
   if(current===location.pathname.replace(/\/+$/,"")){a.setAttribute("aria-current","page");a.classList.add("is-active-page");}
   li.append(a);list.append(li);
  });
  section.append(list);side.append(section);
 });
 const content=document.createElement("div");content.className="psjm-broadcast-content";
 nav.parentNode.insertBefore(grid,nav);grid.append(side,content);content.append(nav,main);
})();
