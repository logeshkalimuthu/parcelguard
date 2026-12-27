"""Generate the public site using the same Python code as the API."""

import json
from pathlib import Path
from shutil import copyfile

from pricing import ROUTES, SERVICES, price


def rate_table():
    # Each 500 g band has one price. A 30 kg parcel occupies band 60.
    return {
        city: {
            service: [price(city, grams, service) for grams in range(500, 30001, 500)]
            for service in SERVICES
        }
        for city in ROUTES
    }


def build(output: Path):
    output.mkdir(exist_ok=True)
    for filename in ("app.js", "box.svg", "style.css"):
        copyfile(Path("web") / filename, output / filename)
    html = Path("web/index.html").read_text(encoding="utf-8")
    (output / "index.html").write_text(
        html.replace("<body>", '<body data-demo="python">'), encoding="utf-8"
    )
    (output / "rates.json").write_text(
        json.dumps(rate_table(), separators=(",", ":")), encoding="utf-8"
    )


if __name__ == "__main__":
    build(Path("dist"))
