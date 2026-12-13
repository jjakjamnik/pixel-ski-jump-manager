import { supabase } from "./supabase-client.js";

const showError = (text) => {
  const content = document.querySelector("#TRESC .ZAWARTOSC");
  if (!content) return;
  const notice = document.createElement("p");
  notice.textContent = text;
  notice.style.color = "#a00000";
  content.prepend(notice);
};

function updateProfileTable(player) {
  const table = document.querySelector("#TRESC .ZAWARTOSC table");
  if (!table) return;

  const rows = Array.from(table.querySelectorAll("tr"));
  const heading = rows.find((row) => row.textContent.includes("Zawodnik:"));
  if (heading) {
    const cell = heading.querySelector("td");
    if (cell) cell.textContent = `Zawodnik: ${player.first_name} ${player.last_name}`;
  }

  const values = {
    "Imię:": player.first_name,
    "Nazwisko:": player.last_name,
    "Wiek:": String(player.age),
    "Doświadczenie:": "—",
    "Morale:": "—",
    "Forma:": "—",
    "Technika:": "—",
    "Kondycja:": "—",
    "Odbicie:": "—",
    "Lądowanie:": "—"
  };

  rows.forEach((row) => {
    const cells = Array.from(row.querySelectorAll("td"));
    const label = cells.find((cell) => Object.prototype.hasOwnProperty.call(values, cell.textContent.trim()));
    if (label) {
      const valueCell = cells[cells.indexOf(label) + 1];
      if (valueCell) valueCell.textContent = values[label.textContent.trim()];
    }

    if (cells.some((cell) => cell.textContent.trim() === "Narodowość:")) {
      const valueCell = cells[cells.findIndex((cell) => cell.textContent.trim() === "Narodowość:") + 1];
      if (valueCell) valueCell.textContent = player.nationality;
    }
  });

  if (heading && !table.querySelector("[data-player-id-row]")) {
    const idRow = document.createElement("tr");
    idRow.dataset.playerIdRow = "true";
    idRow.innerHTML = "<td></td><td style=\"text-align:right\"><b>ID:</b></td><td></td>";
    idRow.cells[2].textContent = String(player.id);
    heading.after(idRow);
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
    .select("id, first_name, last_name, age, nationality")
    .eq("user_id", session.user.id)
    .single();

  if (error || !player) {
    showError("Nie udało się wczytać profilu zawodnika. Zaloguj się ponownie.");
    return;
  }

  updateProfileTable(player);
})();
