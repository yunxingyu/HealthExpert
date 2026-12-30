import pytest
from health_expert import security


def test_hash_and_verify_round_trip():
    h = security.hash_password("secret123")
    assert h != "secret123"
    assert security.verify_password("secret123", h)
    assert not security.verify_password("wrong", h)


def test_password_over_72_bytes_is_rejected():
    with pytest.raises(ValueError):
        security.hash_password("x" * 73)
    assert not security.verify_password("密" * 30, security.hash_password("ok123456"))


def test_token_round_trip_and_tamper():
    token = security.create_access_token("user-1")
    assert security.decode_access_token(token) == "user-1"
    assert security.decode_access_token(token + "x") is None
    assert security.decode_access_token("not-a-token") is None
