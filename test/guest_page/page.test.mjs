// The guest page in a real browser, with the headers of the Hosting configuration and a stubbed Edge Function
// (P-F04.2, #59). Run: see README.md. CHROMIUM_PATH chooses a browser that is already installed.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { createServer } from "node:http";
import { after, before, test } from "node:test";
import { chromium } from "playwright";

import { answer, NOT_STARTED, READY } from "./answers.mjs";

const TOKEN = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8";
const source = (path) => new URL(`../../${path}`, import.meta.url);
const TYPES = { html: "text/html", css: "text/css", js: "text/javascript" };

let browser, server, backend, other, site, api, elsewhere;
/** What the stubbed Edge Function does next, and what it and the page's server were asked. */
let reply;
let asked = [];
let visited = [];
/** What the other address was asked. */
const strangers = [];

const listen = (s) => new Promise((resolve) => s.listen(0, "127.0.0.1", () => resolve(`http://127.0.0.1:${s.address().port}`)));

before(async () => {
  backend = createServer(async (req, res) => {
    res.setHeader("access-control-allow-origin", site);
    res.setHeader("access-control-allow-headers", "content-type");
    if (req.method === "OPTIONS") return res.writeHead(204).end();
    let body = "";
    for await (const chunk of req) body += chunk;
    asked.push({ url: req.url, headers: req.headers, body });
    const next = reply;
    if (next === null) return; // Never answers.
    const status = typeof next === "number" ? next : 200;
    res.writeHead(status, { "content-type": "application/json" }).end(JSON.stringify(next));
  });
  api = await listen(backend);
  // Another address that answers every page, so only the page's own policy can stop a request to it.
  other = createServer((req, res) => {
    strangers.push(req.url);
    res.writeHead(200, { "access-control-allow-origin": "*" }).end("ok");
  });
  elsewhere = await listen(other);

  const config = JSON.parse(
    (await readFile(source("config/guest_page.firebase.json"), "utf8")).replaceAll("__FUNCTIONS_ORIGIN__", api),
  ).hosting;
  server = createServer(async (req, res) => {
    visited.push({ url: req.url, referer: req.headers.referer });
    for (const { key, value } of config.headers[0].headers) res.setHeader(key, value);
    const path = req.url.split("?")[0];
    const file = path === "/" || /^\/i(\/.*)?$/.test(path) ? "/index.html" : path;
    if (file === "/config.js") {
      return res.writeHead(200, { "content-type": TYPES.js }).end(`export const statusUrl = "${api}/status";`);
    }
    try {
      const text = await readFile(source(`web/guest${file}`));
      res.writeHead(200, { "content-type": TYPES[file.split(".").pop()] }).end(text);
    } catch {
      res.writeHead(404).end();
    }
  });
  site = await listen(server);
  browser = await chromium.launch({ executablePath: process.env.CHROMIUM_PATH });
});
after(async () => {
  await browser?.close();
  for (const s of [server, backend, other]) {
    s?.closeAllConnections();
    s?.close();
  }
});

/** Opens a link as a guest would. Any error or refused resource of the page fails the test. */
async function open(t, { fragment = `#${TOKEN}`, answer: first = READY, clock = false, mayBlock = false, broken, ...options } = {}) {
  asked = [];
  visited = [];
  reply = first;
  const context = await browser.newContext({ locale: "en-US", viewport: { width: 360, height: 740 }, ...options });
  const page = await context.newPage();
  const problems = [];
  const logged = [];
  page.on("pageerror", (e) => problems.push(String(e)));
  page.on("console", (m) => logged.push(m.text()));
  t.after(async () => {
    await context.close();
    assert.deepEqual(problems, []);
    assert.ok(!logged.join().includes(TOKEN), "no token in the console");
    assert.ok(mayBlock || !logged.join().includes("Content Security Policy"), logged.join());
  });
  if (clock) await page.clock.install({ time: new Date("2030-01-01T00:00:00Z") }); // The phone's clock is wrong.
  if (broken) await page.route(broken, (route) => route.abort());
  await page.goto(`${site}/i/${fragment}`);
  return page;
}
const state = (page, key) => page.waitForSelector(`#message[data-message-key="${key}"]`);
const rows = (page) => page.$$eval("#details > div", (all) => all.map((row) => row.innerText.replace(/\s+/g, " ")));

test("AC-08.31 a valid invitation, in English", async (t) => {
  const page = await open(t);
  await state(page, "guest.ready");
  assert.equal(await page.innerText("h1"), "Hello Noa");
  assert.equal(await page.innerText("#message"), "Valid now");
  assert.deepEqual(await rows(page), [
    "Community Porta Demo",
    "Gate Main gate",
    "From Tue 05/01 10:00",
    "Until Tue 05/01 14:00",
    "Time zone Asia/Jerusalem",
    "Openings left 2",
  ]);
  assert.equal(await page.locator("button:visible").count(), 0, "no button before P-F04.3");
  assert.equal(await page.getAttribute("html", "dir"), "ltr");
});

test("AC-08.29 Hebrew, right to left", async (t) => {
  const page = await open(t, { locale: "he-IL", answer: NOT_STARTED(24 * 3_600_000) });
  await state(page, "guest.notStarted");
  assert.deepEqual(await page.$eval("html", (e) => [e.lang, e.dir]), ["he", "rtl"]);
  assert.equal(await page.innerText("h1"), "שלום Noa");
  assert.match(await page.innerText("#message"), /06\/01 12:00/);
  assert.equal(await page.$eval("#message bdi bdi", (e) => e.dir), "ltr");
});

test("AC-08.12, AC-08.25 the token is only in the body, and the headers are strict", async (t) => {
  const page = await open(t, { mayBlock: true });
  await state(page, "guest.ready");
  assert.equal(asked.length, 1);
  assert.equal(asked[0].body, JSON.stringify({ token: TOKEN }));
  assert.equal(asked[0].headers.referer, undefined);
  assert.ok(!JSON.stringify([asked[0].url, asked[0].headers, visited]).includes(TOKEN));
  assert.ok(visited.every((v) => v.referer === undefined));
  assert.equal(await (await fetch(elsewhere)).text(), "ok", "the other address does answer");
  strangers.length = 0;
  const blocked = await page.evaluate((url) =>
    new Promise((resolve) => {
      document.addEventListener("securitypolicyviolation", (e) => resolve(e.effectiveDirective), { once: true });
      fetch(url).then(() => resolve("sent"), () => {});
    }), elsewhere);
  assert.equal(blocked, "connect-src");
  assert.deepEqual(strangers, []);
});

test("AC-08.8, AC-08.20 final states show the reason and no action", async (t) => {
  for (const [name, key] of [["CANCELLED", "guest.cancelled"], ["EXPIRED", "guest.expired"], ["EXHAUSTED", "guest.exhausted"]]) {
    const page = await open(t, { answer: answer({ state: name }) });
    await state(page, key);
    assert.equal(await page.locator("button:visible").count(), 0);
    assert.ok(!(await rows(page)).join().includes("Openings"));
  }
});

test("AC-08.3, AC-08.37 W-02 says one sentence and nothing else", async (t) => {
  const wrong = await open(t, { answer: { state: "INVALID_LINK", serverTime: READY.serverTime } });
  await state(wrong, "guest.invalidLink");
  const seen = await wrong.innerText("main");
  const empty = await open(t, { fragment: "" });
  await state(empty, "guest.invalidLink");
  assert.equal(await empty.innerText("main"), seen);
  assert.equal(asked.length, 0, "without a fragment nothing is asked");
});

test("AC-08.18 Check again shows the new state, and the focus stays", async (t) => {
  const page = await open(t, { answer: answer({ state: "SUSPENDED" }) });
  await state(page, "guest.notActive");
  await page.focus("#again");
  await page.keyboard.press("Enter");
  await page.waitForFunction(() => document.activeElement?.id === "again");
  assert.equal(asked.length, 2);
  reply = READY;
  await page.keyboard.press("Enter");
  await state(page, "guest.ready");
  await page.waitForFunction(() => document.activeElement?.id === "card");
});

test("AC-08.35 an error shows 'could not check' with Try again", async (t) => {
  const page = await open(t, { answer: 503 });
  await state(page, "guest.statusUnavailable");
  assert.equal(await page.innerText("#again"), "Try again");
  assert.equal(await page.isVisible("#details"), false);
  reply = READY;
  await page.click("#again");
  await state(page, "guest.ready");
});

test("AC-08.35 after 10 seconds without an answer the page says so", async (t) => {
  const page = await open(t, { answer: null, clock: true });
  await page.waitForSelector('#card[data-state="loading"]');
  await page.clock.runFor(9_900);
  assert.equal(await page.getAttribute("#card", "data-state"), "loading");
  await page.clock.runFor(200);
  await state(page, "guest.statusUnavailable");
});

test("AC-08.35 a file of the page that does not arrive is not an endless wait", async (t) => {
  for (const broken of ["**/logic.js", "**/app.js"]) {
    const page = await open(t, { broken });
    // The browser reports a missing module at once; if it does not, the 10 seconds end the wait.
    await page.waitForSelector('#card[data-state="failed"]', { timeout: 12_000 });
    assert.equal(await page.isVisible("#progress"), false);
    assert.match(await page.innerText("#failed"), /couldn't check/);
    await page.unroute(broken);
    await page.click("#reload");
    await state(page, "guest.ready");
    assert.equal(await page.isVisible("#failed"), false);
  }
});

test("AC-08.17 OUTSIDE_HOURS shows the next time", async (t) => {
  const { nextWindowStart, nextWindowEnd } = NOT_STARTED(24 * 3_600_000);
  const page = await open(t, {
    answer: answer({ state: "OUTSIDE_HOURS", validFrom: undefined, validUntil: undefined, nextWindowStart, nextWindowEnd }),
  });
  await state(page, "guest.outsideHours");
  assert.equal(await page.innerText("#message"), "You can't enter right now. Next: Wed 06/01 12:00, until Wed 06/01 13:00");
  assert.equal(await page.innerText("#again"), "Check again");
});

test("the focus is not lost when the page checks by itself", async (t) => {
  const page = await open(t, { answer: answer({ state: "SUSPENDED" }) });
  await state(page, "guest.notActive");
  await page.focus("#again");
  await page.evaluate(() => document.dispatchEvent(new Event("visibilitychange")));
  await page.waitForFunction(() => document.activeElement?.id === "again" && !document.activeElement.hidden);
  assert.equal(asked.length, 2);
});

test("AC-08.14 the start arrives while the page is open, on a phone with a wrong clock", async (t) => {
  const page = await open(t, { answer: NOT_STARTED(60_000), clock: true });
  await state(page, "guest.notStarted");
  reply = READY;
  await page.clock.runFor(50_000);
  assert.equal(asked.length, 1);
  await page.clock.runFor(15_000);
  await state(page, "guest.ready");
  assert.equal(asked.length, 2);
});

test("FD-04.15 the page asks again when its tab is visible again, and meanwhile shows no old state", async (t) => {
  const page = await open(t);
  await state(page, "guest.ready");
  reply = null;
  await page.evaluate(() => document.dispatchEvent(new Event("visibilitychange")));
  await page.waitForSelector('#card[data-state="loading"]');
  const text = await page.innerText("main");
  assert.ok(!text.includes("Valid now") && !text.includes("Noa"), text);
});

test("FD-04.15 a hidden page asks nothing", async (t) => {
  const page = await open(t);
  await state(page, "guest.ready");
  await page.evaluate(() => {
    Object.defineProperty(document, "visibilityState", { value: "hidden", configurable: true });
    document.dispatchEvent(new Event("visibilitychange"));
  });
  // The page asks in the same step as the event, so a question would already be on the screen.
  assert.equal(await page.getAttribute("#card", "data-state"), "ready");
  assert.equal(asked.length, 1);
});

test("FD-04.15 a page that comes back from the back/forward cache asks again", async (t) => {
  const page = await open(t);
  await state(page, "guest.ready");
  assert.equal(asked.length, 1);
  reply = answer({ state: "CANCELLED" });
  await page.evaluate(() => dispatchEvent(new PageTransitionEvent("pageshow", { persisted: true })));
  await state(page, "guest.cancelled");
  assert.equal(asked.length, 2);
});

test("another link in the same tab replaces the first", async (t) => {
  const page = await open(t);
  await state(page, "guest.ready");
  reply = answer({ state: "CANCELLED", guestName: "Dan" });
  await page.evaluate(() => location.hash = "#other");
  await state(page, "guest.cancelled");
  assert.equal(asked[1].body, '{"token":"other"}');
});

test("names are text, never code", async (t) => {
  const name = '<img src=x onerror="alert(1)">';
  const page = await open(t, { answer: answer({ guestName: name }) });
  await state(page, "guest.ready");
  assert.equal(await page.innerText("h1"), `Hello ${name}`);
  assert.equal(await page.locator("img").count(), 0);
});

/** WCAG contrast of the text of [selector] on the first background behind it. */
const contrast = (page, selector) =>
  page.$eval(selector, (element) => {
    const rgb = (c) => c.match(/[\d.]+/g).map(Number);
    const light = (c) => {
      const [r, g, b] = rgb(c).map((v) => (v /= 255) <= 0.04045 ? v / 12.92 : ((v + 0.055) / 1.055) ** 2.4);
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    let back = element;
    while (rgb(getComputedStyle(back).backgroundColor)[3] === 0) back = back.parentElement;
    const [a, b] = [light(getComputedStyle(element).color), light(getComputedStyle(back).backgroundColor)].sort((x, y) => y - x);
    return (a + 0.05) / (b + 0.05);
  });

test("NFR-15 contrast, button size and a width of 320 px, in light and dark", async (t) => {
  for (const colorScheme of ["light", "dark"]) {
    for (const [name, key] of [["READY", "guest.ready"], ["SUSPENDED", "guest.notActive"], ["CANCELLED", "guest.cancelled"]]) {
      const page = await open(t, {
        colorScheme,
        viewport: { width: 320, height: 640 },
        answer: answer({ state: name, guestName: "N".repeat(60) }),
      });
      await state(page, key);
      for (const selector of [".brand", "h1", "#message", "dt", "dd", ...(name === "SUSPENDED" ? ["#again"] : [])]) {
        const value = await contrast(page, selector);
        assert.ok(value >= 4.5, `${colorScheme} ${name} ${selector}: ${value.toFixed(2)}`);
      }
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320, "no sideways scrolling");
      if (name === "SUSPENDED") {
        const box = await page.locator("#again").boundingBox();
        assert.ok(box.height >= 48 && box.width >= 48);
      }
    }
  }
});
