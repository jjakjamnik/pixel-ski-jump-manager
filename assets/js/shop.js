import { supabase } from "./supabase-client.js";
import { GEAR_ITEMS, GEAR_LEVEL_BONUSES, gearImagePath, gearColorFilter } from "./gear.js";

const item = GEAR_ITEMS.find((entry) => entry.key === document.body?.dataset?.gearItem);
const content = document.querySelector("#TRESC .ZAWARTOSC");
const money = (value) => `${new Intl.NumberFormat("pl-PL").format(Number(value)||0)} zł`;

async function getPlayer() {
  const { data: { session }, error: sessionError } = await supabase.auth.getSession();
  if (sessionError || !session?.user?.id) throw new Error("Zaloguj się, aby korzystać ze sklepu.");
  const { data: player, error } = await supabase.from("players")
    .select(`id,balance,${item.field}`).eq("user_id", session.user.id).single();
  if (error || !player) throw new Error("Nie udało się wczytać konta zawodnika.");
  const { data: inventory, error: inventoryError } = await supabase.from("player_gear_inventory")
    .select("id,item_key,gear_level,variant,is_equipped")
    .eq("player_id", player.id).eq("item_key", item.key).order("gear_level").order("variant");
  if (inventoryError) throw inventoryError;
  return { player, inventory: inventory || [] };
}
function make(tag, className, text) {
  const node=document.createElement(tag);
  if(className) node.className=className;
  if(text!==undefined) node.textContent=text;
  return node;
}
function render(state) {
  content.querySelector(".shop-variant-panel")?.remove();
  content.querySelectorAll("table").forEach((table)=>{table.hidden=true;});
  const panel=make("section","shop-variant-panel");
  panel.setAttribute("aria-live","polite");
  const heading=make("h2","",item.label+" — wybierz wariant");
  const balance=make("p","shop-balance","Stan konta: "+money(state.player.balance));
  const ownedLevel=Number(state.player[item.field]||0);
  const summary=make("p","shop-current",`Odblokowany poziom: ${ownedLevel} · bonus poziomu: +${GEAR_LEVEL_BONUSES[ownedLevel]}%`);
  const note=make("p","shop-help","Każdy poziom ma 8 wariantów. Zakupiony wariant automatycznie zakłada się na skoczka. Możesz później zmienić go na inny posiadany.");
  const status=make("p","shop-message","");
  const grid=make("div","shop-variant-grid");
  const owned=new Map(state.inventory.map((entry)=>[`${entry.gear_level}:${entry.variant}`,entry]));
  for(let level=1;level<=4;level++){
    const section=make("section","shop-level-section");
    section.append(make("h3","",`Poziom ${level}${level>ownedLevel+1?" · zablokowany":""}`));
    const cards=make("div","shop-level-grid");
    for(let variant=1;variant<=8;variant++){
      const card=make("article","shop-variant-card");
      const image=document.createElement("img");
      image.src=gearImagePath(item,variant);
      image.style.filter=gearColorFilter(variant);
      image.alt=`${item.label}, poziom ${level}, wariant ${variant}`;
      image.loading="lazy";
      const label=make("strong","","Wariant "+variant);
      const meta=make("small","",money(item.prices[level]));
      const existing=owned.get(`${level}:${variant}`);
      card.append(image,label,meta);
      if(existing){
        card.classList.add("is-owned");
        card.append(make("span","shop-owned",existing.is_equipped?"ZAŁOŻONY":"W EKWIPUNKU"));
        if(!existing.is_equipped){
          const equip=make("button","shop-action","Załóż");
          equip.type="button";
          equip.addEventListener("click",async()=>{
            equip.disabled=true; status.textContent="Zakładanie przedmiotu…";
            try{
              const {error}=await supabase.rpc("equip_gear_variant",{p_inventory_id:existing.id});
              if(error) throw error;
              status.textContent="Założono przedmiot.";
              await refresh();
            }catch(e){status.textContent=e.message||"Nie udało się założyć przedmiotu.";equip.disabled=false;}
          });
          card.append(equip);
        }
      }else{
        const buy=make("button","shop-action","Kup");
        buy.type="button";
        buy.disabled=level>ownedLevel+1 || Number(state.player.balance)<item.prices[level];
        buy.title=level>ownedLevel+1?"Najpierw kup przynajmniej jeden wariant poprzedniego poziomu.":"Kup konkretny wariant.";
        buy.addEventListener("click",async()=>{
          buy.disabled=true;status.textContent="Przetwarzanie zakupu…";
          try{
            const {error}=await supabase.rpc("purchase_gear_variant",{p_item:item.key,p_level:level,p_variant:variant});
            if(error) throw error;
            status.textContent="Zakup udany — wariant został automatycznie założony.";
            await refresh();
          }catch(e){status.textContent=e.message||"Nie udało się kupić przedmiotu.";buy.disabled=false;}
        });
        card.append(buy);
      }
      cards.append(card);
    }
    section.append(cards);grid.append(section);
  }
  panel.append(heading,balance,summary,note,status,grid);
  content.prepend(panel);
}
async function refresh(){
  try{render(await getPlayer());}
  catch(error){
    content.querySelector(".shop-variant-panel")?.remove();
    const notice=make("p","shop-message",error?.message||"Nie udało się uruchomić sklepu.");
    content.prepend(notice);
  }
}
if(item&&content) refresh();
else console.error("Sklep: brak konfiguracji elementu lub obszaru treści.",{itemKey:document.body?.dataset?.gearItem});
