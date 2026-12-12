import contextlib
import hashlib
import io
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import sentry_symbols as symbols

ROOT = Path(__file__).resolve().parents[2]
SETTINGS = {'SENTRY_AUTH_TOKEN': 'sntrys_test-token\n', 'SENTRY_ORG': 'org', 'SENTRY_PROJECT': 'project'}
BINARY = b'pinned sentry-cli'


class SentrySymbolsTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix='growingup-sentry-test-')
        self.addCleanup(directory.cleanup)
        self.dsyms = Path(directory.name) / 'GrowingUp.xcarchive/dSYMs'
        (self.dsyms / 'GrowingUp.app.dSYM').mkdir(parents=True)
        for target in (patch.object(symbols.platform, 'system', return_value='Darwin'),
                       patch.object(symbols, 'CLI_SHA256', hashlib.sha256(BINARY).hexdigest())):
            target.start()
            self.addCleanup(target.stop)

    def fake_run(self, binary=BINARY, upload_code=0):
        calls = []

        def run(command, **kwargs):
            calls.append((command, kwargs))
            if command[0] == 'curl':
                Path(command[command.index('-o') + 1]).write_bytes(binary)
                return subprocess.CompletedProcess(command, 0, '', '')
            if upload_code is None:
                raise subprocess.TimeoutExpired(command, kwargs['timeout'])
            return subprocess.CompletedProcess(command, upload_code)
        return calls, patch.object(symbols.subprocess, 'run', side_effect=run)

    def test_uploads_with_pinned_cli_and_token_only_in_environment(self):
        calls, run = self.fake_run()
        with run, patch.dict(symbols.os.environ, {'SENTRY_ALLOW_FAILURE': '1'}):
            symbols.upload(self.dsyms, SETTINGS)
        download, upload = calls
        self.assertIn(symbols.CLI_URL, download[0])
        self.assertIn('--max-time', download[0])
        self.assertNotIn('SENTRY_ALLOW_FAILURE', upload[1]['env'])
        self.assertEqual(symbols.UPLOAD_SECONDS, upload[1]['timeout'])
        self.assertIn('/' + symbols.CLI_VERSION + '/sentry-cli-Darwin-universal', symbols.CLI_URL)
        self.assertEqual(['debug-files', 'upload', '--wait', str(self.dsyms)], upload[0][1:])
        self.assertEqual('sntrys_test-token', upload[1]['env']['SENTRY_AUTH_TOKEN'])
        self.assertEqual(('org', 'project'), (upload[1]['env']['SENTRY_ORG'], upload[1]['env']['SENTRY_PROJECT']))
        self.assertFalse(any('sntrys_test-token' in part for command, _ in calls for part in command))

    def test_checksum_mismatch_never_runs_the_binary(self):
        calls, run = self.fake_run(binary=b'tampered')
        with run, self.assertRaisesRegex(RuntimeError, 'checksum mismatch'):
            symbols.upload(self.dsyms, SETTINGS)
        self.assertEqual(['curl'], [command[0] for command, _ in calls])

    def test_failed_or_stalled_upload_raises(self):
        for code, message in ((1, 'exit code 1'), (None, 'did not finish')):
            _, run = self.fake_run(upload_code=code)
            with self.subTest(message=message), run, self.assertRaisesRegex(RuntimeError, message):
                symbols.upload(self.dsyms, SETTINGS)

    def test_missing_configuration_or_dsyms_is_a_skip_before_any_download(self):
        empty = self.dsyms.parent / 'empty'
        empty.mkdir()
        cases = [({**SETTINGS, 'SENTRY_AUTH_TOKEN': ''}, self.dsyms, 'missing SENTRY_AUTH_TOKEN'),
                 ({'SENTRY_AUTH_TOKEN': 't'}, self.dsyms, 'missing SENTRY_ORG, SENTRY_PROJECT'),
                 (SETTINGS, self.dsyms.parent / 'absent', 'no dSYMs'), (SETTINGS, empty, 'no dSYMs')]
        for settings, path, message in cases:
            with self.subTest(message=message), patch.object(symbols.subprocess, 'run') as run:
                with self.assertRaisesRegex(symbols.SymbolsSkipped, message):
                    symbols.upload(path, settings)
                run.assert_not_called()

    def test_non_macos_is_refused_clearly(self):
        with (patch.object(symbols.platform, 'system', return_value='Linux'),
              patch.object(symbols.subprocess, 'run') as run):
            with self.assertRaisesRegex(RuntimeError, 'from a Mac'):
                symbols.upload(self.dsyms, SETTINGS)
        run.assert_not_called()

    def test_command_line_skips_quietly_and_fails_on_upload_errors(self):
        with patch.dict(symbols.os.environ, {}, clear=True), contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(0, symbols.main([str(self.dsyms)]))
        self.assertIn('skipped', output.getvalue())
        _, run = self.fake_run(upload_code=2)
        with (patch.dict(symbols.os.environ, SETTINGS), run, contextlib.redirect_stderr(io.StringIO()) as error):
            self.assertEqual(1, symbols.main([str(self.dsyms)]))
        self.assertIn('exit code 2', error.getvalue())

    def test_cloud_release_uses_this_script_instead_of_its_own_pin(self):
        workflow = (ROOT / '.github/workflows/testflight.yml').read_text()
        self.assertIn('python3 scripts/sentry_symbols.py "$RELEASE_TEMP/GrowingUp.xcarchive/dSYMs"', workflow)
        self.assertNotIn('sentry-cli-Darwin-universal', workflow)


if __name__ == '__main__':
    unittest.main()
