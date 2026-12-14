/* Wspólna nawigacja boczna dla ekranów transmisji i archiwum. */
(() => {
 const root=location.pathname.includes("/pages/")?"../":"";
 const groups=[
  ["Start",[["Home",root+"index.html"],["Podręcznik",root+"pages/podrecznik.html"],["News",root+"pages/news.html"]]],
  ["Zawodnik",[["Dane",root+"pages/dane.html"],["Kariera",root+"pages/kariera.html"],["Trening",root+"pages/trening.html"]]],
  ["Świat",[["Kalendarz",root+"pages/kalendarz.html"],["Puchar Świata",root+"pages/pucharswiata.html"],["Rekordy skoczni",root+"pages/skocznie.html"],["Transmisja LIVE",root+"pages/transmisja.html"],["Archiwum wyników",root+"pages/wyniki.html"]]],
  ["Sklep",[["Kombinezon",root+"pages/kombinezon.html"],["Spodnie",root+"pages/spodnie.html"],["Narty",root+"pages/narty.html"],["Kask",root+"pages/kask.html"],["Gogle",root+"pages/gogle.html"]]]
 ];
 const buildMenu=(menu)=>{
  if(!menu)return;
  menu.replaceChildren();
  groups.forEach(([heading,items])=>{
   const section=document.createElement("section");section.className="MENU";
   const title=document.createElement("div");title.className="NAGLOWEK";title.textContent=heading;section.append(title);
   const content=document.createElement("div");content.className="ZAWARTOSC";
   const list=document.createElement("ul");
   items.forEach(([label,href])=>{
    const li=document.createElement("li"),a=document.createElement("a");a.href=href;a.textContent=label;
    if(new URL(a.href,location.href).pathname.replace(/\\/+$/,"")===location.pathname.replace(/\\/+$/,"")){a.setAttribute("aria-current","page");a.classList.add("is-active-page");}
    li.append(a);list.append(li);
   });
   content.append(list);section.append(content);menu.append(section);
  });
  const logoutSection=document.createElement("section");logoutSection.className="MENU";
  const logoutContent=document.createElement("div");logoutContent.className="ZAWARTOSC";
  const logoutList=document.createElement("ul");logoutList.className="menu-logout";
  const logoutItem=document.createElement("li"),logout=document.createElement("a");
  logout.href=root+"pages/dane.html";logout.id="logout-button";logout.textContent="Wyloguj się »";
  logoutItem.append(logout);logoutList.append(logoutItem);logoutContent.append(logoutList);logoutSection.append(logoutContent);menu.append(logoutSection);
 };
 buildMenu(document.querySelector("#MENU"));
 const utility=document.querySelector("#LINKI");
 if(utility){
  utility.innerHTML=`<ul><li><a href="${root}pages/mailbox.html">WIADOMOŚCI</a></li><li><a href="${root}pages/transmisja.html">TRANSMISJA LIVE</a></li><li class="psjm-clock"><span id="psjm-site-clock"></span></li></ul>`;
  const clock=utility.querySelector("#psjm-site-clock");
  const updateClock=()=>{if(clock)clock.textContent=new Date().toLocaleTimeString("pl-PL",{hour:"2-digit",minute:"2-digit",second:"2-digit"});};
  updateClock();setInterval(updateClock,1000);
 }
 const shell=document.querySelector(".broadcast-shell");
 if(!shell || shell.querySelector(".psjm-broadcast-grid")) return;
 const nav=shell.querySelector(".broadcast-nav");
 const main=shell.querySelector(".broadcast-main");
 if(!nav || !main) return;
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
  content.append(list);section.append(content);side.append(section);
 });
 const logoutSection=document.createElement("section");logoutSection.className="MENU";const logoutContent=document.createElement("div");logoutContent.className="ZAWARTOSC";const logoutList=document.createElement("ul");logoutList.className="menu-logout";const logoutItem=document.createElement("li"),logout=document.createElement("a");logout.href="../pages/dane.html";logout.textContent="Wyloguj się »";logoutItem.append(logout);logoutList.append(logoutItem);logoutContent.append(logoutList);logoutSection.append(logoutContent);side.append(logoutSection);
 const content=document.createElement("div");content.className="psjm-broadcast-content";
 nav.parentNode.insertBefore(grid,nav);grid.append(side,content);content.append(nav,main);
})();
