"""Git credential helper for the StepAI Git host (GeekPro desktop only)."""

import argparse
import json
import os
from pathlib import Path
import subprocess
import sys


class CredentialError(Exception):
    pass


SECTION = "stepai_jihu"
TOKEN_VARIABLES = ("GITHUB_PAT_TOKEN", "GITHUB_TOKEN", "GH_TOKEN")


def clean_environment():
    env = os.environ.copy()
    for name in TOKEN_VARIABLES:
        env.pop(name, None)
    return env


def decrypt_section(program, secret_file, section):
    # Output only the requested object. Never log SOPS stdout/stderr: callers
    # must not accidentally expose decrypted values through error handling.
    result = subprocess.run(
        [program, "--decrypt", "--extract", f'[{json.dumps(section)}]',
         "--output-type", "json", secret_file],
        stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=clean_environment(),
    )
    if result.returncode:
        raise CredentialError("Decryption failed; check the YubiKey, PIN/touch prompt, and public keyring.")
    try:
        data = json.loads(result.stdout)
    except (ValueError, UnicodeError):
        raise CredentialError("Invalid decrypted credential format.") from None
    if not isinstance(data, dict):
        raise CredentialError("Expected a credential object.")
    return data


def required_string(data, name):
    value = data.get(name)
    if not isinstance(value, str) or not value or any(c in value for c in "\x00\r\n"):
        raise CredentialError(f"Missing or invalid credential field: {name}.")
    return value


def configured_git_host(path):
    # The host is a sops-nix runtime file, never a build-time literal.
    # A missing or empty file matches nothing, so the helper stays silent.
    if not path:
        return None
    try:
        return Path(path).read_text(encoding="utf-8").strip() or None
    except OSError:
        return None


def git_credential(args):
    # Git runs helper get|store|erase. Only `get` supplies a credential, and
    # the PAT goes straight to git's stdout pipe; nothing is stored or logged.
    request = sys.stdin.read()
    if args.operation != "get":
        return 0
    fields = {}
    for line in request.splitlines():
        key, separator, value = line.partition("=")
        if separator:
            fields[key] = value
    expected_host = configured_git_host(args.host_file)
    if expected_host is None or fields.get("protocol") != "https" or fields.get("host") != expected_host:
        return 0
    data = decrypt_section(args.sops_program, args.secrets_file, SECTION)
    username = required_string(data, "username")
    password = required_string(data, "pat")
    sys.stdout.write(f"username={username}\npassword={password}\n\n")
    sys.stdout.flush()
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sops-program", default="sops")
    parser.add_argument("--secrets-file", required=True)
    parser.add_argument("--host-file", required=True)
    parser.add_argument("operation", choices=("get", "store", "erase"))
    args = parser.parse_args(argv)
    try:
        return git_credential(args)
    except (CredentialError, OSError) as error:
        # OSError strings can contain arbitrary filenames. Keep diagnostics
        # generic rather than inadvertently reporting secret-derived data.
        message = str(error) if isinstance(error, CredentialError) else "Credential operation or command launch failed."
        print(f"stepai-git-credential: {message}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
