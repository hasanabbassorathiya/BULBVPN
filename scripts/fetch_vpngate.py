#!/usr/bin/env python3
"""Download the public VPN Gate CSV and write data/vpngate.json.

VPN Gate publishes this file for third-party clients:
https://www.vpngate.net/api/iphone/
The HostName column is a short label (public-vpn-160, vpn918840683). The
reachable DNS name is that label plus .opengw.net.
"""

from __future__ import annotations

import argparse
import csv
import json
import sys
import urllib.request
from pathlib import Path

SOURCE = "https://www.vpngate.net/api/iphone/"
# Each call returns a random ~100-server sample of the pool, so one fetch sees
# a thin slice. Union a few calls so a device that cannot reach VPN Gate itself
# still gets a catalog wide enough to contain relays its carrier allows.
# Each sample is a random slice of the whole public pool, so the union of a
# dozen calls covers a wide part of it. Before 2026-12 the build took five
# samples (106 rows) and one country often had a single relay; the pool has
# thousands of hosts and a phone needs enough of them to survive a carrier that
# blocks one region. The cap keeps the bundled asset small.
SAMPLES = 12
MAX_ROWS = 400
# Relays that carried verified sessions on Iranian carriers. The public API
# returns one cached sample, so a proven address can drop out of the list while
# it still answers. Each one is kept from the previous file and measured again
# with the rest of the roster.
PINNED = ("219.100.37.105", "219.100.37.187")
OUT = Path(__file__).resolve().parents[1] / "data" / "vpngate.json"
FIELDS = (
    "#HostName",
    "IP",
    "Score",
    "Ping",
    "Speed",
    "CountryLong",
    "CountryShort",
    "NumVpnSessions",
    "Uptime",
    "TotalUsers",
    "TotalTraffic",
    "LogType",
    "Operator",
    "Message",
    "OpenVPN_ConfigData_Base64",
)


def fqdn(host: str) -> str:
    host = host.strip()
    if not host or "." in host:
        return host
    return f"{host}.opengw.net"


def fetch_csv() -> str:
    request = urllib.request.Request(
        SOURCE,
        headers={"User-Agent": "BULBVPN-server-refresh"},
    )
    with urllib.request.urlopen(request, timeout=60) as response:
        return response.read().decode("utf-8", "replace")


def parse(body: str) -> list[dict[str, str]]:
    header = None
    rows: list[dict[str, str]] = []
    for line in body.splitlines():
        stripped = line.strip()
        if not stripped or stripped.startswith("*"):
            continue
        if stripped.startswith("#") and "OpenVPN_ConfigData_Base64" in stripped:
            header = stripped.lstrip("#")
            continue
        if header is None or stripped.startswith("#"):
            continue
        values = next(csv.reader([stripped]))
        names = next(csv.reader([header]))
        if len(values) < len(names):
            continue
        row = {name: values[i].strip() for i, name in enumerate(names)}
        config = row.get("OpenVPN_ConfigData_Base64", "")
        ip = row.get("IP", "")
        if not config or not ip:
            continue
        row["#HostName"] = fqdn(row.get("HostName", "") or row.get("#HostName", ""))
        rows.append({key: row.get(key, "") for key in FIELDS})
    by_ip: dict[str, dict[str, str]] = {}
    for row in rows:
        by_ip.setdefault(row["IP"], row)
    rows = list(by_ip.values())
    rows.sort(key=lambda row: int(row["Score"] or "0"), reverse=True)
    return rows


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--samples", type=int, default=SAMPLES)
    parser.add_argument("--max-rows", type=int, default=MAX_ROWS)
    args = parser.parse_args()

    rows: list[dict[str, str]] = []
    seen: set[str] = set()
    for _ in range(max(1, args.samples)):
        if len(rows) >= args.max_rows:
            break
        try:
            batch = parse(fetch_csv())
        except Exception as error:  # keep whatever earlier samples returned
            print(f"sample failed: {error}", file=sys.stderr)
            continue
        for row in batch:
            if row["IP"] in seen:
                continue
            if len(rows) >= args.max_rows:
                break
            seen.add(row["IP"])
            rows.append(row)
    if PINNED and OUT.exists():
        try:
            stored = {
                str(row.get("IP") or "").strip(): row
                for row in json.loads(OUT.read_text(encoding="utf-8"))
                if isinstance(row, dict)
            }
        except ValueError:
            stored = {}
        for ip in PINNED:
            if ip in seen or ip not in stored:
                continue
            seen.add(ip)
            rows.append(stored[ip])
            print(f"kept proven relay {ip} from the previous list", file=sys.stderr)
    rows.sort(key=lambda row: int(row.get("Score") or "0"), reverse=True)
    if len(rows) < 10:
        print(f"refusing to publish a short list ({len(rows)} rows)", file=sys.stderr)
        return 1
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(rows, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    countries = {row["CountryLong"] for row in rows}
    print(f"wrote {len(rows)} servers across {len(countries)} countries to {OUT}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
