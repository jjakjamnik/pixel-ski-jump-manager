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
  const setText = (selector, value) => {
    const element = document.querySelector(selector);
    if (element) element.textContent = value ?? "—";
  };

  setText("#player-name", `${player.first_name} ${player.last_name}`);
  setText("#player-first-name", player.first_name);
  setText("#player-last-name", player.last_name);
  setText("#player-id", String(player.id).padStart(3, "0"));
  setText("#player-age", String(player.age));
  setText("#player-nationality", player.nationality);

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
