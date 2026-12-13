#!/usr/bin/env python3
"""Probe bundled VPN Gate relays with the handshake SoftEther needs.

The app dials a VPN Gate relay by opening TLS to `ip:443` with the relay's
`.opengw.net` name as SNI. This script performs that same handshake and
records what happened, so a relay that cannot complete it is published as
bad instead of spending a connect attempt.

A TCP connect alone is not evidence: a carrier can accept the SYN and drop
the handshake, and a volunteer host can vanish while its CSV row stays in the
list. The published file is keyed by IP and carries measurements only.

Usage:
  python3 scripts/probe_vpngate.py --catalog data/vpngate.json \
      --out data/vpngate_health.json
"""

from __future__ import annotations

import argparse
import json
import socket
import ssl
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timezone
from pathlib import Path

SCHEMA = 1
PRIMARY_PORT = 443
ALTERNATE_PORTS = (992, 1194)
MAX_MS = 120000


def sni_for(row: dict) -> str:
    host = str(row.get("#HostName") or row.get("HostName") or "").strip()
    if not host:
        return ""
    return host if "." in host else f"{host}.opengw.net"


def handshake(ip: str, sni: str, port: int, timeout: float) -> tuple[bool, int, str]:
    context = ssl.create_default_context()
    # VPN Gate relays serve self-signed certificates. The probe proves the
    # relay answers and speaks TLS; it does not vouch for the certificate.
    context.check_hostname = False
    context.verify_mode = ssl.CERT_NONE
    sock: socket.socket | None = None
    started = time.time()
    try:
        sock = socket.create_connection((ip, port), timeout=timeout)
        wrapped = context.wrap_socket(sock, server_hostname=sni or None)
        wrapped.close()
        return True, int((time.time() - started) * 1000), ""
    except Exception as error:  # a broken entry must not stop the round
        return False, 0, f"{port}:{type(error).__name__}"
    finally:
        try:
            if sock is not None:
                sock.close()
        except OSError:
            pass


def probe(row: dict, timeout: float) -> dict:
    """Handshake the relay and report the fastest of two samples.

    One sample on a volunteer host can spend a second in a cold start that the
    next dial never pays, so a single number misranks a fast relay. The file
    keeps the faster handshake and the spread between the two, which is what
    the app needs to tell a stable relay from a lucky one.
    """
    ip = str(row.get("IP") or "").strip()
    sni = sni_for(row)
    errors: list[str] = []
    for port in (PRIMARY_PORT, *ALTERNATE_PORTS):
        ok, ms, error = handshake(ip, sni, port, timeout)
        if not ok:
            errors.append(error)
            continue
        second_ok, second_ms, _ = handshake(ip, sni, port, timeout)
        samples = [ms, second_ms] if second_ok else [ms]
        return {
            "ip": ip,
            "ok": True,
            "ms": min(samples),
            "jitter_ms": max(samples) - min(samples),
            "port": port,
            "error": "",
        }
    return {
        "ip": ip,
        "ok": False,
        "ms": 0,
        "jitter_ms": 0,
        "port": 0,
        "error": ",".join(errors)[:140],
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "--catalog",
        default="data/vpngate.json",
        help="bundled VPN Gate catalog to probe",
    )
    parser.add_argument(
        "--out",
        default="data/vpngate_health.json",
        help="where to write the measurements",
    )
    parser.add_argument("--timeout", type=float, default=4.0)
    parser.add_argument("--workers", type=int, default=40)
    parser.add_argument(
        "--only",
        default="",
        help="comma-separated IPs, for local testing",
    )
    args = parser.parse_args()

    path = Path(args.catalog)
    rows = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(rows, list):
        print("catalog is not a list of rows", file=sys.stderr)
        return 1
    rows = [row for row in rows if isinstance(row, dict) and str(row.get("IP") or "").strip()]
    only = {part.strip() for part in args.only.split(",") if part.strip()}
    if only:
        rows = [row for row in rows if str(row["IP"]).strip() in only]
    # One measurement per address: the CSV can repeat a host.
    seen: set[str] = set()
    unique: list[dict] = []
    for row in rows:
        ip = str(row["IP"]).strip()
        if ip in seen:
            continue
        seen.add(ip)
        unique.append(row)
    if not unique:
        print("no relays to probe", file=sys.stderr)
        return 1

    with ThreadPoolExecutor(max_workers=max(1, args.workers)) as pool:
        probes = list(pool.map(lambda row: probe(row, args.timeout), unique))

    for result in probes:
        state = "ok" if result["ok"] else "bad"
        print(
            f"{result['ip']:18} {state:3} {result['port']:>4} "
            f"{result['ms']:>6}ms {result['error']}",
            file=sys.stderr,
        )

    healthy = sum(1 for result in probes if result["ok"])
    payload = {
        "schema": SCHEMA,
        "generated_at": datetime.now(timezone.utc).isoformat(),
        "catalog_modified_at": datetime.fromtimestamp(
            path.stat().st_mtime, timezone.utc
        ).isoformat(),
        "healthy": healthy,
        "total": len(probes),
        "probes": probes,
    }
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    print(f"wrote {healthy}/{len(probes)} healthy to {out}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
