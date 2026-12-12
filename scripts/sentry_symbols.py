"""Upload an archive's dSYMs to Sentry with the pinned sentry-cli; shared by the cloud and local releases.

Usage: python3 scripts/sentry_symbols.py PATH/GrowingUp.xcarchive/dSYMs
with SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_PROJECT in the environment.
"""
import hashlib
import os
from pathlib import Path
import platform
import subprocess
import sys
import tempfile

CLI_VERSION = '3.8.2'
CLI_SHA256 = '2d1b118fa46960ba5e8e0cca9a6e197366905776a0ddc5a89c7d05a3908b77db'
CLI_URL = f'https://github.com/getsentry/sentry-cli/releases/download/{CLI_VERSION}/sentry-cli-Darwin-universal'
SETTINGS = ('SENTRY_AUTH_TOKEN', 'SENTRY_ORG', 'SENTRY_PROJECT')
DOWNLOAD_SECONDS = 300
UPLOAD_SECONDS = 600  # The cloud step's own timeout is ten minutes.


class SymbolsSkipped(Exception):
    """Nothing to upload, or no Sentry configuration: a notice, not a failure."""


def download_cli(directory):
    """Fetch the pinned macOS binary and refuse it unless its SHA-256 matches."""
    if platform.system() != 'Darwin':
        raise RuntimeError('sentry-cli ' + CLI_VERSION + ' is pinned for macOS only; upload symbols from a Mac')
    path = Path(directory) / 'sentry-cli'
    result = subprocess.run(['curl', '-sSL', '--fail', '--retry', '3', '--max-time', str(DOWNLOAD_SECONDS),
                             '-o', str(path), CLI_URL], capture_output=True, text=True)
    if result.returncode:
        raise RuntimeError('Could not download sentry-cli ' + CLI_VERSION + ': ' + result.stderr.strip())
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    if digest != CLI_SHA256:
        path.unlink()
        raise RuntimeError(f'sentry-cli {CLI_VERSION} checksum mismatch: got {digest}, expected {CLI_SHA256}')
    path.chmod(0o700)
    return path


def upload(dsyms, settings):
    """Upload every dSYM under `dsyms`; settings carries SENTRY_AUTH_TOKEN, SENTRY_ORG and SENTRY_PROJECT."""
    missing = [name for name in SETTINGS if not (settings.get(name) or '').strip()]
    if missing:
        raise SymbolsSkipped('Sentry symbol upload skipped: missing ' + ', '.join(missing))
    dsyms = Path(dsyms)
    if not dsyms.is_dir() or not any(dsyms.iterdir()):
        raise SymbolsSkipped(f'Sentry symbol upload skipped: no dSYMs at {dsyms}')
    with tempfile.TemporaryDirectory(prefix='growingup-sentry-cli-') as directory:
        cli = download_cli(directory)
        # The token travels only in the child's environment, never in arguments or output.
        env = {**os.environ, **{name: settings[name].strip() for name in SETTINGS}}
        # An inherited SENTRY_ALLOW_FAILURE would make a failed upload exit 0 and look uploaded.
        env.pop('SENTRY_ALLOW_FAILURE', None)
        try:
            result = subprocess.run([str(cli), 'debug-files', 'upload', '--wait', str(dsyms)], env=env,
                                    timeout=UPLOAD_SECONDS)
        except subprocess.TimeoutExpired:
            raise RuntimeError(f'sentry-cli debug-files upload did not finish in {UPLOAD_SECONDS} seconds') from None
    if result.returncode:
        raise RuntimeError(f'sentry-cli debug-files upload failed with exit code {result.returncode}')


def main(argv):
    if len(argv) != 1:
        print(__doc__, file=sys.stderr)
        return 2
    try:
        upload(argv[0], os.environ)
    except SymbolsSkipped as notice:
        print(notice)
        return 0
    except RuntimeError as error:
        print(error, file=sys.stderr)
        return 1
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
