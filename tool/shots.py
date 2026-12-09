"""Render every route of the Flutter web build to a PNG (390x844 @2x).

usage: python tool/shots.py <build/web> <out-dir>
Routes come from tool/shots_routes.txt  (name|/path?query)
"""
import functools
import http.server
import pathlib
import sys
import threading

from playwright.sync_api import sync_playwright

web, out = sys.argv[1], pathlib.Path(sys.argv[2])
out.mkdir(parents=True, exist_ok=True)
routes = [
    line.split("|", 1)
    for line in pathlib.Path("tool/shots_routes.txt").read_text(encoding="utf-8").splitlines()
    if line.strip() and not line.startswith("#")
]

handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=web)
server = http.server.ThreadingHTTPServer(("127.0.0.1", 8765), handler)
threading.Thread(target=server.serve_forever, daemon=True).start()

with sync_playwright() as p:
    browser = p.chromium.launch(
        args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"]
    )
    for name, path in routes:
        ctx = browser.new_context(
            viewport={"width": 390, "height": 844}, device_scale_factor=2, locale="tr-TR"
        )
        page = ctx.new_page()
        logs: list[str] = []
        page.on("console", lambda m, logs=logs: logs.append(f"{m.type}: {m.text}"))
        page.on("pageerror", lambda e, logs=logs: logs.append(f"pageerror: {e}"))
        page.goto(f"http://127.0.0.1:8765/#{path}")
        page.wait_for_selector("flutter-view, flt-glass-pane", state="attached", timeout=90000)
        page.wait_for_timeout(4500)
        page.screenshot(path=str(out / f"{name}.png"))
        (out / f"{name}.log").write_text("\n".join(logs), encoding="utf-8")
        ctx.close()
        print("shot", name, path, f"({len(logs)} console lines)")
    browser.close()
server.shutdown()
