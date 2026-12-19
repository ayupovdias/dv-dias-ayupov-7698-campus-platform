import string

COMMON_PASSWORDS = {
    "password",
    "password1",
    "password123",
    "123456",
    "12345678",
    "123456789",
    "qwerty",
    "qwerty123",
    "admin",
    "admin123",
    "letmein",
    "welcome",
    "welcome1",
    "iloveyou",
    "monkey",
    "dragon",
    "football",
    "abc123",
    "111111",
    "postgres",
    "mysql",
    "root",
    "changeme",
    "secret",
    "passw0rd",
    "p@ssw0rd",
    "narxoz",
    "exhibition2026",
    "artexhibitions1",
}


def check_password(password: str, min_length: int = 16, require_symbol: bool = False) -> dict:
    rules = {
        "min_length": len(password) >= min_length,
        "has_upper": any(c.isupper() for c in password),
        "has_lower": any(c.islower() for c in password),
        "has_digit": any(c.isdigit() for c in password),
        "not_common": password.lower() not in COMMON_PASSWORDS,
    }
    if require_symbol:
        rules["has_symbol"] = any(c in string.punctuation for c in password)
    return {"ok": all(rules.values()), "min_length": min_length, "require_symbol": require_symbol, "rules": rules}
