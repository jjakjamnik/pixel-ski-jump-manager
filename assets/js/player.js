/* Mechanika 2 — model zawodnika.
 * Wartości startowe pochodzą z zachowanej makiety profilu.
 * Finanse i Fan Club zostają puste do wdrożenia mechaniki Ekonomii.
 */
(() => {
  "use strict";

  const player = Object.freeze({
    id: "Player001",
    firstName: "Player",
    lastName: "001",
    age: 20,
    nationality: "Czechy",
    skills: Object.freeze({
      technique: "Kiepski",
      fitness: "Zadowalający",
      takeoff: "Przeciętny",
      landing: "Finezyjny"
    }),
    finances: null,
    fanClub: null
  });

  window.PSJM_PLAYER = player;

  const renderProfile = () => {
    const table = document.querySelector("#TRESC .ZAWARTOSC table");
    if (!table) return;

    const rows = Array.from(table.querySelectorAll("tr"));
    const header = rows.find((row) => row.textContent.includes("Zawodnik:"));
    if (header) {
      const heading = header.querySelector("td");
      if (heading) heading.textContent = `Zawodnik: ${player.id}`;
    }

    const values = {
      "Imię:": player.firstName,
      "Nazwisko:": player.lastName,
      "Wiek:": String(player.age),
      "Technika:": player.skills.technique,
      "Kondycja:": player.skills.fitness,
      "Odbicie:": player.skills.takeoff,
      "Lądowanie:": player.skills.landing
    };

    rows.forEach((row) => {
      const cells = Array.from(row.querySelectorAll("td"));
      const label = cells.find((cell) => values[cell.textContent.trim()] !== undefined);
      if (label) {
        const valueCell = cells[cells.indexOf(label) + 1];
        if (valueCell) valueCell.textContent = values[label.textContent.trim()];
      }
      if (cells.some((cell) => cell.textContent.trim() === "Narodowość:")) {
        const flag = row.querySelector("img");
        if (flag) flag.alt = player.nationality;
      }
    });

    if (header && !table.querySelector("[data-player-id-row]")) {
      const idRow = document.createElement("tr");
      idRow.dataset.playerIdRow = "true";
      idRow.innerHTML = '<td></td><td style="text-align:right"><b>ID:</b></td><td></td>';
      idRow.cells[2].textContent = player.id;
      header.after(idRow);
    }

    // Pola ekonomiczne są częścią profilu, ale ich wartości dostarczy Mechanika 11.
    const economicFields = [
      ["Stan finansów:", player.finances],
      ["Fan Club:", player.fanClub]
    ];
    economicFields.forEach(([label, value]) => {
      if (value === null || table.querySelector(`[data-player-field="${label}"]`)) return;
      const row = document.createElement("tr");
      row.dataset.playerField = label;
      row.innerHTML = '<td></td><td style="text-align:right"></td><td></td>';
      row.cells[1].textContent = label;
      row.cells[2].textContent = String(value);
      table.tBodies[0]?.append(row);
    });
  };

  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", renderProfile, { once: true });
  } else {
    renderProfile();
  }
})();
