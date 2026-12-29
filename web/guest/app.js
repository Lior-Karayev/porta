// Draws the page and connects it to the browser. What it decides is in logic.js.
import { statusUrl } from "./config.js";
import {
  askStatus,
  createPage,
  formatInstant,
  languageOf,
  tokenOf,
} from "./logic.js";
import { texts } from "./texts.js";

const language = languageOf(navigator.languages);
const text = texts[language];
document.documentElement.lang = language;
document.documentElement.dir = language === "he" ? "rtl" : "ltr";

const [card, greeting, progress, message, details, again] = [
  "card",
  "greeting",
  "progress",
  "message",
  "details",
  "again",
].map((id) => document.getElementById(id));

/** A value from outside, always as text and with its own direction, so that it cannot reorder the words around it. */
function isolated(value, direction = "auto") {
  const element = document.createElement("bdi");
  element.dir = direction;
  element.textContent = value;
  return element;
}

function instant(iso, timeZone) {
  const { weekday, numbers } = formatInstant(iso, timeZone, language);
  const element = document.createElement("bdi");
  element.append(weekday, " ", isolated(numbers, "ltr"));
  return element;
}

/** The text of [key], with the elements of [values] in place of `{name}`. */
function fill(key, values = {}) {
  return text[key].split(/\{(\w+)\}/).map((part, i) =>
    i % 2 === 1 ? values[part] : part
  );
}

/** Whether "Check again" had the focus when it was hidden for a new question. */
let hadFocus = false;

function show(view) {
  card.dataset.started = "";
  document.getElementById("failed").hidden = true;
  card.dataset.state = view.kind;
  hadFocus ||= document.activeElement === again;
  const named = view.guestName !== undefined;
  greeting.hidden = !named;
  greeting.replaceChildren(
    ...(named ? fill("guest.greeting", { name: isolated(view.guestName) }) : []),
  );

  // Written once for each answer, in one step, so a screen reader hears it once (NFR-15). Empty while asking.
  message.replaceChildren();
  delete message.dataset.messageKey;
  if (view.messageKey) {
    const words = document.createElement("span");
    words.append(...fill(view.messageKey, {
      start: view.start && instant(view.start, view.timeZone),
      end: view.end && instant(view.end, view.timeZone),
    }));
    message.dataset.messageKey = view.messageKey;
    message.append(words);
  }

  const rows = !named ? [] : [
    ["label.community", isolated(view.communityName)],
    ["label.gate", isolated(view.gateName)],
    ["label.from", view.from && instant(view.from, view.timeZone)],
    ["label.until", view.until && instant(view.until, view.timeZone)],
    ["label.timeZone", isolated(view.timeZone, "ltr")],
    [
      "label.openings",
      view.openings !== undefined && isolated(String(view.openings), "ltr"),
    ],
  ];
  details.replaceChildren(...rows.filter(([, value]) => value).map(row));
  details.hidden = !named;

  again.hidden = !view.actionKey;
  again.textContent = view.actionKey ? text[view.actionKey] : "";
  if (hadFocus && view.kind !== "loading") {
    hadFocus = false;
    (again.hidden ? card : again).focus(); // The button came back, or it is gone and the card is read instead.
  }
}

function row([key, value]) {
  const element = document.createElement("div");
  const label = document.createElement("dt");
  const content = document.createElement("dd");
  label.textContent = text[key];
  content.append(value);
  element.dataset.row = key;
  element.append(label, content);
  return element;
}

const page = createPage({
  ask: (token) =>
    askStatus(token, { statusUrl, fetch: (...args) => fetch(...args) }),
  show,
  timers: {
    set: (run, ms) => setTimeout(run, ms),
    clear: (id) => clearTimeout(id),
    now: () => performance.now(),
  },
});

progress.setAttribute("aria-label", text["guest.loading"]);
again.addEventListener("click", () => page.check());
addEventListener("hashchange", () => page.open(tokenOf(location.hash)));
document.addEventListener("visibilitychange", () => {
  if (document.visibilityState === "visible") page.check();
});
addEventListener("pageshow", (event) => {
  if (event.persisted) page.check();
});
page.open(tokenOf(location.hash));
