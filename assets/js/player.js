import { supabase } from "./supabase-client.js";
import { calculateGearBonus, GEAR_ITEMS, gearImagePath, gearColorFilter } from "./gear.js";

const showError = (text) => {
  const content = document.querySelector("#TRESC .ZAWARTOSC");
  if (!content) return;
  const notice = document.createElement("p");
  notice.textContent = text;
  notice.style.color = "#a00000";
  content.prepend(notice);
};

const skillLevels = [
  [1, "Beznadziejny"], [2, "Tragiczny"], [3, "Mizerny"],
  [4, "Fatalny"], [5, "Nędzny"], [6, "Kiepski"],
  [7, "Słaby"], [8, "Przeciętny"], [9, "Zadowalający"],
  [10, "Obiecujący"], [11, "Solidny"], [12, "Finezyjny"],
  [13, "Zdumiewający"], [14, "Znakomity"], [15, "Fantastyczny"],
  [16, "Mistrzowski"], [17, "Nadzwyczajny"], [18, "Nieziemski"],
  [19, "Genialny"], [20, "Perfekcyjny"]
];

function getSkillLevel(value) {
  const skill = Number(value);
  let name = "Początkowy";
  for (const [threshold, levelName] of skillLevels) {
    if (skill < threshold) break;
    name = levelName;
  }
  return name;
}

const nationalityFlags = {
  "Austria": "🇦🇹", "Bułgaria": "🇧🇬", "Czechy": "🇨🇿",
  "Estonia": "🇪🇪", "Finlandia": "🇫🇮", "Francja": "🇫🇷",
  "Japonia": "🇯🇵", "Kanada": "🇨🇦", "Kazachstan": "🇰🇿",
  "Korea Południowa": "🇰🇷", "Niemcy": "🇩🇪", "Norwegia": "🇳🇴",
  "Polska": "🇵🇱", "Rumunia": "🇷🇴", "Rosja": "🇷🇺",
  "Słowenia": "🇸🇮", "Szwajcaria": "🇨🇭", "Turcja": "🇹🇷",
  "Ukraina": "🇺🇦", "USA": "🇺🇸", "Włochy": "🇮🇹"
};

function updateProfileTable(player, inventory = []) {
  const setText = (selector, value) => {
    const element = document.querySelector(selector);
    if (element) element.textContent = value ?? "—";
  };

  setText("#player-name", `${player.first_name} ${player.last_name}`);
  setText("#player-first-name", player.first_name);
  setText("#player-last-name", player.last_name);
  setText("#player-id", String(player.id).padStart(3, "0"));
  setText("#player-age", String(player.age));
  setText("#player-sponsor", player.active_sponsor?.name || "Brak");
  const fanMembers = Number(player.fan_club_members ?? 0);
  const pendingFans = Number(player.fan_club_pending_payout_members ?? 0);
  setText("#player-fan-club-members", `${fanMembers.toLocaleString("pl-PL")} ${fanMembers === 1 ? "osoba" : fanMembers >= 2 && fanMembers <= 4 ? "osoby" : "osób"}`);
  setText("#player-fan-club-payout", `${(pendingFans * 150).toLocaleString("pl-PL")} zł (po sezonie)`);
  const injuryLabels = {
    ankle_sprain: "Skręcenie stawu skokowego",
    quadriceps_strain: "Naciągnięcie mięśni czworogłowych uda",
    acl_tear: "Zerwanie więzadła krzyżowego ACL"
  };
  const injuryText = player.injury_type
    ? `${injuryLabels[player.injury_type] || "Kontuzja"} — powrót: sezon ${player.injury_return_season}, tydzień ${player.injury_return_week}`
    : "Brak";
  setText("#player-injury", injuryText);

  const nationalityCell = document.querySelector("#player-nationality");
  if (nationalityCell) {
    const country = String(player.nationality || "").trim();
    const flag = nationalityFlags[country] || "";
    nationalityCell.textContent = flag ? `${flag} ${country}` : country || "—";
    nationalityCell.setAttribute("aria-label", country || "Brak narodowości");
  }

  setText("#player-skill-technique", getSkillLevel(player.skill_technique));
  setText("#player-skill-condition", getSkillLevel(player.skill_condition));
  setText("#player-skill-takeoff", getSkillLevel(player.skill_takeoff));
  setText("#player-skill-landing", getSkillLevel(player.skill_landing));

  const formLabels = { high: "Wysoka", medium: "Średnia", low: "Niska" };
  setText("#player-form", formLabels[player.form_level] || "Średnia");

  const moraleLabels = {
    7: "Wzorowe", 6: "Bardzo dobre", 5: "Dobre", 4: "Przeciętne",
    3: "Złe", 2: "Bardzo złe", 1: "Tragiczne"
  };
  const morale = Number(player.morale ?? 5);
  setText("#player-morale", moraleLabels[Math.round(morale)] || "Dobre");

  const gearSelectors = {
    helmet: ".gear-head img[alt=\"Kask\"]",
    goggles: ".gear-head img[alt=\"Gogle\"]",
    suit: ".gear-suit img",
    pants: ".gear-pants img",
    skis: ".gear-skis img"
  };

  for (const item of GEAR_ITEMS) {
    const image = document.querySelector(gearSelectors[item.key]);
    if (!image) continue;
    const level = Number(player[item.field] ?? 0);
    const equipped = inventory.find((entry) => entry.item_key === item.key && entry.is_equipped);
    if (equipped) {
      image.src = gearImagePath(item, equipped.variant);
      image.style.filter = gearColorFilter(equipped.variant);
      image.classList.add("is-color-gear");
      image.dataset.gearVariant = String(equipped.variant);
      image.title = `${item.label} — poziom ${equipped.gear_level}, wariant ${equipped.variant}`;
      image.setAttribute("aria-label", `${item.label}, poziom ${equipped.gear_level}, wariant ${equipped.variant}`);
    } else {
      image.style.filter = "";
      image.classList.remove("is-color-gear");
      image.dataset.gearVariant = "0";
      image.title = `${item.label} — strój podstawowy`;
      image.setAttribute("aria-label", `${item.label}, strój podstawowy`);
    }
    image.dataset.gearLevel = String(level);
  }
  const outfitNote = document.querySelector(".skier-default-note");
  if (outfitNote) {
    const equippedCount = inventory.filter((entry) => entry.is_equipped).length;
    outfitNote.textContent = equippedCount
      ? `Założone elementy: ${equippedCount}/5 · wyposażenie zapisane w profilu`
      : "Strój podstawowy · poziom 0";
  }

  const outfitRating = document.querySelector("#player-gear-rating");
  if (outfitRating) {
    const bonus = calculateGearBonus(player);
    const formatted = bonus.toLocaleString("pl-PL", {
      minimumFractionDigits: 0,
      maximumFractionDigits: 2
    });
    outfitRating.textContent = `+${formatted}%`;
    outfitRating.setAttribute("aria-label", `Bonus aerodynamiczny stroju: ${formatted} procent`);
  }

  const balanceCell = document.querySelector("#player-balance");
  if (balanceCell) {
    const balance = new Intl.NumberFormat("pl-PL").format(Number(player.balance ?? 0));
    balanceCell.textContent = `${balance} zł`;
  }
}

async function initProfile() {
  const { data: { session }, error: sessionError } = await supabase.auth.getSession();
  if (sessionError || !session?.user) {
    window.location.href = "../index.html";
    return;
  }

  const { data: player, error } = await supabase
    .from("players")
    .select("id, first_name, last_name, age, nationality, skill_technique, skill_takeoff, skill_landing, skill_condition, balance, morale, form_level, fan_club_members, fan_club_pending_payout_members, active_sponsor:sponsors(name), injury_type, injury_return_season, injury_return_week, gear_helmet_level, gear_goggles_level, gear_suit_level, gear_pants_level, gear_skis_level")
    .eq("user_id", session.user.id)
    .single();

  if (error || !player) {
    showError("Nie udało się wczytać profilu zawodnika. Zaloguj się ponownie.");
    return;
  }

  const { data: inventory, error: inventoryError } = await supabase
    .from("player_gear_inventory")
    .select("id,item_key,gear_level,variant,is_equipped")
    .eq("player_id", player.id);
  if (inventoryError) {
    showError("Nie udało się wczytać ekwipunku. Profil pozostał dostępny ze strojem podstawowym.");
  }
  updateProfileTable(player, inventory || []);

  const logout = document.querySelector("#logout-button");
  logout?.addEventListener("click", async (event) => {
    event.preventDefault();
    logout.setAttribute("aria-disabled", "true");
    const { error: logoutError } = await supabase.auth.signOut();
    if (logoutError) {
      logout.removeAttribute("aria-disabled");
      showError("Nie udało się wylogować: " + logoutError.message);
      return;
    }
    window.location.href = "../index.html";
  });
}

initProfile().catch((error) => {
  showError("Nie udało się uruchomić profilu: " + (error?.message || "nieznany błąd"));
});
