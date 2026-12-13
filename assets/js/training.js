import { supabase } from "./supabase-client.js";

const message = document.querySelector("#training-message");
const form = document.querySelector("#training-form");
const skillSelect = document.querySelector("#training-skill");
const submitButton = document.querySelector("#training-submit");

const skillNames = {
  technique: "Technika",
  takeoff: "Odbicie",
  landing: "Lądowanie",
  condition: "Kondycja"
};

const levels = [
  { step: 2, name: "Beznadziejny" },
  { step: 4, name: "Tragiczny" },
  { step: 6, name: "Mizerny" },
  { step: 8, name: "Fatalny" },
  { step: 10, name: "Nędzny" },
  { step: 13, name: "Kiepski" },
  { step: 16, name: "Słaby" },
  { step: 19, name: "Przeciętny" },
  { step: 22, name: "Zadowalający" },
  { step: 25, name: "Obiecujący" },
  { step: 29, name: "Solidny" },
  { step: 33, name: "Finezyjny" },
  { step: 37, name: "Zdumiewający" },
  { step: 41, name: "Znakomity" },
  { step: 45, name: "Fantastyczny" },
  { step: 50, name: "Mistrzowski" },
  { step: 55, name: "Nadzwyczajny" },
  { step: 60, name: "Nieziemski" },
  { step: 65, name: "Genialny" },
  { step: 70, name: "Perfekcyjny" }
];

function showMessage(text, isError = false) {
  message.textContent = text;
  message.style.color = isError ? "#a00000" : "#176b27";
}

function levelName(step) {
  let current = "Początkowy";
  for (const level of levels) {
    if (step < level.step) break;
    current = level.name;
  }
  return current;
}

function trainingEfficiency(age) {
  if (age <= 18) return 100;
  if (age <= 22) return 90;
  if (age <= 26) return 80;
  if (age <= 30) return 70;
  if (age <= 34) return 60;
  if (age <= 38) return 50;
  return 40;
}

function renderPlayer(player) {
  document.querySelector("#training-efficiency").textContent =
    `Efektywność treningu dla wieku ${player.age} lat: ${trainingEfficiency(Number(player.age))}%.`;
  for (const key of Object.keys(skillNames)) {
    const value = Number(player[`skill_${key}`]);
    const step = Number(player[`training_${key}_step`] || 0);
    document.querySelector(`#training-value-${key}`).textContent = value.toFixed(2);
    document.querySelector(`#training-level-${key}`).textContent = levelName(step);
    document.querySelector(`#training-step-${key}`).textContent = `${step} / 70`;
  }

  if (player.training_selected_skill) {
    document.querySelector("#training-selection-status").textContent =
      `Wybrany trening: ${skillNames[player.training_selected_skill]}. Zostanie rozliczony w najbliższą środę o 03:00.`;
    skillSelect.value = player.training_selected_skill;
  } else {
    document.querySelector("#training-selection-status").textContent =
      "Nie masz obecnie zapisanego wyboru. Wybierz umiejętność na najbliższy trening.";
  }

  const lastResult = document.querySelector("#training-last-result");
  if (player.training_last_skill && player.training_last_at) {
    const date = new Date(player.training_last_at).toLocaleString("pl-PL");
    lastResult.textContent = `Ostatni rozliczony trening: ${skillNames[player.training_last_skill]} — ${date}.`;
  } else {
    lastResult.textContent = "Nie rozliczono jeszcze żadnego treningu.";
  }
}

async function loadPlayer(userId) {
  const { data, error } = await supabase
    .from("players")
    .select("id, age, skill_technique, skill_takeoff, skill_landing, skill_condition, training_selected_skill, training_technique_step, training_takeoff_step, training_landing_step, training_condition_step, training_last_skill, training_last_at")
    .eq("user_id", userId)
    .single();

  if (error) throw error;
  renderPlayer(data);
  return data;
}

(async () => {
  const { data: { session }, error: sessionError } = await supabase.auth.getSession();
  if (sessionError || !session?.user) {
    window.location.href = "../index.html";
    return;
  }

  try {
    await loadPlayer(session.user.id);
    showMessage("Dane treningowe zostały wczytane.");
  } catch (error) {
    showMessage("Nie udało się wczytać treningu: " + error.message, true);
  }

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    submitButton.disabled = true;
    showMessage("Zapisywanie wyboru treningu...");

    try {
      const selectedSkill = skillSelect.value;
      const { error } = await supabase
        .from("players")
        .update({ training_selected_skill: selectedSkill })
        .eq("user_id", session.user.id);

      if (error) throw error;

      await loadPlayer(session.user.id);
      showMessage("Wybór treningu został zapisany.");
    } catch (error) {
      showMessage("Nie udało się zapisać treningu: " + error.message, true);
    } finally {
      submitButton.disabled = false;
    }
  });
})();
