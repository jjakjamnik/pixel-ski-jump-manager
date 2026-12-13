(() => {
  const updateClock = () => {
    const time = new Date().toLocaleTimeString("pl-PL", { hour12: false });
    document.querySelectorAll(".js-clock").forEach((node) => { node.textContent = time; });
  };
  updateClock();
  window.setInterval(updateClock, 1000);
  const toggle = document.querySelector(".js-menu-toggle");
  const sidebar = document.querySelector(".sidebar");
  if (toggle && sidebar) toggle.addEventListener("click", () => {
    const open = sidebar.classList.toggle("is-open");
    toggle.setAttribute("aria-expanded", String(open));
  });
  const current = location.pathname.split("/").pop() || "index.html";
  document.querySelectorAll(".site-nav a").forEach((a) => {
    if (a.getAttribute("href") === current) a.setAttribute("aria-current", "page");
  });
})();