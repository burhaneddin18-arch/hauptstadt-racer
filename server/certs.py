"""Automatische Erstellung lokaler HTTPS-Zertifikate für Android-Sensoren & Mikrofon."""

from __future__ import annotations

import datetime
import ipaddress
import socket
import subprocess
from pathlib import Path

CERTS_DIR = Path(__file__).resolve().parent.parent / "certs"


def get_local_ip() -> str:
    """Ermittelt die lokale WLAN-IP des PCs."""
    try:
        sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        sock.connect(("8.8.8.8", 80))
        ip = sock.getsockname()[0]
        sock.close()
        return ip
    except Exception:
        return "127.0.0.1"


def ensure_self_signed_cert(ip_address: str | None = None) -> tuple[Path, Path]:
    """Erstellt (falls nötig) cert.pem und key.pem für HTTPS im lokalen WLAN."""
    CERTS_DIR.mkdir(parents=True, exist_ok=True)
    cert_path = CERTS_DIR / "cert.pem"
    key_path = CERTS_DIR / "key.pem"
    if cert_path.exists() and key_path.exists():
        return cert_path, key_path

    host_ip = ip_address or get_local_ip()

    # Bevorzugt: cryptography (plattformunabhängig, Windows + Linux)
    try:
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        from cryptography.x509.oid import NameOID

        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        subject = issuer = x509.Name(
            [x509.NameAttribute(NameOID.COMMON_NAME, "Hauptstadt-Racer Local")]
        )
        san_list: list[x509.GeneralName] = [
            x509.DNSName("localhost"),
            x509.IPAddress(ipaddress.IPv4Address("127.0.0.1")),
        ]
        try:
            san_list.append(x509.IPAddress(ipaddress.IPv4Address(host_ip)))
        except ValueError:
            pass

        now = datetime.datetime.now(datetime.timezone.utc)
        cert = (
            x509.CertificateBuilder()
            .subject_name(subject)
            .issuer_name(issuer)
            .public_key(key.public_key())
            .serial_number(x509.random_serial_number())
            .not_valid_before(now - datetime.timedelta(days=1))
            .not_valid_after(now + datetime.timedelta(days=825))
            .add_extension(x509.SubjectAlternativeName(san_list), critical=False)
            .sign(key, hashes.SHA256())
        )
        key_path.write_bytes(
            key.private_bytes(
                encoding=serialization.Encoding.PEM,
                format=serialization.PrivateFormat.TraditionalOpenSSL,
                encryption_algorithm=serialization.NoEncryption(),
            )
        )
        cert_path.write_bytes(cert.public_bytes(serialization.Encoding.PEM))
        return cert_path, key_path
    except Exception:
        pass

    # Fallback: openssl CLI
    subprocess.run(
        [
            "openssl", "req", "-x509", "-newkey", "rsa:2048",
            "-keyout", str(key_path),
            "-out", str(cert_path),
            "-days", "365", "-nodes",
            "-subj", f"/CN={host_ip}",
        ],
        check=True,
        capture_output=True,
    )
    return cert_path, key_path
