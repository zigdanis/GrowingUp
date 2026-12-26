# TestFlight release commands

Use `scripts/testflight` from the repository root. Choose `local` (this Mac) or
`cloud` (GitHub Actions) explicitly; both use the same Fastlane release engine.

```sh
scripts/testflight notes                         # local LLM generates and prints EN/RU notes
scripts/testflight check local                   # read-only Apple/signing/numbering checks
scripts/testflight deploy local --version 2.2.0  # archive, upload, notes and tester distribution
```

Replace `local` with `cloud` for the hosted executor. Notes generation always runs
on the invoking computer using its signed-in Codex CLI and configured model; no
OpenAI login or token is sent to GitHub Actions. Generated notes and source metadata
are kept in ignored `build/testflight/`, with no filename to invent. Deployment
refreshes missing/stale notes automatically. `--notes FILE` uses an explicit EN/RU
JSON file instead. The source is the current branch as pushed to origin (unpushed
commits are refused), or any ref given with `--source`. Cloud deployment is
queued immediately and returns its live Actions URL; a Linux job waits for that exact
source's CI before starting the signing/build runner: a master push, a pull request
from this repository, or for a branch without one `gh workflow run ci.yml --ref BRANCH`. The workflow itself always runs from `master`. Failed CI blocks upload with a
link to the failed job. Local deployment never waits for CI;
it only requires the source to be pushed to a branch of this repository.

Both executors reserve the next unused build number from Apple and shared private
receipts, then apply the same version/build to the app and Widget. `--version` can
select an existing beta train above the approved App Store version; omitted, it
chooses the next patch above all known versions. Neither executor edits version
numbers in the developer's working copy.

## One-time setup

- Local: install Xcode, Ruby/Bundler, GitHub CLI (`gh auth login`), Codex CLI and
  `sops`, and clone Danis's private vault `zigdanis/secrets` to
  `~/workspace/home/secrets` (the Mac's age key must be a recipient; MacPro is). Then run
  `scripts/testflight setup local`: it checks that the vault decrypts and installs the
  locked gems in `~/.local/share/growingup/bundle`. The existing Apple Distribution
  identity and its private key must be available in the Mac login Keychain.
- Local releases decrypt their credentials from the vault in memory; there are no
  plaintext key or password files on Fleet machines:
  - `growingup/asc-api-key.json`: App Store Connect Admin API key `fastlane`
    (`key_id`, `issuer_id`, `key` PEM content), written to a temporary owner-only
    `.p8` only while Fastlane runs;
  - `growingup/match-password`: Match passphrase for the `growingup-ci` branch of
    `zigdanis/zigdanis-certificates`. Local signing syncs existing material
    read-only; it does not create or revoke certificates.
  To rotate either value: `sops edit` the file in `~/workspace/home/secrets`, commit and
  push there, then update the matching `testflight` environment secret.
- Cloud: `scripts/testflight setup cloud` checks the existing master-only
  `testflight` GitHub environment. Keep Apple/Match credentials in that environment;
  `scripts/testflight-secrets.py` securely imports them when setup is needed.
- Cloud Match access: Actions clone `zigdanis/zigdanis-certificates` with a read-only
  deploy key there named "GrowingUp TestFlight (GitHub Actions)". Its private half is
  the `testflight` secret `MATCH_GIT_PRIVATE_KEY`; its public half is the repository
  variable `MATCH_GIT_DEPLOY_KEY`, which `setup cloud` (and every cloud command) checks
  against the repository's deploy keys. To rotate it, create an ed25519 pair in an
  owner-only temporary directory, add the public half as a read-only deploy key, then
  `gh secret set MATCH_GIT_PRIVATE_KEY --env testflight < key`,
  `gh variable set MATCH_GIT_DEPLOY_KEY --body "$(cut -d' ' -f1,2 key.pub)"`, delete
  the old deploy key and the temporary files.

## Continue or inspect a release

```sh
python3 scripts/testflight.py progress RUN_ID # read-only jobs/phase/build/Apple receipt; no workflow dispatch
scripts/testflight status local        # latest local release; or: status cloud
scripts/testflight resume local        # continue its exact version/build; or: resume cloud
scripts/testflight status local ID     # inspect a particular original release
scripts/testflight archive local       # reserve and archive/export without uploading
scripts/testflight update-notes local ID --notes /path/to/notes.json
```

Local logs, receipts, archives and IPAs are in
`~/Library/Application Support/GrowingUp/releases/`. Cloud archive-only output is
attached to its Actions run. Receipts are shared across executors so a release can
be resumed on the other executor with its original ID. After upload starts, resume
checks Apple visibility rather than sending the IPA again. Apple processing/Beta
App Review may delay tester access; a successful upload is not phone delivery.

Number allocation and upload claims use a short shared GitHub lock. An interrupted
lock fails with recovery instructions; verify its owner has stopped before removing
it. Never use `match nuke` or revoke certificates to force a release through.

Legacy `python3 scripts/testflight.py ready`, `preflight`,
`deploy VERSION SHA NOTES_JSON`, `status RUN_ID`, `resume RUN_ID` and
`notes RUN_ID NOTES_JSON` remain cloud-compatible for existing automation.
