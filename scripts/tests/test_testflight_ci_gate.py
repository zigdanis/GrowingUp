import importlib.util
from pathlib import Path
import subprocess
import unittest
from unittest.mock import patch


spec = importlib.util.spec_from_file_location('ci_gate', Path(__file__).parents[1] / 'testflight-ci-gate.py')
gate = importlib.util.module_from_spec(spec)
spec.loader.exec_module(gate)
SHA = 'a' * 40


class SourceCIGateTests(unittest.TestCase):
    def test_transient_reads_and_timeouts_retry_without_uploading_or_releasing(self):
        errors = [subprocess.CalledProcessError(1, ['gh']), subprocess.TimeoutExpired(['gh'], 60)]
        result = subprocess.CompletedProcess(['gh'], 0, '{"status":"in_progress"}', '')
        with (patch.object(gate.subprocess, 'run', side_effect=[*errors, result]) as run,
              patch.object(gate.time, 'sleep') as pause):
            self.assertEqual({'status': 'in_progress'}, gate.api('owner/repo', 'actions/runs/123'))
        self.assertEqual(3, run.call_count)
        self.assertEqual([5, 10], [call.args[0] for call in pause.call_args_list])
        self.assertTrue(all(call.args[0] == ['gh', 'api', 'repos/owner/repo/actions/runs/123']
                            for call in run.call_args_list))

    def test_persistent_read_failure_is_bounded_and_keeps_gate_closed(self):
        with (patch.object(gate.subprocess, 'run', side_effect=subprocess.TimeoutExpired(['gh'], 60)) as run,
              patch.object(gate.time, 'sleep') as pause):
            with self.assertRaises(subprocess.TimeoutExpired):
                gate.api('owner/repo', 'actions/runs/123')
        self.assertEqual(3, run.call_count)
        self.assertEqual(2, pause.call_count)

    def run_gate(self, states, source=SHA, timeout=100):
        states = iter(states)
        now = [0]
        messages = []

        def fetch(repo, path):
            if '/jobs?' in path:
                return {'jobs': [{'name': 'Build & Test', 'conclusion': 'failure', 'html_url': 'https://example.test/job'}]}
            return {'workflow_runs': next(states)}

        def pause(seconds):
            now[0] += seconds

        return gate.wait_for_ci('owner/repo', source, timeout=timeout, interval=30, fetch=fetch,
                                clock=lambda: now[0], pause=pause, report=messages.append), messages

    def run_state(self, status, conclusion=None, **overrides):
        return {'id': 10, 'head_sha': SHA, 'event': 'push', 'head_branch': 'master',
                'head_repository': {'full_name': 'owner/repo'},
                'status': status, 'conclusion': conclusion, 'html_url': 'https://example.test/ci',
                'run_attempt': 1, **overrides}

    def test_waits_for_exact_source_and_returns_only_after_success(self):
        wrong = self.run_state('completed', 'success', head_sha='b' * 40)
        fork = self.run_state('completed', 'success', event='pull_request', head_repository={'full_name': 'fork/repo'})
        good = self.run_state('completed', 'success')
        result, messages = self.run_gate([[wrong, fork], [self.run_state('queued')],
                                          [self.run_state('in_progress')], [good]])
        self.assertEqual(good, result)
        self.assertIn('not started', messages[0])
        self.assertIn('queued', messages[1])
        self.assertIn('passed', messages[-1])

    def test_failed_ci_reports_failed_job_and_never_releases(self):
        with self.assertRaisesRegex(RuntimeError, 'Build & Test: failure.*https://example.test/job'):
            self.run_gate([[self.run_state('completed', 'failure')]])

    def test_cancelled_ci_is_not_accepted(self):
        with self.assertRaisesRegex(RuntimeError, 'No archive or upload'):
            self.run_gate([[self.run_state('completed', 'cancelled')]])

    def test_no_run_has_bounded_wait(self):
        with self.assertRaisesRegex(TimeoutError, 'No upload started'):
            self.run_gate([[], [], []], timeout=60)

    def test_a_branch_pull_request_ci_releases_its_head(self):
        branch = self.run_state('completed', 'success', event='pull_request', head_branch='feature')
        result, _ = self.run_gate([[branch]])
        self.assertEqual(branch, result)

    def test_a_manual_branch_ci_run_releases_its_commit(self):
        manual = self.run_state('completed', 'success', event='workflow_dispatch', head_branch='feature')
        result, _ = self.run_gate([[manual]])
        self.assertEqual(manual, result)

    def test_any_green_run_passes_even_when_a_later_run_failed(self):
        green = self.run_state('completed', 'success', event='pull_request')
        later = self.run_state('completed', 'failure', id=11, event='workflow_dispatch')
        result, _ = self.run_gate([[later, green]])
        self.assertEqual(green, result)

    def test_a_commit_without_any_ci_run_fails_fast_with_the_way_to_start_one(self):
        with self.assertRaisesRegex(TimeoutError, 'gh workflow run ci.yml --ref BRANCH'):
            self.run_gate([[]] * 30, timeout=5400)

    def test_invalid_source_fails_before_waiting(self):
        with self.assertRaisesRegex(ValueError, 'full commit SHA'):
            self.run_gate([], source='master')

    def test_a_fork_ci_run_is_never_trusted(self):
        fork = self.run_state('completed', 'success', event='pull_request', head_repository={'full_name': 'fork/repo'})
        with self.assertRaisesRegex(TimeoutError, 'No upload started'):
            self.run_gate([[fork], [fork], [fork]], timeout=60)


if __name__ == '__main__':
    unittest.main()
