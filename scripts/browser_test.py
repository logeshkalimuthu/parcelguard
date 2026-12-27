"""Check the shipping desk, public calculator or live Grafana dashboard in Chrome."""

import argparse
import json
import os
from pathlib import Path

from playwright.sync_api import sync_playwright

IMAGES = Path(__file__).resolve().parents[1] / "docs" / "images"
DESKTOP = {"width": 1360, "height": 900}
URLS = {
    "local": "http://127.0.0.1:8080/",
    "public": "https://logeshkalimuthu.github.io/parcelguard/",
    "grafana": "http://127.0.0.1:3030/d/parcelguard/shipping?from=now-5m&to=now&kiosk",
}


def screenshot(page, filename):
    page.screenshot(path=IMAGES / filename, full_page=True)


def check_calculator(page, public):
    page.get_by_text("₹148.68", exact=True).wait_for()
    if public:
        assert page.locator("body").get_attribute("data-demo") == "python"
        rates = page.request.get(URLS["public"] + "rates.json").json()
        local = Path("dist/rates.json").read_text(encoding="utf-8")
        assert rates == json.loads(local), "Hosted rates differ from the Python build"
    else:
        assert (
            page.request.get(URLS["local"] + "api/info").json()["runtime"] == "python"
        )
    screenshot(page, "demo.png" if public else "desk.png")
    page.select_option("#to", "DEL")
    page.fill("#weight", "30")
    page.check("input[value=express]")
    page.click("button[type=submit]")
    page.get_by_text("₹1,708.64", exact=True).wait_for()
    page.set_viewport_size({"width": 375, "height": 812})
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    if public:
        return
    page.click("#tab")
    page.click("#run")
    page.get_by_text("Rolled back", exact=True).wait_for()
    assert page.evaluate("document.documentElement.scrollWidth <= innerWidth")
    page.set_viewport_size(DESKTOP)
    screenshot(page, "rollback.png")
    page.select_option("#scenario", "clean")
    page.click("#run")
    page.get_by_text("Promoted", exact=True).wait_for()


def check_dashboard(page):
    page.set_viewport_size({"width": 1360, "height": 965})
    page.get_by_text("Valid quotes", exact=True).wait_for()
    page.wait_for_function(
        r"() => /Valid quotes\s+[0-9]/.test(document.body.innerText)"
    )
    page.get_by_text("Python threads per instance", exact=True).wait_for()
    screenshot(page, "grafana.png")
    print(page.locator("body").inner_text()[-500:])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=URLS, nargs="?", default="local")
    target = parser.parse_args().target
    IMAGES.mkdir(exist_ok=True, parents=True)
    with sync_playwright() as playwright:
        browser = playwright.chromium.launch(
            channel=os.getenv("BROWSER_CHANNEL", "chrome")
        )
        try:
            page = browser.new_page(viewport=DESKTOP)
            errors = []
            page.on("pageerror", lambda error: errors.append(str(error)))
            page.goto(URLS[target])
            if target == "grafana":
                check_dashboard(page)
            else:
                check_calculator(page, target == "public")
            assert not errors, errors
            print("Browser checks passed", URLS[target])
        finally:
            browser.close()


if __name__ == "__main__":
    main()
