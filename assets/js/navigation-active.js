/* Automatyczne oznaczanie aktywnej pozycji nawigacji Pixel Ski Jump Manager. */
(() => {
  const normalize = value => { try { return new URL(value, location.href).pathname.replace(/\\/+$/, "") || "/"; } catch { return ""; } };
  const current = normalize(location.href);
  document.querySelectorAll("#MENU a[href], #LINKI a[href], .broadcast-nav a[href]").forEach(link => {
    if (normalize(link.href) === current) { link.setAttribute("aria-current", "page"); link.classList.add("is-active-page"); }
  });
})();