"""Render the README cover + section banners from brand.html (Playwright, 2x). Run: python3 docs/render.py"""
from pathlib import Path
from urllib.parse import urlencode
from playwright.sync_api import sync_playwright
HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "images"; (OUT / "banners").mkdir(parents=True, exist_ok=True)
BANNERS = [
    ("what",   "01", "What It Does",              "An AI on-call agent that investigates real AWS alarms",            "triaged",       "coral"),
    ("live",   "02", "See It Live",               "Screenshots from the recorded take, from an empty n8n",            "observed",      "sand"),
    ("arch",   "03", "How It Works",              "Alarm to SQS, Nova Pro investigates, a human approves",            "3 tools",       "mint"),
    ("start",  "04", "Getting Started",           "Create the stack, import two workflows, break the server",         "about 20 min",  "steel"),
    ("prod",   "05", "Production Choices",        "Why each node is there, and what I tested",                        "verified",      "coral"),
    ("iam",    "06", "Least Privilege IAM",       "A read-only user, and a role that can reboot one tag",             "contained",     "mint"),
    ("debug",  "07", "Troubleshooting",           "The real errors I hit while building this, and the fix",           "resolved",      "sand"),
    ("faq",    "08", "FAQ",                       "Slack, costs, other alarms and other actions",                     "answered",      "steel"),
    ("series", "09", "Video, Article and Series", "Watch the build, read the write up, follow the n8n on AWS series", "on call",       "coral"),
]
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page(viewport={"width": 1280, "height": 640}, device_scale_factor=2)
    pg.goto(f"file://{HERE}/brand.html?w=cover"); pg.wait_for_timeout(700)
    pg.locator("#cover").screenshot(path=str(OUT / "cover.png"), omit_background=True)
    pg.set_viewport_size({"width": 1280, "height": 150})
    for slug, n, t, s, g, c in BANNERS:
        pg.goto(f"file://{HERE}/brand.html?" + urlencode({"w": "banner", "n": n, "t": t, "s": s, "g": g, "c": c})); pg.wait_for_timeout(300)
        pg.locator("#banner").screenshot(path=str(OUT / "banners" / f"{n}-{slug}.png"), omit_background=True)
    b.close()
print("rendered", OUT)
