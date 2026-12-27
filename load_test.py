"""Bounded, concurrent HTTP load test. Each response must contain the correct price."""

import argparse
import http.client
import json
import time
from concurrent.futures import ThreadPoolExecutor
from urllib.parse import urlsplit


def run(url: str, workers: int, duration: int):
    target = urlsplit(url)
    if target.scheme != "http" or not target.hostname:
        raise ValueError("Use an HTTP URL")
    body = json.dumps({"to": "BLR", "grams": 500, "service": "standard"})
    start = time.perf_counter()

    def worker():
        client = http.client.HTTPConnection(target.hostname, target.port, timeout=3)
        times, failures = [], 0
        try:
            while time.perf_counter() - start < duration:
                before = time.perf_counter()
                try:
                    client.request(
                        "POST", "/api/quote", body, {"Content-Type": "application/json"}
                    )
                    response = client.getresponse()
                    data = json.loads(response.read(4096))
                    if (
                        response.status != 200
                        or not isinstance(data, dict)
                        or data.get("totalPaise") != 5310
                    ):
                        failures += 1
                except (OSError, http.client.HTTPException, ValueError):
                    client.close()
                    failures += 1
                times.append((time.perf_counter() - before) * 1000)
        finally:
            client.close()
        return times, failures

    with ThreadPoolExecutor(max_workers=workers) as pool:
        results = [pool.submit(worker) for _ in range(workers)]
    elapsed = time.perf_counter() - start
    times = sorted(t for future in results for t in future.result()[0])
    failures = sum(future.result()[1] for future in results)
    n = len(times)
    if not n:
        raise RuntimeError("No requests completed")
    print(
        f"requests={n} failed={failures} rate={n / elapsed:.1f}/s "
        f"p95={times[int(0.95 * (n - 1))]:.3f}ms p99={times[int(0.99 * (n - 1))]:.3f}ms"
    )
    return failures


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--url", default="http://127.0.0.1:8080")
    parser.add_argument("--workers", default=4, type=int)
    parser.add_argument("--duration", default=8, type=int)
    args = parser.parse_args()
    if not 1 <= args.workers <= 32 or not 1 <= args.duration <= 180:
        parser.error("Use 1–32 workers and 1–180 seconds")
    raise SystemExit(1 if run(args.url, args.workers, args.duration) else 0)
