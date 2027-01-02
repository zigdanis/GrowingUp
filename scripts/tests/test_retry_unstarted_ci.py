import importlib.util
from pathlib import Path
import unittest


spec = importlib.util.spec_from_file_location('retry_ci', Path(__file__).parents[1] / 'retry-unstarted-ci.py')
retry_ci = importlib.util.module_from_spec(spec)
spec.loader.exec_module(retry_ci)
REPO = 'owner/repo'
SHA = 'a' * 40
NO_RUNNER = 'The job was not acquired by Runner of type hosted even after multiple attempts'
SUPERSEDED = 'Canceling since a higher priority waiting request for ci-refs/pull/218/merge exists'


def ci_run(**overrides):
    return {'id': 10, 'path': '.github/workflows/ci.yml', 'head_repository': {'full_name': REPO}, 'event': 'pull_request',
            'head_branch': 'feature/a&b', 'head_sha': SHA, 'status': 'completed', 'conclusion': 'failure',
            'run_attempt': 1, **overrides}


def job(**overrides):
    return {'id': 1, 'name': 'Build & Test', 'conclusion': 'cancelled', 'runner_id': 0, 'steps': [], **overrides}


PASSED = job(id=2, name='SwiftLint', conclusion='success', runner_id=7, steps=[{}])
SKIPPED = job(id=3, name='UI Tests', conclusion='skipped')


class RetryUnstartedCITests(unittest.TestCase):
    def decide(self, run=None, jobs=(job(), PASSED, SKIPPED), annotations=None, tip=SHA, runs=None):
        run = run or ci_run()
        annotations = annotations or {1: [NO_RUNNER]}

        def fetch(path):
            if '/jobs?' in path:
                self.assertIn(f"/attempts/{run['run_attempt']}/", path)
                return {'jobs': list(jobs)}
            if path.endswith('/annotations'):
                return [{'message': text} for text in annotations.get(int(path.split('/')[-2]), [])]
            if '/pulls?' in path:
                self.assertTrue(path.endswith('head=owner:feature/a%26b'), path)
                return [{'head': {'sha': tip}}] if tip else []
            if '/matching-refs/' in path:
                return [{'ref': 'refs/heads/master-old', 'object': {'sha': SHA}},
                        {'ref': 'refs/heads/master', 'object': {'sha': tip}}]
            return {'workflow_runs': runs or [run]}

        return retry_ci.decide(run, REPO, fetch)[0]

    def test_retries_a_job_no_runner_picked_up(self):
        self.assertTrue(self.decide())
        self.assertTrue(self.decide(ci_run(event='push', head_branch='master')))

    def test_attempts_are_bounded(self):
        self.assertTrue(self.decide(ci_run(run_attempt=2)))
        self.assertFalse(self.decide(ci_run(run_attempt=3)))

    def test_never_retries_a_job_that_started(self):
        for failed, message in [
            (job(conclusion='failure', runner_id=7, steps=[{}]), 'Process completed with exit code 65.'),
            (job(conclusion='failure', runner_id=7), 'The hosted runner lost communication with the server.'),
            (job(runner_id=7), 'The job has exceeded the maximum execution time of 30m0s'),
        ]:
            self.assertFalse(self.decide(jobs=[failed, PASSED], annotations={1: [message]}), message)

    def test_a_real_failure_next_to_an_unstarted_job_stays_visible(self):
        lint = job(id=2, name='SwiftLint', conclusion='failure', runner_id=7, steps=[{}])
        self.assertFalse(self.decide(jobs=[job(), lint]))

    def test_never_retries_cancelled_or_unfinished_runs(self):
        self.assertFalse(self.decide(annotations={1: [SUPERSEDED]}))
        self.assertFalse(self.decide(ci_run(conclusion='cancelled')))
        self.assertFalse(self.decide(ci_run(status='in_progress', conclusion=None)))

    def test_never_retries_an_outdated_commit(self):
        self.assertFalse(self.decide(tip='b' * 40))
        self.assertFalse(self.decide(tip=None))  # The pull request is closed or merged.
        self.assertFalse(self.decide(ci_run(event='push', head_branch='master'), tip='b' * 40))

    def test_never_cancels_a_newer_run_in_the_same_concurrency_group(self):
        self.assertFalse(self.decide(runs=[ci_run(id=11), ci_run()]))
        self.assertTrue(self.decide(runs=[ci_run(id=11, event='workflow_dispatch'), ci_run(), ci_run(id=9)]))
        master = ci_run(event='push', head_branch='master')
        self.assertFalse(self.decide(master, runs=[{**master, 'id': 11, 'event': 'workflow_dispatch'}]))

    def test_ignores_forks_and_other_workflows(self):
        self.assertFalse(self.decide(ci_run(head_repository={'full_name': 'fork/repo'})))
        self.assertFalse(self.decide(ci_run(head_repository=None)))
        self.assertFalse(self.decide(ci_run(path='.github/workflows/testflight.yml')))


if __name__ == '__main__':
    unittest.main()
