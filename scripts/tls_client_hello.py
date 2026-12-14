"""Record the TLS ClientHello of each client that connects (#21).

The export compliance record of the iOS app
(docs/mobile-export-compliance.md) uses it to show which TLS library a
client uses. A TLS library sends its own list of cipher suites and
extensions, so the list tells the library of the app from the library of
the operating system.

    python scripts/tls_client_hello.py <port> <output.jsonl>

It listens on 127.0.0.1 only. For each connection it reads the first TLS
record, writes one JSON line, and closes the connection. It sends
nothing, it has no certificate and no key, and no handshake completes. It
stops on Control-C.
"""

from __future__ import annotations

import hashlib
import json
import socket
import sys
import time

# GREASE values (RFC 8701): a client sends random ones, so the comparison
# replaces each with one name.
GREASE = {(n << 8) | n for n in range(0x0A, 0x100, 0x10)}


def name(value: int) -> str:
    return "GREASE" if value in GREASE else f"{value:04x}"


def read_exact(conn: socket.socket, size: int) -> bytes:
    data = b""
    while len(data) < size:
        part = conn.recv(size - len(data))
        if not part:
            raise ValueError("the client closed the connection")
        data += part
    return data


def u16(data: bytes, at: int) -> int:
    return int.from_bytes(data[at : at + 2], "big")


def u16_list(data: bytes) -> list[int]:
    return [u16(data, i) for i in range(0, len(data) - 1, 2)]


def parse(hello: bytes) -> dict:
    """The fields of a ClientHello handshake message (RFC 8446, 4.1.2)."""
    if hello[0] != 1:
        raise ValueError("not a ClientHello")
    at = 4
    version = u16(hello, at)
    at += 2 + 32
    at += 1 + hello[at]
    size = u16(hello, at)
    suites = u16_list(hello[at + 2 : at + 2 + size])
    at += 2 + size
    at += 1 + hello[at]
    extensions: list[int] = []
    fields: dict[str, object] = {}
    if at < len(hello):
        end = at + 2 + u16(hello, at)
        at += 2
        while at + 4 <= end:
            kind, length = u16(hello, at), u16(hello, at + 2)
            body = hello[at + 4 : at + 4 + length]
            at += 4 + length
            extensions.append(kind)
            if kind == 0x000A:
                fields["groups"] = [name(v) for v in u16_list(body[2:])]
            elif kind == 0x000D:
                fields["signature_algorithms"] = [f"{v:04x}" for v in u16_list(body[2:])]
            elif kind == 0x002B:
                fields["versions"] = [name(v) for v in u16_list(body[1:])]
            elif kind == 0x0010:
                protocols, i = [], 2
                while i < len(body):
                    protocols.append(body[i + 1 : i + 1 + body[i]].decode("ascii", "replace"))
                    i += 1 + body[i]
                fields["alpn"] = protocols
            elif kind == 0x0000:
                fields["server_name"] = True
    record = {
        "legacy_version": f"{version:04x}",
        "cipher_suites": [name(v) for v in suites],
        "extensions": [name(v) for v in extensions],
        **fields,
    }
    shape = json.dumps(record, sort_keys=True).encode()
    record["shape"] = hashlib.sha256(shape).hexdigest()[:12]
    return record


def main() -> int:
    port, output = int(sys.argv[1]), sys.argv[2]
    server = socket.create_server(("127.0.0.1", port))
    print(f"listening on 127.0.0.1:{port}", flush=True)
    while True:
        conn, _ = server.accept()
        with conn:
            conn.settimeout(5)
            try:
                header = read_exact(conn, 5)
                if header[0] != 22:
                    raise ValueError(f"not a TLS handshake record (type {header[0]})")
                record = parse(read_exact(conn, u16(header, 3)))
            except (ValueError, OSError, IndexError) as error:
                record = {"error": str(error)}
        record["at"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
        with open(output, "a", encoding="utf-8") as file:
            file.write(json.dumps(record, sort_keys=True) + "\n")
        print(json.dumps(record, sort_keys=True), flush=True)


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
