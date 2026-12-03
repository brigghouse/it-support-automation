"""Redaction of personal data and secrets from logs before they leave a user's machine.

Design choices:

* Pseudonymise instead of blanking. The same email or IP always becomes the
  same placeholder (``<EMAIL-1>``, ``<IPV4-PRIVATE-2>``) inside one bundle, so
  an engineer can still follow "the same address failed three times" without
  seeing the address.
* Keep the information a support engineer needs: loopback addresses are left
  alone, and an IPv4 address is labelled PRIVATE or PUBLIC.
* Secrets are removed outright (no pseudonym): tokens, passwords in
  ``key=value`` pairs, credentials in URLs and well-known API key formats.

The patterns are deliberately conservative. Redaction lowers risk; it does not
make a log safe to publish. See SECURITY.md.
"""

from __future__ import annotations

import ipaddress
import re
from collections import Counter
from dataclasses import dataclass, field

SECRET = "<REDACTED>"

# Order matters: secrets first, so an email inside a token is not half-replaced.
_JWT = re.compile(r"\beyJ[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]{5,}\.[A-Za-z0-9_-]*")
_BEARER = re.compile(r"(?i)\b(bearer|basic)(\s+)[A-Za-z0-9\-._~+/]{8,}=*")
_KEY_VALUE = re.compile(
    r"""(?ix)
    \b(password|passwd|pwd|secret|client[_-]?secret|token|access[_-]?token|refresh[_-]?token
       |api[_-]?key|apikey|access[_-]?key|private[_-]?key|sig|authorization)
    (["']?\s*[=:]\s*)
    (["']?)([^\s"'&;,]+)
    """
)
_URL_CREDENTIALS = re.compile(r"(?i)\b([a-z][a-z0-9+.-]*://)[^/\s:@]+:[^/\s@]+@")
_KNOWN_KEYS = re.compile(
    r"\b("
    r"AKIA[0-9A-Z]{16}"                      # AWS access key ID
    r"|gh[pousr]_[A-Za-z0-9]{36,}"           # GitHub tokens
    r"|github_pat_[A-Za-z0-9_]{40,}"         # GitHub fine-grained PAT
    r"|xox[abposr]-[A-Za-z0-9-]{10,}"        # Slack tokens
    r"|sk-[A-Za-z0-9]{32,}"                  # generic "sk-" API keys
    r")\b"
)
_EMAIL = re.compile(r"(?i)\b[a-z0-9._%+-]+@[a-z0-9.-]+\.[a-z]{2,}\b")
_IPV4 = re.compile(r"(?<![\d.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![\d.])")
_IPV6_CANDIDATE = re.compile(r"(?i)(?<![0-9a-f:])(?:[0-9a-f]{0,4}:){2,7}[0-9a-f]{0,4}(?![0-9a-f:])")
# "Private" here means addresses a support engineer would expect inside a
# LAN or VPN: RFC 1918, carrier-grade NAT and link-local. Python's
# is_private also covers documentation ranges, which would mislabel them.
_PRIVATE_V4 = tuple(ipaddress.IPv4Network(n) for n in (
    "10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16", "100.64.0.0/10", "169.254.0.0/16",
))
_MAC = re.compile(r"(?i)\b(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\b")


@dataclass
class Redactor:
    """Stateful redactor: placeholders stay consistent across every file in one bundle."""

    keep_private_ips: bool = False
    counts: Counter = field(default_factory=Counter)
    _maps: dict = field(default_factory=dict)

    def _pseudonym(self, category: str, value: str) -> str:
        table = self._maps.setdefault(category, {})
        key = value.lower()
        if key not in table:
            table[key] = f"<{category}-{len(table) + 1}>"
        self.counts[category] += 1
        return table[key]

    def _secret(self, category: str) -> str:
        self.counts[category] += 1
        return SECRET

    def _ipv4(self, match: re.Match) -> str:
        text = match.group(0)
        addr = ipaddress.IPv4Address(text)
        if addr.is_loopback or addr.is_unspecified:
            return text
        if any(addr in net for net in _PRIVATE_V4):
            if self.keep_private_ips:
                return text
            return self._pseudonym("IPV4-PRIVATE", text)
        return self._pseudonym("IPV4-PUBLIC", text)

    def _ipv6(self, match: re.Match) -> str:
        text = match.group(0)
        try:
            addr = ipaddress.IPv6Address(text)
        except ValueError:
            return text  # times like 12:30:45, or other colon-separated text
        if addr.is_loopback or addr.is_unspecified:
            return text
        return self._pseudonym("IPV6", text)

    def redact(self, text: str) -> str:
        text = _JWT.sub(lambda m: self._secret("TOKEN"), text)
        text = _BEARER.sub(lambda m: f"{m.group(1)}{m.group(2)}{self._secret('TOKEN')}", text)
        text = _KNOWN_KEYS.sub(lambda m: self._secret("API-KEY"), text)
        text = _URL_CREDENTIALS.sub(lambda m: f"{m.group(1)}{self._secret('URL-CREDENTIAL')}@", text)
        text = _KEY_VALUE.sub(lambda m: f"{m.group(1)}{m.group(2)}{m.group(3)}{self._secret('SECRET-VALUE')}", text)
        text = _EMAIL.sub(lambda m: self._pseudonym("EMAIL", m.group(0)), text)
        text = _MAC.sub(lambda m: self._pseudonym("MAC", m.group(0)), text)
        text = _IPV4.sub(self._ipv4, text)
        text = _IPV6_CANDIDATE.sub(self._ipv6, text)
        return text

    def summary(self) -> dict:
        return dict(sorted(self.counts.items()))


def redact_text(text: str, keep_private_ips: bool = False) -> str:
    """One-off redaction with a fresh pseudonym table."""
    return Redactor(keep_private_ips=keep_private_ips).redact(text)
