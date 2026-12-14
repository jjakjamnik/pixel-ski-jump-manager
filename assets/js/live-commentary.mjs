const OPENING_TEMPLATES = Object.freeze([
  "{firstName} {lastName}, {age} {ageWord}. Reprezentacja: {nationality}.",
  "Teraz na belce {firstName} {lastName}. Wiek zawodnika: {age} {ageWord}, narodowość: {nationality}.",
  "Przed nami próba {firstName} {lastName}. Zawodnik ma {age} {ageWord}, a jego kraj to {nationality}.",
  "{firstName} {lastName} jest gotowy do skoku. Ma {age} {ageWord} i reprezentuje kraj {nationality}."
]);

const PODIUM_TEMPLATES = Object.freeze([
  "Kapitalna próba — {distance} m i aż {points} punktów! To daje {place}. miejsce.",
  "Ależ skok! {distance} m, {points} punktów i prowadzenie na {place}. miejscu.",
  "Znakomita odległość {distance} m. Po tej próbie zawodnik ma {points} punktów i jest {place}."
]);

const TOP_TEN_TEMPLATES = Object.freeze([
  "Bardzo mocny wynik: {distance} m i {points} punktów. Aktualnie {place}. miejsce.",
  "To może być ważny skok w walce o czołówkę — {distance} m, {points} punktów i {place}. pozycja.",
  "Dobra próba! {firstName} uzyskuje {distance} m i zajmuje {place}. miejsce."
]);

const TOP_THIRTY_TEMPLATES = Object.freeze([
  "{distance} m daje {points} punktów. Na tę chwilę jest to {place}. miejsce.",
  "Solidna próba {firstName} — {distance} m i {place}. pozycja po skoku.",
  "Zawodnik dopisuje {points} punktów. Po tej próbie plasuje się na {place}. miejscu."
]);

const OUTSIDE_THIRTY_TEMPLATES = Object.freeze([
  "Tym razem {distance} m i {points} punktów. To obecnie {place}. miejsce.",
  "Nie jest to wynik na ścisłą czołówkę. {firstName} ma {distance} m i zajmuje {place}. pozycję.",
  "Po skoku na {distance} m zawodnik otrzymuje {points} punktów i jest {place}."
]);

function pick(items, rng) {
  const sample = Number(rng());
  if (!Number.isFinite(sample) || sample < 0 || sample >= 1) {
    throw new RangeError("Generator losowy musi zwracać wartości od 0 do mniej niż 1.");
  }
  return items[Math.floor(sample * items.length)];
}

function numericText(value, digits = 1) {
  const number = Number(value);
  return Number.isFinite(number) ? number.toFixed(digits) : "—";
}

function requiredText(value, fallback) {
  const text = String(value ?? "").trim();
  return text || fallback;
}

function ageWord(count) {
  if (count === 1) return "rok";
  const lastTwo = count % 100;
  const last = count % 10;
  return last >= 2 && last <= 4 && !(lastTwo >= 12 && lastTwo <= 14) ? "lata" : "lat";
}

function pluralWins(count) {
  if (count === 1) return "zwycięstwo";
  const lastTwo = count % 100;
  const last = count % 10;
  return last >= 2 && last <= 4 && !(lastTwo >= 12 && lastTwo <= 14)
    ? "zwycięstwa"
    : "zwycięstw";
}

export function generateLiveCommentary(context = {}, options = {}) {
  const rng = options.rng ?? Math.random;
  if (typeof rng !== "function") throw new TypeError("Generator losowy musi być funkcją.");

  const firstName = requiredText(context.firstName ?? context.first_name, "Zawodnik");
  const lastName = requiredText(context.lastName ?? context.last_name, "");
  const ageValue = Number(context.age);
  const age = Number.isInteger(ageValue) && ageValue > 0 ? ageValue : "—";
  const ageWordValue = Number.isInteger(ageValue) && ageValue > 0 ? ageWord(ageValue) : "lat";
  const nationality = requiredText(context.nationality, "nieznany kraj");
  const distance = numericText(context.distance ?? context.distance_m);
  const points = numericText(context.totalPoints ?? context.total_points);
  const windValue = Number(context.wind ?? context.wind_ms);
  const wind = Number.isFinite(windValue)
    ? `${windValue > 0 ? "+" : ""}${windValue.toFixed(1)}`
    : "—";
  const placeValue = Number(context.place);
  const place = Number.isInteger(placeValue) && placeValue > 0 ? placeValue : "—";

  const opening = pick(OPENING_TEMPLATES, rng);
  const performanceTemplates = placeValue <= 3
    ? PODIUM_TEMPLATES
    : placeValue <= 10
      ? TOP_TEN_TEMPLATES
      : placeValue <= 30
        ? TOP_THIRTY_TEMPLATES
        : OUTSIDE_THIRTY_TEMPLATES;
  const performance = pick(performanceTemplates, rng);

  const parts = [
    opening.replaceAll("{firstName}", firstName)
      .replaceAll("{lastName}", lastName)
      .replaceAll("{age}", String(age))
      .replaceAll("{ageWord}", ageWordValue)
      .replaceAll("{nationality}", nationality)
      .replace(/\s+,/g, ",")
      .replace(/\s+\./g, ".")
  ];

  const wins = Number(context.worldCupWins ?? context.world_cup_wins ?? 0);
  if (Number.isInteger(wins) && wins > 0) {
    parts.push(`Ma już na koncie ${wins} ${pluralWins(wins)} w Pucharze Świata.`);
  }

  const previousPlace = Number(context.lastPlace ?? context.last_place);
  if (Number.isInteger(previousPlace) && previousPlace > 0) {
    parts.push(`W poprzednim konkursie zajął ${previousPlace}. miejsce.`);
  }

  if (Number.isFinite(windValue)) parts.push(`Wiatr wynosi ${wind} m/s.`);

  parts.push(performance
    .replaceAll("{firstName}", firstName)
    .replaceAll("{lastName}", lastName)
    .replaceAll("{distance}", distance)
    .replaceAll("{points}", points)
    .replaceAll("{place}", String(place))
  );

  return parts.join(" ");
}

export const LIVE_COMMENTARY_TEMPLATE_COUNTS = Object.freeze({
  opening: OPENING_TEMPLATES.length,
  podium: PODIUM_TEMPLATES.length,
  topTen: TOP_TEN_TEMPLATES.length,
  topThirty: TOP_THIRTY_TEMPLATES.length,
  outsideThirty: OUTSIDE_THIRTY_TEMPLATES.length
});


const LIVE_SEGMENTS = Object.freeze({
  opening: [
    "Na belce {name}. Przed zawodnikiem pełne trzydzieści sekund transmisji — za chwilę ruszy w dół rozbiegu.",
    "{name} koncentruje się przed próbą. To ważny moment konkursu, a każdy punkt może mieć znaczenie dla końcowego miejsca.",
    "Teraz swoją próbę rozpoczyna {name}. Obserwujemy przygotowanie, pozycję najazdową i warunki panujące na skoczni."
  ],
  approach: [
    "{name} rusza z belki. Nabiera prędkości na rozbiegu, pilnuje stabilnej sylwetki i przygotowuje się do odbicia.",
    "Najazd przebiega płynnie. Zawodnik utrzymuje pozycję, a prędkość rośnie z każdym metrem rozbiegu.",
    "Jesteśmy w fazie najazdu. Teraz liczy się rytm, równowaga i dobre wyczucie progu."
  ],
  takeoff: [
    "Odbicie! {name} opuszcza próg i przechodzi do fazy lotu. Teraz najważniejsze będą stabilność oraz kontrola nart.",
    "Jest wybicie z progu. Zawodnik układa się do lotu i szuka optymalnej pozycji aerodynamicznej.",
    "Skoczek jest już w powietrzu. Dobre odbicie daje szansę na daleki lot, ale próba wciąż wymaga pełnej kontroli."
  ],
  flight: [
    "Lot trwa. {name} utrzymuje sylwetkę, a każdy ruch w powietrzu wpływa na stabilność i możliwość uzyskania dobrego wyniku.",
    "Zawodnik szybuje nad zeskokiem. Czekamy na dalszy rozwój próby i pomiar odległości.",
    "W tej fazie kluczowa jest równowaga. Skoczek kontroluje tor lotu i przygotowuje się do lądowania."
  ],
  distance: [
    "Mamy pomiar: {distance} metrów. To pierwszy konkretny rezultat tej próby; przeliczenie daje {distancePoints} punktów za odległość.",
    "{name} ląduje na {distance} metrach. Za samą odległość zapisujemy {distancePoints} punktów.",
    "Odległość została zmierzona — {distance} m. W przeliczeniu na punkty odległościowe daje to {distancePoints}."
  ],
  wind: [
    "Warunki wietrzne: {wind} m/s. Korekta za wiatr wynosi {windPoints} punktów, zgodnie z kierunkiem i siłą podmuchu.",
    "Poznaliśmy wpływ wiatru: {wind} m/s, czyli {windPoints} punktów rekompensaty. Ten składnik zostanie doliczony do noty.",
    "Wiatr został przeliczony na punkty: {windPoints}. To ważna część wyniku, która może wyraźnie zmienić końcową notę."
  ],
  style: [
    "Sędziowie oceniają styl. Każda z pięciu not jest prezentowana osobno, a do sumy wchodzą trzy środkowe oceny.",
    "Teraz oceny za styl. Oprócz odległości i wiatru to właśnie noty sędziowskie składają się na końcowy rezultat.",
    "Przechodzimy do ocen sędziowskich. Liczy się jakość odbicia, pozycja w locie i pewność lądowania."
  ],
  landing: [
    "Próba zakończona. {name} bezpiecznie kończy skok, a my czekamy na komplet pięciu not i oficjalne podsumowanie.",
    "Zawodnik jest już po lądowaniu. Za moment poznamy pełny zestaw ocen i ostateczną notę za tę próbę.",
    "Koniec lotu i lądowanie. Wynik nie zostanie jeszcze dopisany do tabeli — najpierw muszą pojawić się wszystkie noty."
  ],
  judges: [
    "Komplet ocen sędziowskich jest już widoczny. Po odrzuceniu skrajnych not suma trzech środkowych wynosi {judgeTotal} punktów.",
    "Znamy noty wszystkich pięciu sędziów. Do wyniku wliczamy trzy środkowe oceny, co daje {judgeTotal} punktów za styl.",
    "Oceny zostały podane: {judges}. Suma punktów za styl wynosi {judgeTotal}. Teraz łączymy wszystkie składniki."
  ],
  total: [
    "Oficjalna nota za skok to {total} punktów. Po uwzględnieniu dotychczasowych wyników zawodnik zajmuje {place}. miejsce.",
    "Mamy końcowe rozliczenie: {distancePoints} pkt za odległość, {windPoints} pkt za wiatr i {judgeTotal} pkt za styl. Łącznie {total} punktów.",
    "Wynik zatwierdzony: {total} punktów. Aktualna pozycja w konkursie to {place}. miejsce."
  ],
  ranking: [
    "{name} zostaje sklasyfikowany na {place}. miejscu. Cały wiersz zawodnika jest teraz wyróżniony w tabeli wyników.",
    "Po pokazaniu wszystkich not i przeliczeniu punktów znamy pozycję: {place}. miejsce. Wynik trafia do klasyfikacji.",
    "To już oficjalna pozycja po tej próbie — {place}. miejsce i {total} punktów. Zawodnik zostaje dopisany do tabeli."
  ]
});

export function generateLiveCommentarySegment(context = {}, phase = "opening", options = {}) {
  const rng = options.rng ?? Math.random;
  if (typeof rng !== "function") throw new TypeError("Generator losowy musi być funkcją.");
  const templates = LIVE_SEGMENTS[phase] ?? LIVE_SEGMENTS.opening;
  const firstName = requiredText(context.firstName ?? context.first_name, "Zawodnik");
  const lastName = requiredText(context.lastName ?? context.last_name, "");
  const values = {
    name: [firstName, lastName].filter(Boolean).join(" "),
    distance: numericText(context.distance ?? context.distance_m),
    distancePoints: numericText(context.distancePoints ?? context.distance_points),
    wind: Number.isFinite(Number(context.wind ?? context.wind_ms))
      ? Number(context.wind ?? context.wind_ms).toFixed(1) : "—",
    windPoints: numericText(context.windPoints ?? context.wind_points),
    judgeTotal: numericText(context.judgeTotal ?? context.judge_total),
    total: numericText(context.totalPoints ?? context.total_points),
    place: Number.isInteger(Number(context.place)) && Number(context.place) > 0 ? String(context.place) : "—",
    judges: ["judge_a","judge_b","judge_c","judge_d","judge_e"]
      .map(key => context[key] == null ? "—" : numericText(context[key])).join(" / ")
  };
  return pick(templates, rng).replace(/\{(\w+)\}/g, (_, key) => values[key] ?? "—");
}
