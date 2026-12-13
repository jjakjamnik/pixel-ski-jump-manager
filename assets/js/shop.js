import { supabase } from "./supabase-client.js";
import { GEAR_ITEMS, GEAR_LEVEL_BONUSES } from "./gear.js";

const itemKey = document.body.dataset.gearItem;
const item = GEAR_ITEMS.find((entry) => entry.key === itemKey);
const content = document.querySelector("#TRESC .ZAWARTOSC");

const formatMoney = (amount) => `${new Intl.NumberFormat("pl-PL").format(Number(amount) || 0)}$`;

function createPanel() {
  const panel = document.createElement("section");
  panel.className = "shop-purchase-panel";
  panel.setAttribute("aria-live", "polite");

  const title = document.createElement("h3");
  title.textContent = item.label;
  const balance = document.createElement("p");
  balance.className = "shop-balance";
  const current = document.createElement("p");
  current.className = "shop-current";
  const message = document.createElement("p");
  message.className = "shop-message";
  const button = document.createElement("button");
  button.type = "button";
  button.className = "shop-buy-button";
  button.hidden = true;

  panel.append(title, balance, current, message, button);
  content.prepend(panel);
  return { panel, balance, current, message, button };
}

async function getPlayer() {
  const { data: { session }, error: sessionError } = await supabase.auth.getSession();
  if (sessionError || !session?.user) throw new Error("Zaloguj się, aby korzystać ze sklepu.");

  const fields = `balance, ${item.field}`;
  const { data, error } = await supabase
    .from("players")
    .select(fields)
    .eq("user_id", session.user.id)
    .single();

  if (error || !data) throw new Error("Nie udało się wczytać konta zawodnika.");
  return data;
}

function render(state, ui) {
  const balance = Number(state.balance ?? 0);
  const level = Number(state[item.field] ?? 0);
  ui.balance.textContent = `Stan konta: ${formatMoney(balance)}`;
  ui.current.textContent = `Aktualny poziom: ${level} · bonus: +${GEAR_LEVEL_BONUSES[level]}%`;

  if (level >= 4) {
    ui.message.textContent = "Masz już maksymalny poziom tego elementu.";
    ui.button.hidden = true;
    return;
  }

  const nextLevel = level + 1;
  const price = item.prices[nextLevel];
  ui.button.hidden = false;
  ui.button.textContent = `Kup poziom ${nextLevel} — ${formatMoney(price)}`;
  ui.button.disabled = balance < price;
  ui.message.textContent = balance < price
    ? `Brakuje ${formatMoney(price - balance)} do zakupu kolejnego poziomu.`
    : `Po zakupie bonus tego elementu wyniesie +${GEAR_LEVEL_BONUSES[nextLevel]}%.`;
}

async function init() {
  if (!item || !content) return;
  const ui = createPanel();

  const refresh = async () => {
    try {
      const state = await getPlayer();
      render(state, ui);
    } catch (error) {
      ui.balance.textContent = "";
      ui.current.textContent = "";
      ui.message.textContent = error.message;
      ui.button.hidden = true;
    }
  };

  ui.button.addEventListener("click", async () => {
    const state = await getPlayer().catch((error) => {
      ui.message.textContent = error.message;
      return null;
    });
    if (!state) return;

    const currentLevel = Number(state[item.field] ?? 0);
    if (currentLevel >= 4) return;

    ui.button.disabled = true;
    ui.message.textContent = "Przetwarzanie zakupu…";
    const { error } = await supabase.rpc("purchase_gear", {
      p_item: itemKey,
      p_level: currentLevel + 1
    });

    if (error) {
      ui.message.textContent = error.message || "Nie udało się kupić wyposażenia.";
      await refresh();
      return;
    }

    ui.message.textContent = "Zakup zakończony pomyślnie.";
    await refresh();
  });

  // Stare podpisy cen w statycznej galerii nie są źródłem cen transakcyjnych.
  content.querySelectorAll("tr").forEach((row) => {
    const rowText = row.textContent || "";
    if (rowText.includes("$") && [...rowText].some((char) => char >= "0" && char <= "9")) row.hidden = true;
  });

  await refresh();
}

init();
