#!/usr/bin/env python3
"""Rerun a CI run whose failed jobs never got a runner; leave every job that started alone."""
import argparse
import json
import os
from pathlib import Path
import subprocess
from urllib.parse import quote

# In 2026-12 the first rerun usually got a runner; when it did not, the shortage outlasted an hour of reruns.
MAX_ATTEMPTS = 3
# GitHub's annotation is the only thing that tells this apart from a queued job cancelled by a newer push or a person.
# If the wording changes, nothing is retried and the failure stays visible.
NO_RUNNER = 'The job was not acquired by Runner of type hosted'


def api(path, *options):
    result = subprocess.run(['gh', 'api', path, *options], check=True, capture_output=True, text=True, timeout=60)
    return json.loads(result.stdout) if result.stdout.strip() else None


def never_started(job, annotations):
    return (job['conclusion'] == 'cancelled' and not job['runner_id'] and not job['steps']
            and any(note['message'].startswith(NO_RUNNER) for note in annotations))


def is_current(run, repo, fetch):
    """A rerun joins its ref's concurrency group and would cancel a newer run, so only the latest one qualifies."""
    branch, sha = quote(run['head_branch']), run['head_sha']
    # Pull request runs have a group of their own; pushes and manual runs share the branch's.
    runs = fetch(f'repos/{repo}/actions/workflows/ci.yml/runs?head_sha={sha}&per_page=100')['workflow_runs']
    if any(other['id'] > run['id'] and other['head_branch'] == run['head_branch']
           and (other['event'] == 'pull_request') == (run['event'] == 'pull_request') for other in runs):
        return False
    # Read the head last, right before the rerun: only a push within that moment can still lose its run to the retry.
    if run['event'] == 'pull_request':
        pulls = fetch(f"repos/{repo}/pulls?state=open&head={repo.split('/')[0]}:{branch}")
        return sha in [pull['head']['sha'] for pull in pulls]
    refs = fetch(f'repos/{repo}/git/matching-refs/heads/{branch}')
    return sha in [ref['object']['sha'] for ref in refs if ref['ref'] == f"refs/heads/{run['head_branch']}"]


def decide(run, repo, fetch):
    """Return whether to rerun the run's failed jobs, and why."""
    if run['path'] != '.github/workflows/ci.yml' or (run['head_repository'] or {}).get('full_name') != repo:
        return False, 'not a CI run of this repository'
    if run['status'] != 'completed' or run['conclusion'] != 'failure':
        return False, f"the run is {run['conclusion'] or run['status']}, not failed"
    jobs = fetch(f"repos/{repo}/actions/runs/{run['id']}/attempts/{run['run_attempt']}/jobs?per_page=100")['jobs']
    failed = [job for job in jobs if job['conclusion'] not in ('success', 'skipped', 'neutral')]
    started = [job['name'] for job in failed
               if not never_started(job, fetch(f"repos/{repo}/check-runs/{job['id']}/annotations"))]
    if started or not failed:
        return False, f"not a runner shortage: {', '.join(started) or 'no failed job'}"
    if run['run_attempt'] >= MAX_ATTEMPTS:
        return False, f"still no runner after {run['run_attempt']} attempts; rerun the failed job by hand later"
    if not is_current(run, repo, fetch):
        return False, 'the commit is no longer the head of an open pull request or branch, or has a newer run'
    return True, f"no runner picked up {', '.join(job['name'] for job in failed)}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run_id', type=int)
    parser.add_argument('--repo', default=os.environ.get('GITHUB_REPOSITORY', 'zigdanis/GrowingUp'))
    parser.add_argument('--dry-run', action='store_true', help='print the decision without rerunning anything')
    args = parser.parse_args()

    run = api(f'repos/{args.repo}/actions/runs/{args.run_id}')
    retry, reason = decide(run, args.repo, api)
    if retry and not args.dry_run:
        api(f'repos/{args.repo}/actions/runs/{args.run_id}/rerun-failed-jobs', '--method', 'POST')
    message = f"{'Retry' if retry else 'No retry'} after attempt {run['run_attempt']} of {run['html_url']}: {reason}"
    print(message)
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        Path(os.environ['GITHUB_STEP_SUMMARY']).write_text(message + '\n')


if __name__ == '__main__':
    main()
