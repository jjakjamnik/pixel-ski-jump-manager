import { supabase } from "./supabase-client.js";

const registerForm = document.querySelector("#register-form");
const loginForm = document.querySelector("#login-form");
const message = document.querySelector("#auth-message");
const modeButton = document.querySelector("#auth-mode-toggle");
const forgotButton = document.querySelector("#forgot-password");
const resetForm = document.querySelector("#reset-password-form");

function showMessage(text, isError = false) {
  if (!message) return;
  message.textContent = text;
  message.style.color = isError ? "#a00000" : "#176b27";
}

function showMode(mode) {
  const registering = mode === "register";
  registerForm.hidden = !registering;
  loginForm.hidden = registering;
  if (resetForm) resetForm.hidden = true;
  modeButton.textContent = registering
    ? "Masz już konto? Zaloguj się"
    : "Nie masz konta? Zarejestruj się";
  showMessage("");
}

// Link z wiadomości odzyskiwania hasła wraca na stronę główną.
// Tutaj użytkownik ustawia nowe hasło w osobnym formularzu.
supabase.auth.onAuthStateChange((event) => {
  if (event === "PASSWORD_RECOVERY") {
    registerForm.hidden = true;
    loginForm.hidden = true;
    resetForm.hidden = false;
    modeButton.hidden = true;
    showMessage("Otworzono odzyskiwanie hasła. Ustaw nowe hasło poniżej.");
  }
});

forgotButton?.addEventListener("click", async () => {
  const email = String(loginForm.elements.email.value || "").trim();
  if (!email) {
    showMessage("Najpierw wpisz adres e-mail w formularzu logowania.", true);
    loginForm.elements.email.focus();
    return;
  }
  forgotButton.disabled = true;
  showMessage("Wysyłanie linku do zmiany hasła...");
  try {
    const redirectTo = window.location.origin + "/pixel-ski-jump-manager/";
    const { error } = await supabase.auth.resetPasswordForEmail(email, { redirectTo });
    if (error) throw error;
    showMessage("Jeśli konto z tym adresem istnieje, wysłaliśmy link do zmiany hasła. Sprawdź też SPAM.");
  } catch (error) {
    showMessage(error.message || "Nie udało się wysłać linku.", true);
  } finally {
    forgotButton.disabled = false;
  }
});

resetForm?.addEventListener("submit", async (event) => {
  event.preventDefault();
  const password = String(new FormData(resetForm).get("password") || "");
  if (password.length < 8) {
    showMessage("Hasło musi mieć co najmniej 8 znaków.", true);
    return;
  }
  const submit = resetForm.querySelector('button[type="submit"]');
  submit.disabled = true;
  showMessage("Zapisywanie nowego hasła...");
  try {
    const { error } = await supabase.auth.updateUser({ password });
    if (error) throw error;
    await supabase.auth.signOut();
    resetForm.hidden = true;
    modeButton.hidden = false;
    showMode("login");
    showMessage("Hasło zostało zmienione. Możesz się teraz zalogować.");
  } catch (error) {
    showMessage(error.message || "Nie udało się zmienić hasła.", true);
  } finally {
    submit.disabled = false;
  }
});

async function ensurePlayerProfile(user) {
  const { data: existing, error: readError } = await supabase
    .from("players")
    .select("id")
    .eq("user_id", user.id)
    .maybeSingle();

  if (readError) throw readError;
  if (existing) return existing;

  const metadata = user.user_metadata || {};
  const firstName = String(metadata.first_name || "").trim();
  const lastName = String(metadata.last_name || "").trim();
  const nationality = String(metadata.nationality || "").trim();

  if (!firstName || !lastName || !nationality) {
    throw new Error("Konto nie ma jeszcze kompletnego profilu zawodnika. Skontaktuj się z administratorem gry.");
  }

  const { data: created, error: insertError } = await supabase
    .from("players")
    .insert({
      user_id: user.id,
      first_name: firstName,
      last_name: lastName,
      age: 16,
      nationality
    })
    .select("id")
    .single();

  if (insertError) throw insertError;
  return created;
}

async function enterGame(user) {
  await ensurePlayerProfile(user);
  window.location.href = "pages/dane.html";
}

modeButton?.addEventListener("click", () => {
  showMode(loginForm.hidden ? "login" : "register");
});

registerForm?.addEventListener("submit", async (event) => {
  event.preventDefault();
  const form = new FormData(registerForm);
  const email = String(form.get("email") || "").trim();
  const password = String(form.get("password") || "");
  const firstName = String(form.get("first_name") || "").trim();
  const lastName = String(form.get("last_name") || "").trim();
  const nationality = String(form.get("nationality") || "").trim();

  if (!firstName || !lastName || !nationality) {
    showMessage("Uzupełnij wszystkie dane zawodnika.", true);
    return;
  }

  const submit = registerForm.querySelector('button[type="submit"]');
  submit.disabled = true;
  showMessage("Tworzenie konta...");

  try {
    const { data, error } = await supabase.auth.signUp({
      email,
      password,
      options: {
        data: {
          first_name: firstName,
          last_name: lastName,
          nationality,
          age: 16
        },
        emailRedirectTo: window.location.origin + window.location.pathname
      }
    });

    if (error) throw error;

    if (data.session && data.user) {
      await enterGame(data.user);
    } else {
      showMode("login");
      showMessage("Konto utworzone. Sprawdź pocztę i potwierdź adres e-mail. Następnie wróć tutaj i zaloguj się.");
      loginForm.elements.email.value = email;
    }
  } catch (error) {
    showMessage(error.message || "Nie udało się utworzyć konta.", true);
  } finally {
    submit.disabled = false;
  }
});

loginForm?.addEventListener("submit", async (event) => {
  event.preventDefault();
  const form = new FormData(loginForm);
  const email = String(form.get("email") || "").trim();
  const password = String(form.get("password") || "");
  const submit = loginForm.querySelector('button[type="submit"]');
  submit.disabled = true;
  showMessage("Logowanie...");

  try {
    const { data, error } = await supabase.auth.signInWithPassword({ email, password });
    if (error) throw error;
    await enterGame(data.user);
  } catch (error) {
    showMessage(error.message || "Nie udało się zalogować.", true);
  } finally {
    submit.disabled = false;
  }
});

(async () => {
  const { data: { session } } = await supabase.auth.getSession();
  if (session?.user) {
    try {
      await enterGame(session.user);
    } catch (error) {
      showMessage(error.message || "Nie udało się wczytać profilu.", true);
    }
  }
})();
