#!/usr/bin/env python3
"""Wait inside Actions for the selected source commit's CI; never archive or upload."""
import argparse
import json
import os
from pathlib import Path
import re
import subprocess
import time


def api(repo, path):
    for attempt in range(3):
        try:
            result = subprocess.run(['gh', 'api', f'repos/{repo}/{path}'],
                                    check=True, capture_output=True, text=True, timeout=60)
            return json.loads(result.stdout)
        except subprocess.SubprocessError:
            if attempt == 2:
                raise
            time.sleep(5 * (attempt + 1))


def wait_for_ci(repo, source, timeout=5400, interval=30, fetch=api, clock=time.monotonic,
                pause=time.sleep, report=print, appear_within=600):
    if not re.fullmatch(r'[0-9a-f]{40}', source):
        raise ValueError('Source must be a full commit SHA')
    start = clock()
    deadline = start + timeout
    previous = None
    while True:
        # A master push, a pull request or a manual run on a branch of this repository; never a fork's run.
        runs = fetch(repo, f'actions/workflows/ci.yml/runs?head_sha={source}&per_page=20')['workflow_runs']
        runs = [run for run in runs if run['head_sha'] == source
                and run['event'] in ('push', 'pull_request', 'workflow_dispatch')
                and (run.get('head_repository') or {}).get('full_name') == repo]
        # Any green run passes: a later manual run (say, opt-in UI journeys) can't block a release that already passed.
        passed = [run for run in runs if run['status'] == 'completed' and run.get('conclusion') == 'success']
        run = max(passed or runs, key=lambda item: item['id']) if runs else None
        state = (run['id'], run['status'], run.get('conclusion'), run.get('run_attempt')) if run else None
        if state != previous or run is None:
            url = run['html_url'] if run else 'CI has not appeared yet'
            report(f"Waiting for source CI: {source}\n{url}\n"
                   f"Status: {run['status'] if run else 'not started'}"
                   f" / {run.get('conclusion') or 'pending' if run else 'pending'}")
            previous = state
        if run and run['status'] == 'completed':
            if run.get('conclusion') == 'success':
                report(f"Source CI passed: {run['html_url']}. Release can start.")
                return run
            jobs = fetch(repo, f"actions/runs/{run['id']}/jobs?filter=latest&per_page=100")['jobs']
            failures = [f"{job['name']}: {job.get('conclusion')} ({job['html_url']})"
                        for job in jobs if job.get('conclusion') in ('failure', 'cancelled', 'timed_out', 'action_required')]
            raise RuntimeError(f"Source CI {run.get('conclusion')}: {run['html_url']}\n"
                               + '\n'.join(failures) + '\nNo archive or upload was started. Fix CI, then retry this gate.')
        if run is None and clock() - start >= appear_within:
            raise TimeoutError('No CI run exists for this commit. Open a pull request for its branch, or run '
                               '`gh workflow run ci.yml --ref BRANCH`, then release again. No upload started.')
        if clock() >= deadline:
            raise TimeoutError('Source CI did not finish within the release wait budget. No upload started.')
        pause(interval)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source')
    parser.add_argument('--repo', default=os.environ.get('GITHUB_REPOSITORY', 'zigdanis/GrowingUp'))
    parser.add_argument('--timeout', type=int, default=5400, help='seconds to wait; 0 checks once')
    args = parser.parse_args()

    def report(message):
        print(message, flush=True)
        if os.environ.get('GITHUB_STEP_SUMMARY'):
            Path(os.environ['GITHUB_STEP_SUMMARY']).write_text('### TestFlight: source CI\n\n' + message + '\n')

    try:
        wait_for_ci(args.repo, args.source, timeout=args.timeout, report=report)
    except (ValueError, RuntimeError, TimeoutError, OSError, subprocess.SubprocessError) as error:
        report(str(error))
        raise SystemExit(1) from None


if __name__ == '__main__':
    main()
