import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import testflight_local as local

spec = importlib.util.spec_from_file_location('testflight_commands', Path(__file__).parents[1] / 'testflight.py')
commands = importlib.util.module_from_spec(spec)
spec.loader.exec_module(commands)


class UnifiedCommandTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory(prefix='growingup-unified-test-')
        self.addCleanup(directory.cleanup)
        active = patch.object(commands, 'ACTIVE_RELEASE', Path(directory.name) / 'active.json')
        active.start()
        self.addCleanup(active.stop)

    def test_deploy_requires_executor_and_never_silently_dispatches_cloud(self):
        with (patch.object(sys, 'argv', ['testflight.py', 'deploy']), patch.object(commands, 'gh') as gh,
              contextlib.redirect_stderr(io.StringIO())):
            with self.assertRaises(SystemExit) as error:
                commands.main()
        self.assertEqual(2, error.exception.code)
        gh.assert_not_called()

    def test_local_and_cloud_deploy_share_source_notes_and_version(self):
        sha = 'b' * 40
        notes = {'notes_en': 'Widget fix', 'notes_ru': 'Исправление виджета'}
        for target in ('local', 'cloud'):
            calls = []

            def gh(*args, data=None):
                calls.append((args, data))
                if args[0] == 'run':
                    return '[{"status":"completed","conclusion":"success"}]' if '--commit' in args else '[]'
                return '{"html_url":"https://example.test/run/123","workflow_run_id":123}'

            def api(path):
                self.fail('Unexpected API request: ' + path)

            with (patch.object(commands, 'api', side_effect=api),
                  patch.object(commands, 'pushed_branch_head', return_value=sha),
                  patch.object(commands, 'require_releasable'),
                  patch.object(commands, 'readiness'), patch.object(commands, 'read_notes', return_value=notes),
                  patch.object(commands, 'gh', side_effect=gh), patch.object(local, 'run_local') as run,
                  contextlib.redirect_stdout(io.StringIO())):
                commands.unified_main(['deploy', target, '--version', '2.2.0', '--notes', '/example/notes.json'])
            if target == 'local':
                self.assertEqual(('deploy', sha, '2.2.0', notes), run.call_args.args[:4])
                self.assertFalse(any(args[0] == 'api' for args, data in calls))
            else:
                run.assert_not_called()
                payload = calls[-1][1]
                self.assertEqual({'operation': 'deploy', 'source_sha': sha, 'marketing_version': '2.2.0', **notes}, payload['inputs'])

    def git_checkout(self, branch, head):
        def run(command, **kwargs):
            output = {'symbolic-ref': branch, 'rev-parse': head}[command[1]]
            return subprocess.CompletedProcess(command, 0 if output else 1, output + '\n', '')
        return patch.object(commands.subprocess, 'run', side_effect=run)

    def test_default_source_is_the_current_branch_as_pushed(self):
        with (self.git_checkout('feature/photos', 'a' * 40),
              patch.object(commands, 'api', return_value={'commit': {'sha': 'a' * 40}}) as api):
            self.assertEqual('a' * 40, commands.resolve_source())
        api.assert_called_once_with('branches/feature/photos')

    def test_unpushed_or_detached_checkout_is_refused_before_any_release_action(self):
        cases = [('feature/photos', {'commit': {'sha': 'b' * 40}}, 'Push feature/photos first: origin has bbbbbbbb'),
                 ('feature/photos', RuntimeError('Not Found'), 'origin has no such branch'),
                 ('', None, 'Check out the branch')]
        for branch, remote, message in cases:
            with (self.subTest(message=message), self.git_checkout(branch, 'a' * 40),
                  patch.object(commands, 'api', side_effect=[remote]), patch.object(local, 'run_local') as run,
                  patch.object(commands, 'gh') as gh):
                with self.assertRaisesRegex(RuntimeError, message):
                    commands.unified_main(['deploy', 'local'])
            run.assert_not_called()
            gh.assert_not_called()

    def test_local_release_refuses_a_commit_on_no_branch_and_never_checks_ci(self):
        for fetched, code, message in ((0, 0, 'on a branch of this repository'), (0, 129, 'on a branch'),
                                       (1, 0, 'Could not fetch origin')):
            def run(command, **kwargs):
                return subprocess.CompletedProcess(command, fetched if command[1] == 'fetch' else code, '', '')

            with (self.subTest(message=message, code=code), patch.object(commands.subprocess, 'run', side_effect=run)):
                with self.assertRaisesRegex(RuntimeError, message):
                    commands.require_releasable('a' * 40)
        with (patch.object(commands.subprocess, 'run',
                           return_value=subprocess.CompletedProcess([], 0, '  origin/feature\n', '')),
              patch.object(commands, 'api') as api):
            commands.require_releasable('a' * 40)
        api.assert_not_called()

    def test_resume_uses_original_source_and_never_generates_new_notes(self):
        recorded = {'source_sha': 'c' * 40, 'version': '2.2.0'}
        with (patch.object(commands, 'receipt', return_value=recorded),
              patch.object(commands, 'prepare_notes') as generate,
              patch.object(local, 'run_local') as run):
            commands.unified_main(['resume', 'local', '123'])
        generate.assert_not_called()
        self.assertEqual('c' * 40, run.call_args.args[1])
        self.assertEqual('123', run.call_args.kwargs['release_id'])

    def test_stale_default_notes_are_regenerated_for_selected_source(self):
        with tempfile.TemporaryDirectory() as directory:
            notes = Path(directory) / 'notes.json'
            notes.write_text('{"en":"Old notes","ru":"Старые заметки"}')
            notes.with_suffix('.source.json').write_text('{"source_sha":"old"}')
            with (patch.object(commands, 'DEFAULT_NOTES', notes),
                  patch.object(commands, 'pushed_branch_head', return_value='new'),
                  patch.object(commands, 'require_releasable'),
                  patch.object(commands, 'prepare_notes') as generate,
                  patch.object(commands, 'gh', return_value='[{"status":"completed","conclusion":"success"}]'),
                  patch.object(local, 'run_local')):
                commands.unified_main(['deploy', 'local'])
            generate.assert_called_once_with('new')


    def test_symbols_command_uploads_a_named_or_latest_local_release_without_dispatching(self):
        for argv, expected in ((['symbols', '1796161231979442000'], '1796161231979442000'), (['symbols'], '77')):
            with (self.subTest(argv=argv), patch.object(sys, 'argv', ['testflight.py', *argv]),
                  patch.object(local, 'last_local_id', return_value='77'),
                  patch.object(local, 'upload_symbols') as upload, patch.object(commands, 'gh') as gh):
                commands.main()
            self.assertEqual((expected, commands.api), upload.call_args.args)
            gh.assert_not_called()


class LocalExecutorTests(unittest.TestCase):
    def test_failed_attempt_keeps_previous_latest_until_reservation(self):
        for failure in ('credentials', 'bundle', 'source', 'preflight', 'after-reservation'):
            with self.subTest(failure=failure), tempfile.TemporaryDirectory() as directory:
                @contextlib.contextmanager
                def credentials(api):
                    if failure == 'credentials':
                        raise RuntimeError('Credential setup missing')
                    yield {}, []

                def run(args, **kwargs):
                    failed = (failure == 'bundle' and args[:2] == ['bundle', 'check']) or (
                        failure == 'source' and args[:3] == ['git', 'worktree', 'add'])
                    return subprocess.CompletedProcess(args, int(failed), '', '')

                class Process:
                    stdout = io.StringIO('Fastlane stopped\n')
                    def wait(self):
                        return 1

                def start_process(*args, **kwargs):
                    data = {'release_id': '2000', 'phase': 'reserved'}
                    if failure == 'after-reservation':
                        data['receipt_id'] = 42
                    Path(kwargs['env']['RELEASE_RECEIPT']).write_text(json.dumps(data))
                    return Process()

                with (patch.object(local, 'STATE', Path(directory)), patch.object(local.time, 'time_ns', return_value=2000),
                      patch.object(local, 'credentials', credentials), patch.object(local.subprocess, 'run', side_effect=run),
                      patch.object(local.subprocess, 'Popen', side_effect=start_process),
                      contextlib.redirect_stdout(io.StringIO())):
                    local.save_latest('100', '1000')
                    with self.assertRaises(RuntimeError):
                        local.run_local('deploy', 'a' * 40, '2.2.0', {}, None)
                    self.assertEqual('2000' if failure == 'after-reservation' else '100', local.last_local_id())

    def test_older_concurrent_attempt_cannot_replace_newer_latest(self):
        with tempfile.TemporaryDirectory() as directory, patch.object(local, 'STATE', Path(directory)):
            local.save_latest('newer-release', '3000')
            local.save_latest('older-release', '2000')
            self.assertEqual('newer-release', local.last_local_id())

    def test_same_release_artifacts_cannot_be_used_concurrently(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            with local.release_file_lock(path):
                with self.assertRaisesRegex(RuntimeError, 'already running'):
                    with local.release_file_lock(path):
                        self.fail('Concurrent local release acquired the artifact lock')
            with local.release_file_lock(path):
                pass

    def test_credentials_come_only_from_the_sops_vault(self):
        with tempfile.TemporaryDirectory() as directory:
            key_file = Path(directory) / 'growingup/asc-api-key.json'
            with patch.object(local, 'ASC_KEY_FILE', key_file), patch.object(local.shutil, 'which', return_value='sops'):
                with self.assertRaisesRegex(RuntimeError, 'secrets'):
                    local.load_key()
                key_file.parent.mkdir()
                key_file.write_text('encrypted')
                decrypted = json.dumps({'key_id': 'K', 'issuer_id': 'I', 'key': 'PEM'})
                with patch.object(local.subprocess, 'run',
                                  return_value=subprocess.CompletedProcess([], 0, decrypted, '')) as run:
                    self.assertEqual('K', local.load_key()['key_id'])
                self.assertEqual(['sops', 'decrypt', str(key_file)], run.call_args.args[0])
                with patch.object(local.subprocess, 'run',
                                  return_value=subprocess.CompletedProcess([], 1, '', 'no identity matched')):
                    with self.assertRaisesRegex(RuntimeError, 'no identity matched'):
                        local.load_key()
                with patch.object(local.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, '{}', '')):
                    with self.assertRaisesRegex(ValueError, 'key_id, issuer_id and key'):
                        local.load_key()

    def test_local_execution_isolated_source_and_redacted_logs(self):
        calls = []
        secret = 'private-test-password'

        def run(args, **kwargs):
            calls.append(args)
            return subprocess.CompletedProcess(args, 0, '', '')

        class Process:
            stdout = io.StringIO('Starting\ncredential=' + secret + '\nFinished\n')
            def wait(self):
                return 0

        with tempfile.TemporaryDirectory() as directory:
            @contextlib.contextmanager
            def credentials(api):
                yield {}, [secret]

            with (patch.object(local, 'STATE', Path(directory)), patch.object(local, 'credentials', credentials),
                  patch.object(local.subprocess, 'run', side_effect=run),
                  patch.object(local.subprocess, 'Popen', return_value=Process()) as popen,
                  contextlib.redirect_stdout(io.StringIO()) as output):
                result = local.run_local('deploy', 'a' * 40, '2.2.0', {'notes_en': 'English', 'notes_ru': 'Русский'}, None)
            env = popen.call_args.kwargs['env']
            self.assertEqual('local', env['RELEASE_EXECUTOR'])
            self.assertEqual('2.2.0', env['MARKETING_VERSION'])
            self.assertEqual('a' * 40, env['SOURCE_SHA'])
            self.assertNotEqual(str(local.ROOT), env['RELEASE_SOURCE_DIR'])
            self.assertEqual(['bundle', 'exec', 'fastlane', 'ios', 'app_store'], popen.call_args.args[0])
            self.assertNotIn(secret, output.getvalue())
            self.assertNotIn(secret, (result.parent / 'deploy.log').read_text())
            self.assertIn('[REDACTED]', (result.parent / 'deploy.log').read_text())
            self.assertEqual(['git', 'worktree', 'remove', '--force', env['RELEASE_SOURCE_DIR']], calls[-1])

    def run_lane(self, directory, operation, code, archived=True):
        """Run one local lane whose Fastlane run optionally archives dSYMs, with symbols upload recorded."""
        class Process:
            stdout = io.StringIO('Fastlane\n')
            def wait(self):
                return code

        def start_process(*args, **kwargs):
            if archived:
                (Path(kwargs['env']['RELEASE_TEMP']) / 'GrowingUp.xcarchive/dSYMs/GrowingUp.app.dSYM').mkdir(parents=True)
            return Process()

        @contextlib.contextmanager
        def credentials(api):
            yield {}, []

        with (patch.object(local, 'STATE', Path(directory)), patch.object(local, 'credentials', credentials),
              patch.object(local.subprocess, 'run', return_value=subprocess.CompletedProcess([], 0, '', '')),
              patch.object(local.subprocess, 'Popen', side_effect=start_process),
              patch.object(local, 'upload_symbols') as upload, contextlib.redirect_stdout(io.StringIO())):
            try:
                local.run_local(operation, 'a' * 40, '2.2.0', {}, 'api', release_id='5000')
            except RuntimeError:
                pass
        return upload

    def test_archived_deploy_or_resume_uploads_symbols_even_when_distribution_failed(self):
        for operation, code, archived, expected in (('deploy', 0, True, True), ('deploy', 1, True, True),
                                                    ('resume', 0, True, True), ('deploy', 1, False, False),
                                                    ('archive', 0, True, False), ('status', 0, True, False)):
            with self.subTest(operation=operation, code=code, archived=archived), tempfile.TemporaryDirectory() as directory:
                upload = self.run_lane(directory, operation, code, archived)
                self.assertEqual([(('5000', 'api'),)] if expected else [], [(c.args,) for c in upload.call_args_list])

    def test_missing_symbols_upload_warns_with_the_retry_command_but_keeps_the_release(self):
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / '42/GrowingUp.xcarchive/dSYMs').mkdir(parents=True)
            with (patch.object(local, 'STATE', Path(directory)),
                  patch.object(local, 'SENTRY_TOKEN_FILE', Path(directory) / 'absent-token'),
                  contextlib.redirect_stderr(io.StringIO()) as error):
                local.upload_release_symbols('42', None)
            message = error.getvalue()
            self.assertIn('NOT uploaded to Sentry', message)
            self.assertIn('absent-token', message)
            self.assertIn('scripts/testflight symbols 42', message)
            self.assertIn(str(Path(directory) / '42/GrowingUp.xcarchive/dSYMs'), message)

    def test_symbols_upload_uses_vault_token_and_testflight_environment(self):
        with tempfile.TemporaryDirectory() as directory:
            token_file = Path(directory) / 'sentry-auth-token'
            token_file.write_text('encrypted')
            variables = {'variables': [{'name': 'SENTRY_ORG', 'value': 'org'}, {'name': 'SENTRY_PROJECT', 'value': 'proj'}]}
            paths = []

            def api(path):
                paths.append(path)
                return variables

            with (patch.object(local, 'STATE', Path(directory)), patch.object(local, 'SENTRY_TOKEN_FILE', token_file),
                  patch.object(local, 'vault_read', return_value='token\n') as read,
                  patch.object(local.sentry_symbols, 'upload') as upload, contextlib.redirect_stdout(io.StringIO())):
                local.upload_symbols('42', api)
            read.assert_called_once_with(token_file)
            self.assertEqual(['environments/testflight/variables'], paths)
            self.assertEqual((Path(directory) / '42/GrowingUp.xcarchive/dSYMs',
                              {'SENTRY_AUTH_TOKEN': 'token\n', 'SENTRY_ORG': 'org', 'SENTRY_PROJECT': 'proj'}),
                             upload.call_args.args)
            with (patch.object(local, 'STATE', Path(directory)), patch.object(local, 'SENTRY_TOKEN_FILE', token_file),
                  patch.object(local, 'vault_read', return_value='token'),
                  patch.object(local.sentry_symbols, 'upload', side_effect=local.sentry_symbols.SymbolsSkipped('no dSYMs'))):
                with self.assertRaisesRegex(RuntimeError, 'no dSYMs'):
                    local.upload_symbols('42', api)

    def test_non_macos_setup_has_clear_cloud_alternative(self):
        with patch.object(local.platform, 'system', return_value='Linux'):
            with self.assertRaisesRegex(RuntimeError, 'use cloud'):
                local.setup_local()
