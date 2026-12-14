import { supabase } from "./supabase-client.js";
import { generateLiveCommentarySegment } from "./live-commentary.mjs";

const byId = (id) => document.getElementById(id);
const elements = {
  status: byId("live-status"),
  eventName: byId("live-event-name"),
  eventMeta: byId("live-event-meta"),
  roundMeta: byId("live-round-meta"),
  playerTurn: byId("live-player-turn"),
  playerTurnName: byId("live-player-turn-name"),
  playerTurnPosition: byId("live-player-turn-position"),
  playerTurnCountdown: byId("live-player-turn-countdown"),
  card: byId("live-athlete-card"),
  startNumber: byId("live-start-number"),
  athleteName: byId("live-athlete-name"),
  nationality: byId("live-nationality"),
  wind: byId("live-wind"),
  windPoints: byId("live-wind-points"),
  distance: byId("live-distance"),
  scoreDistance: byId("live-score-distance"),
  distancePoints: byId("live-distance-points"),
  judgeA: byId("live-judge-a"),
  judgeB: byId("live-judge-b"),
  judgeC: byId("live-judge-c"),
  judgeD: byId("live-judge-d"),
  judgeE: byId("live-judge-e"),
  judgeTotal: byId("live-judge-total"),
  totalPoints: byId("live-total-points"),
  eventTotalPoints: byId("live-event-total"),
  eventTotalLabel: byId("live-event-total-label"),
  place: byId("live-place"),
  fall: byId("live-fall"),
  commentary: byId("live-commentary"),
  next: byId("live-next"),
  nextName: byId("live-next-name"),
  nextNumber: byId("live-next-number"),
  progress: byId("live-progress"),
  clock: byId("live-clock"),
  leaderboardBody: byId("live-leaderboard-body")
};

let latestState = null;
let serverOffsetMs = 0;
let commentaryKey = "";
let commentaryStepKey = "";
let highlightedStartNumber = null;
let pollInProgress = false;
let playerTurnEventId = null;
let playerTurnStartNumber = null;
let playerTurnLookupInProgress = false;

const flagPaths = {
  "Austria":"../assets/source/flags/AUT.png","Bułgaria":"../assets/source/flags/BUL.png","Estonia":"../assets/source/flags/EST.png","Korea Południowa":"../assets/source/flags/KOR.png","Rosja":"../assets/source/flags/RUS.png","Turcja":"../assets/source/flags/TUR.png","Ukraina":"../assets/source/flags/UKR.png","Czechy":"../assets/source/flags/CZE.png",
  "Finlandia":"../assets/source/flags/FIN.png","Francja":"../assets/source/flags/FRA.png",
  "Japonia":"../assets/images/flags/JPN.svg","Kanada":"../assets/source/flags/CAN.png",
  "Niemcy":"../assets/images/flags/GER.svg","Norwegia":"../assets/source/flags/NOR.png",
  "Polska":"../assets/source/flags/POL.png","Rumunia":"../assets/source/flags/ROM.png",
  "Słowenia":"../assets/images/flags/SLO.svg","Szwajcaria":"../assets/source/flags/SUI.png",
  "Szwecja":"../assets/images/flags/SWE.svg","USA":"../assets/source/flags/USA.png",
  "Włochy":"../assets/source/flags/ITA.png"
};

function addFlag(container, nationality) {
  if (!container) return;
  container.replaceChildren();
  const src = flagPaths[nationality];
  if (src) {
    const flag = document.createElement("img");
    flag.className = "nationality-flag";
    flag.src = src;
    flag.alt = "Flaga: " + nationality;
    flag.width = 24;
    flag.height = 16;
    flag.loading = "lazy";
    container.append(flag);
  }
  container.append(document.createTextNode(nationality || "—"));
}

function setText(element, value, fallback = "—") {
  if (element) element.textContent = value == null || value === "" ? fallback : String(value);
}

function setLiveStatus(label, isLive = false) {
  setText(elements.status, label);
  if (elements.status) {
    elements.status.classList.toggle("is-live", isLive);
  }
}

function show(element, visible) {
  if (element) element.hidden = !visible;
}

function formatNumber(value, digits = 1, signed = false) {
  if (value == null || !Number.isFinite(Number(value))) return "—";
  const number = Number(value);
  const formatted = number.toLocaleString("pl-PL", {
    minimumFractionDigits: digits,
    maximumFractionDigits: digits
  });
  return signed && number > 0 ? `+${formatted}` : formatted;
}

function eventTypeLabel(type) {
  return ({
    qualification: "Kwalifikacje",
    saturday: "Konkurs Pucharu Świata — sobota",
    sunday: "Konkurs Pucharu Świata — niedziela"
  })[type] || "Zawody";
}

function eventHeading(event) {
  const location = [event.city, event.host_country].filter(Boolean).join(", ");
  return location || "Miejsce zawodów zostanie ogłoszone";
}

function formatSchedule(value) {
  if (!value) return "Termin do ustalenia";
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return "Termin do ustalenia";
  return date.toLocaleString("pl-PL", {
    weekday: "long", day: "2-digit", month: "2-digit", year: "numeric",
    hour: "2-digit", minute: "2-digit"
  });
}

function updateSiteClock() {
  const now = new Date();
  const time = byId("site-clock");
  const date = byId("site-date");
  const options = { timeZone: "Europe/Warsaw" };
  if (time) time.textContent = new Intl.DateTimeFormat("pl-PL", { ...options, hour: "2-digit", minute: "2-digit", second: "2-digit", hour12: false }).format(now);
  if (date) date.textContent = new Intl.DateTimeFormat("pl-PL", { ...options, weekday: "long", day: "2-digit", month: "long", year: "numeric" }).format(now);
}

function seededRandom(seedText) {
  let seed = 2166136261;
  for (const character of String(seedText)) {
    seed ^= character.charCodeAt(0);
    seed = Math.imul(seed, 16777619);
  }
  return () => {
    seed += 0x6D2B79F5;
    let value = seed;
    value = Math.imul(value ^ (value >>> 15), value | 1);
    value ^= value + Math.imul(value ^ (value >>> 7), value | 61);
    return ((value ^ (value >>> 14)) >>> 0) / 4294967296;
  };
}

async function loadPlayerStartNumber(eventId) {
  if (!eventId || playerTurnEventId === eventId || playerTurnLookupInProgress) return;
  playerTurnLookupInProgress = true;
  playerTurnEventId = eventId;
  playerTurnStartNumber = null;
  try {
    const { data: userData, error: userError } = await supabase.auth.getUser();
    if (userError) throw userError;
    if (!userData?.user) return;
    const { data: player, error: playerError } = await supabase.from("players").select("id, first_name, last_name").eq("user_id", userData.user.id).maybeSingle();
    if (playerError) throw playerError;
    if (!player) return;
    setText(elements.playerTurnName, player.first_name + " " + player.last_name);
    const { data: entry, error: entryError } = await supabase.from("competition_event_entries").select("start_number").eq("event_id", eventId).eq("participant_player_id", player.id).maybeSingle();
    if (entryError) throw entryError;
    playerTurnStartNumber = entry?.start_number == null ? null : Number(entry.start_number);
    updatePlayerTurn();
  } catch (error) { console.warn("LIVE player turn:", error); }
  finally { playerTurnLookupInProgress = false; }
}

function updatePlayerTurn() {
  if (!elements.playerTurn || !latestState?.round || playerTurnStartNumber == null) { show(elements.playerTurn, false); return; }
  const round = latestState.round;
  const currentOrder = Number(round.jump_number || 1);
  const total = Number(round.participants || 0);
  const remainingJumps = Math.max(0, playerTurnStartNumber - currentOrder);
  setText(elements.playerTurnPosition, playerTurnStartNumber + " / " + total);
  if (currentOrder > playerTurnStartNumber) setText(elements.playerTurnCountdown, "Twój skok w tej serii został już oddany.");
  else if (remainingJumps === 0) setText(elements.playerTurnCountdown, "TERAZ — to Twoja kolej!");
  else {
    const secondsUntil = Math.max(0, remainingJumps * 30 - Number(round.seconds_in_jump || 0));
    const minutes = Math.floor(secondsUntil / 60);
    const seconds = secondsUntil % 60;
    setText(elements.playerTurnCountdown, "Przed Tobą " + remainingJumps + " " + (remainingJumps === 1 ? "zawodnik" : "zawodników") + " · około " + minutes + ":" + String(seconds).padStart(2, "0"));
  }
  show(elements.playerTurn, true);
}
function renderEvent(event) {
  setText(elements.eventName, eventTypeLabel(event.event_type));
  const hill = event.hill_name && event.k_point
    ? `${event.hill_name} · K-${event.k_point}`
    : event.hill_name || (event.k_point ? `Punkt K-${event.k_point}` : "Skocznia do ogłoszenia");
  setText(elements.eventMeta, `${eventHeading(event)} · ${hill}`);
}

function resetJumpFields() {
  for (const key of [
    "wind", "windPoints", "distance", "scoreDistance", "distancePoints", "judgeA", "judgeB",
    "judgeC", "judgeD", "judgeE", "judgeTotal", "totalPoints", "eventTotalPoints", "place"
  ]) setText(elements[key], "—");
  setText(elements.fall, "");
  setText(elements.commentary, "");
  if (elements.commentary) delete elements.commentary.dataset.finalCommentary;
  show(elements.fall, false);
  show(elements.next, false);
  commentaryKey = "";
  commentaryStepKey = "";
}

function renderLeaderboard(rows) {
  const body = elements.leaderboardBody;
  if (!body) return;
  body.replaceChildren();
  if (!Array.isArray(rows) || rows.length === 0) {
    const row = document.createElement('tr');
    const cell = document.createElement('td');
    cell.colSpan = 6;
    cell.textContent = 'Klasyfikacja pojawi się po pierwszym skoku.';
    row.append(cell);
    body.append(row);
    return;
  }
  for (const result of rows) {
    const row = document.createElement('tr');
    const startNumber = Number(result.start_number);
    if (highlightedStartNumber != null && Number(highlightedStartNumber) === startNumber) row.classList.add('is-current');
    if (playerTurnStartNumber != null && playerTurnStartNumber === startNumber) row.classList.add('is-player');
    const values = [String(result.place) + '.', result.start_number];
    for (const value of values) {
      const cell = document.createElement('td');
      cell.textContent = String(value);
      row.append(cell);
    }
    const nameCell = document.createElement('td');
    nameCell.textContent = [result.first_name, result.last_name].filter(Boolean).join(' ');
    if (playerTurnStartNumber === startNumber) {
      const marker = document.createElement('span');
      marker.className = 'player-row-marker';
      marker.textContent = 'TY';
      nameCell.append(marker);
    }
    row.append(nameCell);
    const countryCell = document.createElement('td');
    addFlag(countryCell, result.nationality);
    row.append(countryCell);
    for (const value of [result.distance_m == null ? '—' : `${formatNumber(result.distance_m)} m`, `${formatNumber(result.total_points)} pkt`]) {
      const cell = document.createElement('td');
      cell.textContent = String(value);
      row.append(cell);
    }
    body.append(row);
  }
}
function renderStatus(state) {
  latestState = state;
  if (state.server_now) {
    serverOffsetMs = new Date(state.server_now).getTime() - Date.now();
  }

  if (state.event) { renderEvent(state.event); loadPlayerStartNumber(state.event.id); }

  if (state.state === "waiting") {
    show(elements.card, false);
    show(elements.progress, false);
    show(elements.next, false);
    setLiveStatus("Oczekiwanie na start transmisji");
    setText(elements.roundMeta, `Następne wydarzenie: tydzień ${state.event.week_number} · ${formatSchedule(state.event.scheduled_at)}`);
    setText(elements.clock, "—");
    return;
  }

  if (state.state === "between_rounds") {
    show(elements.card, false);
    show(elements.progress, false);
    show(elements.next, false);
    setLiveStatus("PRZERWA MIĘDZY SERIAMI");
    setText(elements.roundMeta, `Seria ${state.round.round_number} będzie następna.`);
    setText(elements.clock, "—");
    return;
  }

  if (state.state === "ready_to_advance") {
    show(elements.card, false);
    show(elements.progress, false);
    show(elements.next, false);
    setLiveStatus("SERIA ZAKOŃCZONA · OCZEKIWANIE NA WYNIKI");
    setText(elements.roundMeta, `Zakończono serię ${state.round.round_number} · ${state.round.participants} skoczków`);
    setText(elements.clock, "00:00");
    return;
  }

  if (state.state !== "live" || !state.current || !state.round) {
    show(elements.card, false);
    show(elements.progress, false);
    setLiveStatus("BRAK AKTYWNEJ TRANSMISJI");
    setText(elements.roundMeta, "Gdy rozpoczną się zawody, transmisja pojawi się tutaj.");
    setText(elements.clock, "—");
    return;
  }

  show(elements.card, true);
  show(elements.progress, true);
  setLiveStatus("LIVE", true);
  setText(elements.roundMeta, `Seria ${state.round.round_number} · Skoczek ${state.round.jump_number} z ${state.round.participants}`);
  setText(byId("live-round-label"), `TERAZ SKACZE · SERIA ${state.round.round_number}`);

  const current = state.current;
  const key = `${state.round.id}:${state.round.jump_number}`;
  const newJump = key !== commentaryKey;
  if (newJump) { resetJumpFields(); commentaryKey = key; highlightedStartNumber = null; }
  setText(elements.startNumber, current.start_number);
  setText(elements.athleteName, [current.first_name, current.last_name].filter(Boolean).join(" "));
  addFlag(elements.nationality, current.nationality);

  setText(elements.wind, current.wind_ms == null ? "—" : `${formatNumber(current.wind_ms, 1, true)} m/s`);
  setText(elements.windPoints, current.wind_points == null ? "—" : `${formatNumber(current.wind_points)} pkt`);
  setText(elements.distance, current.distance_m == null ? "—" : `${formatNumber(current.distance_m)} m`);
  setText(elements.scoreDistance, current.distance_m == null ? "—" : `${formatNumber(current.distance_m)} m`);
  setText(elements.distancePoints, current.distance_points == null ? "—" : `${formatNumber(current.distance_points)} pkt`);

  setText(elements.judgeA, current.judge_a == null ? "—" : `${formatNumber(current.judge_a)} pkt`);
  setText(elements.judgeB, current.judge_b == null ? "—" : `${formatNumber(current.judge_b)} pkt`);
  setText(elements.judgeC, current.judge_c == null ? "—" : `${formatNumber(current.judge_c)} pkt`);
  setText(elements.judgeD, current.judge_d == null ? "—" : `${formatNumber(current.judge_d)} pkt`);
  setText(elements.judgeE, current.judge_e == null ? "—" : `${formatNumber(current.judge_e)} pkt`);
  setText(elements.judgeTotal, current.judge_total == null ? "—" : `${formatNumber(current.judge_total)} pkt`);
  setText(elements.totalPoints, current.total_points == null ? "—" : `${formatNumber(current.total_points)} pkt`);
  setText(elements.eventTotalLabel, state.round.round_number === 1 ? "Suma po I serii" : "Suma konkursu");
  setText(elements.eventTotalPoints, current.event_total_points == null ? "—" : `${formatNumber(current.event_total_points)} pkt`);
  setText(elements.place, current.place == null ? "—" : `${current.place}. miejsce`);

  if (current.total_points != null && current.judge_total != null && Number(state.round.seconds_in_jump ?? 0) >= 29) {
    highlightedStartNumber = Number(current.start_number);
  }

  if (current.fell === true) {
    setText(elements.fall, "UPADEK");
    show(elements.fall, true);
  }

  const secondsInJump = Number(state.round.seconds_in_jump ?? 0);
  const commentaryPhases = [
    [0, "opening"], [3, "approach"], [6, "takeoff"], [9, "flight"],
    [12, "distance"], [15, "wind"], [18, "style"], [21, "landing"],
    [24, "judges"], [27, "total"], [29, "ranking"]
  ];
  const activePhase = commentaryPhases.filter(([second]) => secondsInJump >= second).at(-1);
  if (activePhase) {
    const [phaseStart, phase] = activePhase;
    const stepKey = `${key}:${phaseStart}`;
    if (stepKey !== commentaryStepKey) {
      const commentaryContext = {
        ...current,
        firstName: current.first_name,
        lastName: current.last_name,
        distance: current.distance_m,
        distancePoints: current.distance_points,
        wind: current.wind_ms,
        windPoints: current.wind_points,
        judgeTotal: current.judge_total,
        totalPoints: current.total_points
      };
      const seed = seededRandom(`${stepKey}:${current.start_number}`);
      setText(elements.commentary, generateLiveCommentarySegment(commentaryContext, phase, { rng: seed }));
      commentaryStepKey = stepKey;
    }
  }

  if (state.next) {
    setText(elements.nextNumber, state.next.start_number);
    setText(elements.nextName, [state.next.first_name, state.next.last_name].filter(Boolean).join(" "));
    show(elements.next, true);
  } else {
    show(elements.next, false);
  }
}

function updateBroadcastClock() {
  if (!latestState || latestState.state !== "live" || !latestState.round) return;
  const startedAt = new Date(latestState.round.broadcast_started_at).getTime();
  if (!Number.isFinite(startedAt)) return;

  const elapsed = Math.max(0, Math.floor((Date.now() + serverOffsetMs - startedAt) / 1000));
  const jumpIndex = Math.floor(elapsed / 30);
  if (jumpIndex + 1 !== latestState.round.jump_number) {
    highlightedStartNumber = null;
    if (elements.clock) elements.clock.textContent = "00:00";
    return;
  }

  const seconds = elapsed % 30;
  const remaining = 30 - seconds;
  latestState.round.seconds_in_jump = seconds;
  if (seconds >= 29 && latestState.current?.total_points != null && latestState.current?.judge_total != null) {
    highlightedStartNumber = Number(latestState.current.start_number);
  }
  updatePlayerTurn();
  if (elements.progress) { elements.progress.max = 30; elements.progress.value = seconds; }
  setText(elements.clock, `${String(Math.floor(remaining / 60)).padStart(2, "0")}:${String(remaining % 60).padStart(2, "0")}`);
}

async function pollBroadcast() {
  if (pollInProgress) return;
  pollInProgress = true;
  try {
    const [stateResult, leaderboardResult] = await Promise.all([
      supabase.rpc("get_live_broadcast_state"),
      supabase.rpc("get_live_broadcast_leaderboard")
    ]);
    if (stateResult.error) throw stateResult.error;
    if (stateResult.data) renderStatus(stateResult.data);
    if (leaderboardResult.error) {
      console.warn("LIVE leaderboard:", leaderboardResult.error);
    } else {
      renderLeaderboard(leaderboardResult.data);
    }
  } catch (error) {
    setLiveStatus("BŁĄD POŁĄCZENIA · PONAWIAM");
    console.error("LIVE broadcast:", error);
  } finally {
    pollInProgress = false;
  }
}

updateSiteClock();
window.setInterval(updateSiteClock, 1000);
pollBroadcast();
window.setInterval(pollBroadcast, 1000);
window.setInterval(updateBroadcastClock, 250);
