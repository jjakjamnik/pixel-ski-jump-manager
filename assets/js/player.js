import { supabase } from "./supabase-client.js";
import { calculateGearBonus, GEAR_ITEMS } from "./gear.js";

const showError = (text) => {
  const content = document.querySelector("#TRESC .ZAWARTOSC");
  if (!content) return;
  const notice = document.createElement("p");
  notice.textContent = text;
  notice.style.color = "#a00000";
  content.prepend(notice);
};

const skillLevels = [
  [1, "Beznadziejny"],
  [2, "Tragiczny"],
  [3, "Mizerny"],
  [4, "Fatalny"],
  [5, "Nędzny"],
  [6, "Kiepski"],
  [7, "Słaby"],
  [8, "Przeciętny"],
  [9, "Zadowalający"],
  [10, "Obiecujący"],
  [11, "Solidny"],
  [12, "Finezyjny"],
  [13, "Zdumiewający"],
  [14, "Znakomity"],
  [15, "Fantastyczny"],
  [16, "Mistrzowski"],
  [17, "Nadzwyczajny"],
  [18, "Nieziemski"],
  [19, "Genialny"],
  [20, "Perfekcyjny"]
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
  "Austria": "🇦🇹",
  "Bułgaria": "🇧🇬",
  "Czechy": "🇨🇿",
  "Estonia": "🇪🇪",
  "Finlandia": "🇫🇮",
  "Francja": "🇫🇷",
  "Japonia": "🇯🇵",
  "Kanada": "🇨🇦",
  "Kazachstan": "🇰🇿",
  "Korea Południowa": "🇰🇷",
  "Niemcy": "🇩🇪",
  "Norwegia": "🇳🇴",
  "Polska": "🇵🇱",
  "Rumunia": "🇷🇴",
  "Rosja": "🇷🇺",
  "Słowenia": "🇸🇮",
  "Szwajcaria": "🇨🇭",
  "Turcja": "🇹🇷",
  "Ukraina": "🇺🇦",
  "USA": "🇺🇸",
  "Włochy": "🇮🇹"
};

function updateProfileTable(player) {
  const setText = (selector, value) => {
    const element = document.querySelector(selector);
    if (element) element.textContent = value ?? "—";
  };

  setText("#player-name", `${player.first_name} ${player.last_name}`);
  setText("#player-first-name", player.first_name);
  setText("#player-last-name", player.last_name);
  setText("#player-id", String(player.id).padStart(3, "0"));
  setText("#player-age", String(player.age));
  const balanceCell = document.querySelector("#player-balance");
  if (balanceCell) balanceCell.textContent = `${new Intl.NumberFormat("pl-PL").format(Number(player.balance ?? 0))}import { supabase } from "./supabase-client.js";
import { calculateGearBonus, GEAR_ITEMS } from "./gear.js";

const showError = (text) => {
  const content = document.querySelector("#TRESC .ZAWARTOSC");
  if (!content) return;
  const notice = document.createElement("p");
  notice.textContent = text;
  notice.style.color = "#a00000";
  content.prepend(notice);
};

const skillLevels = [
  [1, "Beznadziejny"],
  [2, "Tragiczny"],
  [3, "Mizerny"],
  [4, "Fatalny"],
  [5, "Nędzny"],
  [6, "Kiepski"],
  [7, "Słaby"],
  [8, "Przeciętny"],
  [9, "Zadowalający"],
  [10, "Obiecujący"],
  [11, "Solidny"],
  [12, "Finezyjny"],
  [13, "Zdumiewający"],
  [14, "Znakomity"],
  [15, "Fantastyczny"],
  [16, "Mistrzowski"],
  [17, "Nadzwyczajny"],
  [18, "Nieziemski"],
  [19, "Genialny"],
  [20, "Perfekcyjny"]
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
  "Austria": "🇦🇹",
  "Bułgaria": "🇧🇬",
  "Czechy": "🇨🇿",
  "Estonia": "🇪🇪",
  "Finlandia": "🇫🇮",
  "Francja": "🇫🇷",
  "Japonia": "🇯🇵",
  "Kanada": "🇨🇦",
  "Kazachstan": "🇰🇿",
  "Korea Południowa": "🇰🇷",
  "Niemcy": "🇩🇪",
  "Norwegia": "🇳🇴",
  "Polska": "🇵🇱",
  "Rumunia": "🇷🇴",
  "Rosja": "🇷🇺",
  "Słowenia": "🇸🇮",
  "Szwajcaria": "🇨🇭",
  "Turcja": "🇹🇷",
  "Ukraina": "🇺🇦",
  "USA": "🇺🇸",
  "Włochy": "🇮🇹"
};

function updateProfileTable(player) {
  const setText = (selector, value) => {
    const element = document.querySelector(selector);
    if (element) element.textContent = value ?? "—";
  };

  setText("#player-name", `${player.first_name} ${player.last_name}`);
  setText("#player-first-name", player.first_name);
  setText("#player-last-name", player.last_name);
  setText("#player-id", String(player.id).padStart(3, "0"));
  ;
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

  const gearItems = GEAR_ITEMS.map((item) => [
    item.key,
    item.field,
    item.key === "helmet" ? ".gear-head img[alt=\"Kask\"]" :
      item.key === "goggles" ? ".gear-head img[alt=\"Gogle\"]" :
      item.key === "suit" ? ".gear-suit img" :
      item.key === "pants" ? ".gear-pants img" : ".gear-skis img",
    item.label
  ]);
  for (const [, field, selector, label] of gearItems) {
    const image = document.querySelector(selector);
    if (image) {
      const level = Number(player[field] ?? 0);
      image.dataset.gearLevel = String(level);
      image.title = `${label} — poziom ${level}`;
      image.setAttribute("aria-label", `${label}, poziom ${level}`);
    }
  }

  const outfitRating = document.querySelector("#player-gear-rating");
  if (outfitRating) {
    const bonus = calculateGearBonus(player);
    const formatted = bonus.toLocaleString("pl-PL", { minimumFractionDigits: 0, maximumFractionDigits: 2 });
    outfitRating.textContent = `+${formatted}%`;
    outfitRating.setAttribute("aria-label", `Bonus aerodynamiczny stroju: ${formatted} procent`);
  }

  const logout = document.querySelector("#logout-button");
  logout?.addEventListener("click", async (event) => {
    event.preventDefault();
    const { error } = await supabase.auth.signOut();
    if (error) {
      showError("Nie udało się wylogować: " + error.message);
      return;
    }
    window.location.href = "../index.html";
  });
}

(async () => {
  const { data: { session }, error: sessionError } = await supabase.auth.getSession();
  if (sessionError || !session?.user) {
    window.location.href = "../index.html";
    return;
  }

  const { data: player, error } = await supabase
    .from("players")
    .select("id, first_name, last_name, age, nationality, skill_technique, skill_takeoff, skill_landing, skill_condition, balance, gear_helmet_level, gear_goggles_level, gear_suit_level, gear_pants_level, gear_skis_level")
    .eq("user_id", session.user.id)
    .single();

  if (error || !player) {
    showError("Nie udało się wczytać profilu zawodnika. Zaloguj się ponownie.");
    return;
  }

  updateProfileTable(player);
})();
