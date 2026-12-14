import { supabase } from "./supabase-client.js";
import { GEAR_ITEMS, GEAR_LEVEL_BONUSES } from "./gear.js";

const itemKey = document.body?.dataset?.gearItem;
const item = GEAR_ITEMS.find((entry) => entry.key === itemKey);
const header = document.getElementById("TRESC_NAGLOWEK");
const content = header?.nextElementSibling?.classList.contains("ZAWARTOSC")
  ? header.nextElementSibling
  : null;

const formatMoney = (amount) =>
  `${new Intl.NumberFormat("pl-PL").format(Number(amount) || 0)} zł`;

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
  return { balance, current, message, button };
}

async function getPlayer() {
  const { data, error: sessionError } = await supabase.auth.getSession();
  const session = data?.session;
  if (sessionError || !session?.user?.id) {
    throw new Error("Zaloguj się, aby korzystać ze sklepu.");
  }

  const { data: player, error } = await supabase
    .from("players")
    .select(`balance,${item.field}`)
    .eq("user_id", session.user.id)
    .single();

  if (error || !player) {
    throw new Error("Nie udało się wczytać konta zawodnika.");
  }
  return player;
}

function hideLegacyPrices() {
  content.querySelectorAll("tr").forEach((row) => {
    const cells = [...row.querySelectorAll("td, th")];
    const isPriceRow = cells.length > 0 && cells.every((cell) =>
      /\d[\d.\s]*\$/.test(cell.textContent || "")
    );
    if (isPriceRow) row.hidden = true;
  });
}

function render(state, ui) {
  const balance = Number(state.balance ?? 0);
  const level = Math.max(0, Math.min(4, Number(state[item.field]) || 0));
  ui.balance.textContent = `Stan konta: ${formatMoney(balance)}`;
  ui.current.textContent =
    `Aktualny poziom: ${level} · bonus: +${GEAR_LEVEL_BONUSES[level]}%`;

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
  if (!item || !content) {
    console.error("Sklep: nie znaleziono konfiguracji elementu lub właściwego obszaru treści.", {
      itemKey,
      contentFound: Boolean(content)
    });
    return;
  }

  const ui = createPanel();

  const refresh = async () => {
    try {
      const state = await getPlayer();
      render(state, ui);
      // Ukrywamy dawne, nieaktualne ceny dopiero po poprawnym odczycie konta.
      hideLegacyPrices();
    } catch (error) {
      ui.balance.textContent = "";
      ui.current.textContent = "";
      ui.message.textContent = error?.message || "Nie udało się uruchomić sklepu.";
      ui.button.hidden = true;
    }
  };

  ui.button.addEventListener("click", async () => {
    ui.button.disabled = true;
    ui.message.textContent = "Przetwarzanie zakupu…";

    try {
      const state = await getPlayer();
      const currentLevel = Math.max(0, Math.min(4, Number(state[item.field]) || 0));
      if (currentLevel >= 4) {
        await refresh();
        return;
      }

      const { error } = await supabase.rpc("purchase_gear", {
        p_item: itemKey,
        p_level: currentLevel + 1
      });

      if (error) throw error;
      ui.message.textContent = "Zakup zakończony pomyślnie.";
      await refresh();
    } catch (error) {
      ui.message.textContent = error?.message || "Nie udało się kupić wyposażenia.";
      await refresh();
    }
  });

  await refresh();
}

init().catch((error) => {
  console.error("Błąd uruchamiania sklepu:", error);
});
