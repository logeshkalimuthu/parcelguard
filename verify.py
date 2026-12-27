"""Release checks independent of pricing.py. A failed check exits with code 1."""

import argparse
import http.client
import json
import os
from time import perf_counter
from urllib.parse import urlsplit

# Hand-calculated expectations. The heavy-parcel edge case is active-only
# so that the lab can demonstrate a real post-promotion rollback.
CASES = [
    ("Base fare", "BLR", 500, "standard", 5310, 2),
    ("Weight boundary", "HYD", 501, "standard", 8614, 3),
    ("Express delivery", "BOM", 2000, "express", 21358, 2),
    ("Long-haul tariff", "DEL", 2500, "standard", 21594, 5),
    ("Heavy express", "DEL", 30000, "express", 170864, 3),
]


def check(url: str, phase: str, revision: str = "") -> list[dict]:
    """Check readiness, revision, tariff correctness and quote response time."""
    target = urlsplit(url)
    if (
        target.scheme != "http"
        or not target.hostname
        or phase not in ("preview", "active")
    ):
        raise ValueError("Use an internal HTTP endpoint and preview or active phase")
    client = http.client.HTTPConnection(target.hostname, target.port, timeout=2)
    results = []
    name = "Readiness"
    started = perf_counter()
    try:
        client.request("GET", "/readyz")
        response = client.getresponse()
        response.read(4096)
        if response.status != 200 or (
            revision and response.getheader("X-Parcel-Release") != revision
        ):
            raise ValueError("Unready or wrong release")

        fixtures = CASES[:-1] if phase == "preview" else CASES
        for name, destination, grams, service, expected, days in fixtures:
            body = json.dumps({"to": destination, "grams": grams, "service": service})
            started = perf_counter()
            client.request(
                "POST", "/api/quote", body, {"Content-Type": "application/json"}
            )
            response = client.getresponse()
            quote = json.loads(response.read(4096))
            elapsed = (perf_counter() - started) * 1000
            if not isinstance(quote, dict):
                raise TypeError(f"HTTP {response.status} returned an invalid quote")
            total = quote.get("totalPaise")
            actual_days = quote.get("days")
            correct = (
                response.status == 200 and total == expected and actual_days == days
            )
            detail = f"₹{expected / 100:.2f} · {days} days"
            if not correct:
                detail = f"HTTP {response.status} · expected {expected} paise / {days}d, got {total} / {actual_days}d"
            if revision and response.getheader("X-Parcel-Release") != revision:
                correct, detail = False, "Wrong release"
            if elapsed > 750:
                correct, detail = False, "Over 750 ms · " + detail
            results.append(
                {
                    "name": name,
                    "pass": correct,
                    "detail": detail,
                    "ms": round(elapsed, 3),
                }
            )
    except (OSError, http.client.HTTPException, ValueError, TypeError) as exc:
        results.append(
            {
                "name": name,
                "pass": False,
                "detail": str(exc),
                "ms": round((perf_counter() - started) * 1000, 3),
            }
        )
    finally:
        client.close()
    return results


def passed(results: list[dict]) -> bool:
    return bool(results) and all(item["pass"] for item in results)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("url")
    parser.add_argument("phase", choices=("preview", "active"))
    args = parser.parse_args()
    checks = check(args.url, args.phase, os.getenv("EXPECTED_RELEASE", ""))
    print(json.dumps(checks))
    raise SystemExit(0 if passed(checks) else 1)
