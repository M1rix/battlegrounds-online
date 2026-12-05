"""Actual WASM + WSS browser smoke. Local self-signed TLS only."""
from pathlib import Path
from playwright.sync_api import sync_playwright

out = Path("artifacts")
out.mkdir(exist_ok=True)
messages = []
errors = []
sockets = []
with sync_playwright() as playwright:
    browser = playwright.chromium.launch(
        args=["--ignore-certificate-errors", "--use-gl=angle",
              "--use-angle=swiftshader", "--enable-unsafe-swiftshader"]
    )
    context = browser.new_context(ignore_https_errors=True)
    page = context.new_page()
    page.on("console", lambda msg: messages.append(msg.text))
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.on("websocket", lambda ws: sockets.append(ws.url))
    try:
        response = page.goto("https://127.0.0.1:8443/?probe=1", wait_until="load", timeout=60000)
        assert response and response.ok
        assert page.evaluate("window.isSecureContext")
        assert not page.evaluate("window.crossOriginIsolated")
        page.locator("canvas").wait_for(state="visible", timeout=60000)
        for _ in range(120):
            if any("M00_PROBE_PASS" in line for line in messages):
                break
            page.wait_for_timeout(500)
        assert any("M00_PROBE_PASS" in line for line in messages), messages[-30:]
        assert "wss://127.0.0.1:8443/ws" in sockets, sockets
        assert any("M01_WEB_DATA_PASS" in line for line in messages), messages[-30:]
        assert not errors, errors
        assert not any("SCRIPT ERROR" in line or "M00_PROBE_ERROR" in line for line in messages)
        page.screenshot(path=str(out / "web-smoke.png"))
        print("M00_WEB_WSS_PASS")
    finally:
        (out / "browser.log").write_text("\n".join(messages + errors), encoding="utf-8")
        browser.close()
