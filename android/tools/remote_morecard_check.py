#!/usr/bin/env python3
# File: android/tools/remote_morecard_check.py
# Description: Headless-Chrome check of the browser remote's More… panel (operator 2026-12-25: the settings were
#              "compressed into a tiny window that scrolls … make sure it works better … on windows"). Loads
#              android/app/src/main/assets/remote/index.html from file:// (no phone, no server, no port), shows the
#              controls as after pairing, opens the More… tab and measures it at 1366x768 and 1920x1080 (Windows
#              laptops and desktops in Edge), 1024x1366 (tablet upright, panel over the controls column) and 820x1180
#              (one-column tablet). Checks, per size:
#                - "more panel full height": wide windows, the panel runs from below the header to the window's
#                  bottom; one column, it is in the page's flow at its natural height;
#                - "more panel not an inner scroll box": the More… settings are never clipped inside a smaller box
#                  (the panel itself scrolls only when the window is shorter than its content);
#                - "more panel leaves the picture": it never lies over the picture;
#                - "more close": Close goes back to the tab shown before and the panel goes away;
#              and once: "more title EN/CS" (the tab's own words, More… / Více…), "no page errors".
#              Screenshots in --out. Exit 0 only if every check passed.
#              Usage: python3 android/tools/remote_morecard_check.py [--out /tmp/justscope-remote-morecard]
#              Needs Python Playwright and Google Chrome (channel "chrome").
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
# Created: 2026-12-25
import argparse
import os
import sys

from playwright.sync_api import sync_playwright

PAGE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "app", "src", "main", "assets", "remote", "index.html")
SIZES = [(1366, 768, "laptop"), (1366, 657, "laptop in Edge, its viewport"), (1920, 1080, "desktop"), (1024, 1366, "tablet upright"), (820, 1180, "tablet one column")]

MEASURE = """() => {
  const r = e => { const b = e.getBoundingClientRect(); return { top: b.top, bottom: b.bottom, left: b.left, right: b.right, h: b.height, w: b.width }; };
  const side = document.getElementById("moreSide"), panel = side.querySelector('.panel[data-panel="more"]');
  return { vw: innerWidth, vh: innerHeight, header: r(document.querySelector("header")), side: r(side), pic: r(document.getElementById("picbox")), main: r(document.querySelector("main")),
           display: getComputedStyle(side).display, sideScroll: side.scrollHeight, sideClient: side.clientHeight,
           panelScroll: panel.scrollHeight, panelClient: panel.clientHeight, panelOn: panel.classList.contains("on"),
           inRight: !!document.getElementById("right").querySelector('.panel[data-panel="more"]'),
           open: document.body.classList.contains("moreOpen"), title: document.getElementById("moreTitle").textContent };
}"""


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--out", default="/tmp/justscope-remote-morecard")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    results = []

    def check(name, ok, detail=""):
        results.append((name, bool(ok)))
        print(("PASS " if ok else "FAIL ") + name + (f"  ({detail})" if detail else ""), flush=True)

    errors = []
    with sync_playwright() as p:
        browser = p.chromium.launch(channel="chrome", headless=True)
        for w, h, what in SIZES:
            page = browser.new_page(viewport={"width": w, "height": h})
            page.on("pageerror", lambda e: errors.append(str(e)))
            page.goto("file://" + os.path.abspath(PAGE))
            # As after pairing (start() without its network loops), on the Colour tab, then More….
            page.evaluate("""() => { localStorage.setItem("js-tab", "colour"); document.getElementById("pair").classList.add("hidden");
                                     document.getElementById("app").classList.remove("hidden"); }""")
            page.click('#tabs button[data-v="colour"]')
            page.click('#tabs button[data-v="more"]')
            page.wait_for_timeout(200)
            m = page.evaluate(MEASURE)
            page.screenshot(path=os.path.join(a.out, f"more-{w}x{h}.png"))
            tag = f"{w}x{h} {what}"
            d = f"side {m['side']['top']:.0f}-{m['side']['bottom']:.0f} of {m['vh']}, scroll {m['sideScroll']}/{m['sideClient']}, panel {m['panelScroll']}/{m['panelClient']}"
            check(f"more panel open ({tag})", m["open"] and m["panelOn"] and m["display"] != "none" and not m["inRight"], d)
            if w > 900:
                full = m["side"]["top"] <= m["header"]["bottom"] + 16 and m["side"]["bottom"] >= m["vh"] - 16
                check(f"more panel full height ({tag})", full, d)
                # The panel scrolls only if the window is shorter than its content; its settings are never in a smaller box.
                check(f"more panel not an inner scroll box ({tag})",
                      m["panelScroll"] <= m["panelClient"] + 1 and (m["sideScroll"] <= m["sideClient"] + 1 or m["side"]["h"] >= m["main"]["h"] - 24 - 1), d)
                check(f"more panel leaves the picture ({tag})", m["pic"]["right"] <= m["side"]["left"] + 1,
                      f"picture right {m['pic']['right']:.0f}, panel left {m['side']['left']:.0f}")
            else:
                # One column: in the page's flow, at its natural height (the page scrolls, not a box).
                check(f"more panel full height ({tag})", m["sideScroll"] <= m["sideClient"] + 1 and m["side"]["top"] >= m["pic"]["bottom"] - 1, d)
                check(f"more panel not an inner scroll box ({tag})", m["panelScroll"] <= m["panelClient"] + 1, d)
                check(f"more panel leaves the picture ({tag})", m["side"]["top"] >= m["pic"]["bottom"] - 1)
            page.click("#moreClose")
            page.wait_for_timeout(100)
            back = page.evaluate("""() => ({ open: document.body.classList.contains("moreOpen"),
                                     colour: document.querySelector('.panel[data-panel="colour"]').classList.contains("on") })""")
            check(f"more close ({tag})", not back["open"] and back["colour"], str(back))
            if (w, h) == (1366, 768):
                check("more title EN", m["title"] == "More…", m["title"])
                page.evaluate("""() => { lang = "cs"; applyTexts(); }""")
                page.click('#tabs button[data-v="more"]')
                title = page.evaluate('() => document.getElementById("moreTitle").textContent')
                close = page.evaluate('() => document.getElementById("moreClose").textContent')
                check("more title CS", title == "Více…" and close == "Zavřít", f"{title} / {close}")
                page.screenshot(path=os.path.join(a.out, f"more-{w}x{h}-cs.png"))
            page.close()
        browser.close()
    check("no page errors", not errors, "; ".join(errors[:3]))
    failed = [n for n, ok in results if not ok]
    print(f"\n{len(results) - len(failed)}/{len(results)} checks passed; screenshots in {a.out}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
