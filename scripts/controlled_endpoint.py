#!/usr/bin/env python3
"""Controlled HTTPS endpoint for VPN data-plane verification.

Serves a fixed 128 KB payload with a known SHA-256 digest.
No redirects, exact Content-Length, predictable headers.

Usage:
    python3 scripts/controlled_endpoint.py [port]

Default port: 8443
Payload: "BULBVPN_CONTROLLED_PAYLOAD_128KB_" + "A" * 131040 (128 KB total)
SHA-256: 59dc55128154aba06751310ae192da426f0e54de569aaf8d98405270450e941c
"""
import hashlib
import http.server
import ssl
import sys
import os

PAYLOAD_PREFIX = b"BULBVPN_CONTROLLED_PAYLOAD_128KB_"
PAYLOAD_SIZE = 128 * 1024  # 128 KB
PAYLOAD = PAYLOAD_PREFIX + b"A" * (PAYLOAD_SIZE - len(PAYLOAD_PREFIX))
DIGEST = hashlib.sha256(PAYLOAD).hexdigest()

PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8443
CERT_DIR = os.path.dirname(os.path.abspath(__file__))


class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/probe":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Type", "application/octet-stream")
        self.send_header("Content-Length", str(len(PAYLOAD)))
        self.send_header("X-Payload-Digest", DIGEST)
        self.send_header("X-Payload-Size", str(len(PAYLOAD)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(PAYLOAD)

    def log_message(self, fmt, *args):
        print(f"[controlled] {self.address_string()} - {fmt % args}")


# Generate self-signed cert if not present
cert_path = os.path.join(CERT_DIR, "controlled_cert.pem")
key_path = os.path.join(CERT_DIR, "controlled_key.pem")

if not (os.path.exists(cert_path) and os.path.exists(key_path)):
    print("Generating self-signed certificate...")
    os.system(
        f"openssl req -x509 -newkey rsa:2048 -keyout {key_path} "
        f"-out {cert_path} -days 365 -nodes "
        f"-subj '/CN=bulbvpn-controlled' 2>/dev/null"
    )

context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert_path, key_path)

httpd = http.server.HTTPServer(("0.0.0.0", PORT), Handler)
httpd.socket = context.wrap_socket(httpd.socket, server_side=True)

print(f"Controlled endpoint listening on https://0.0.0.0:{PORT}/probe")
print(f"Payload size: {len(PAYLOAD)} bytes")
print(f"SHA-256: {DIGEST}")
print(f"X-Payload-Digest: {DIGEST}")

httpd.serve_forever()
