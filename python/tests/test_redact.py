import pytest

from supportdiag.redact import SECRET, Redactor, redact_text


def test_email_is_pseudonymised_consistently():
    r = Redactor()
    out = r.redact("Login failed for maria.lopez@contoso.co.uk; retry by Maria.Lopez@Contoso.co.uk; cc tom@contoso.co.uk")
    assert "contoso.co.uk" not in out
    assert out.count("<EMAIL-1>") == 2, "same address in different case is one person"
    assert "<EMAIL-2>" in out
    assert r.summary()["EMAIL"] == 3


def test_private_and_public_ipv4_are_labelled():
    out = redact_text("client 192.168.1.47 -> 20.190.159.2 via 10.20.4.1, again 192.168.1.47")
    assert "192.168" not in out and "20.190" not in out
    assert out.count("<IPV4-PRIVATE-1>") == 2
    assert "<IPV4-PUBLIC-1>" in out
    assert "<IPV4-PRIVATE-2>" in out


def test_loopback_and_unspecified_are_kept():
    assert redact_text("listening on 127.0.0.1:8080 and 0.0.0.0 and ::1") == "listening on 127.0.0.1:8080 and 0.0.0.0 and ::1"


def test_keep_private_ips_option():
    out = redact_text("gw 192.168.0.1 dns 8.8.8.8", keep_private_ips=True)
    assert "192.168.0.1" in out
    assert "8.8.8.8" not in out


@pytest.mark.parametrize("text", [
    "Windows build 10.0.26100.2314",
    "version 3.12.1",
    "at 08:12:45 the job ran",
    "ratio 1.5.2",
    "error code 0x80070005",
])
def test_things_that_look_like_addresses_are_left_alone(text):
    assert redact_text(text) == text


def test_ipv6_is_redacted_but_times_are_not():
    out = redact_text("addr 2001:db8:85a3::8a2e:370:7334 at 12:30:45")
    assert "2001:db8" not in out
    assert "<IPV6-1>" in out
    assert "12:30:45" in out


def test_mac_address_is_pseudonymised():
    out = redact_text("wlan0 ether a4:83:e7:12:34:56 brd ff:ff:ff:ff:ff:ff")
    assert "a4:83:e7" not in out
    assert "<MAC-1>" in out and "<MAC-2>" in out


def test_jwt_and_bearer_tokens_are_removed():
    jwt = "eyJhbGciOiJSUzI1NiJ9.eyJzdWIiOiJtYXJpYSJ9.c2lnbmF0dXJlLXZhbHVl"
    out = redact_text(f"Authorization: Bearer abcdef1234567890ABCDEF and id_token={jwt}")
    assert "abcdef1234567890" not in out
    assert jwt not in out
    assert "eyJ" not in out
    assert SECRET in out


@pytest.mark.parametrize("line,leak", [
    ("password=Winter2026!", "Winter2026!"),
    ("client_secret: 8Q~abcDEF123", "8Q~abcDEF123"),
    ('"api_key": "a1b2c3d4e5"', "a1b2c3d4e5"),
    ("https://storage.blob.core.windows.net/c/f.txt?sv=2022&sig=AbC%2Bdef%3D", "AbC%2Bdef%3D"),
    ("export AWS_KEY=AKIAIOSFODNN7EXAMPLE", "AKIAIOSFODNN7EXAMPLE"),
    ("token ghp_0123456789abcdefghijABCDEFGHIJ0123456789", "ghp_0123456789"),
    ("proxy=http://jsmith:S3cret!@proxy.contoso.local:8080", "S3cret!"),
])
def test_secrets_are_removed(line, leak):
    out = redact_text(line)
    assert leak not in out, out
    assert SECRET in out


def test_url_credentials_keep_the_host():
    out = redact_text("git clone https://user:hunter22@git.contoso.local/repo.git")
    assert out == f"git clone https://{SECRET}@git.contoso.local/repo.git"


def test_pseudonyms_are_shared_across_files_in_one_bundle():
    r = Redactor()
    a = r.redact("from 10.0.0.5")
    b = r.redact("to 10.0.0.5")
    assert a.split()[-1] == b.split()[-1] == "<IPV4-PRIVATE-1>"


def test_summary_counts_by_category():
    r = Redactor()
    r.redact("a@b.co 10.1.1.1 password=x token=y")
    assert r.summary() == {"EMAIL": 1, "IPV4-PRIVATE": 1, "SECRET-VALUE": 2}
