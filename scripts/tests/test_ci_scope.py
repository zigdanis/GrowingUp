import contextlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch


SCRIPT = Path(__file__).resolve().parents[1] / "ci-scope.py"
SPEC = importlib.util.spec_from_file_location("ci_scope", SCRIPT)
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)
# The developer's own git settings, such as commit signing, must not reach the fixture repositories.
ENVIRONMENT = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1",
               "GIT_AUTHOR_NAME": "Fixture", "GIT_AUTHOR_EMAIL": "fixture@example.invalid",
               "GIT_COMMITTER_NAME": "Fixture", "GIT_COMMITTER_EMAIL": "fixture@example.invalid"}


class ScopeRuleTests(unittest.TestCase):
    def test_app_assets_project_packages_tests_harness_workflows_and_unknown_paths_need_ios(self):
        for path in ("Core/Person.swift", "GrowingUp/Assets.xcassets/icon.png", "GrowingUp.xcodeproj/project.pbxproj",
                     "GrowingUp.xcodeproj/xcshareddata/swiftpm/Package.resolved", "GrowingUpTests/PersonTests.swift",
                     "GrowingUpUITests/JourneyTests.swift", "scripts/run-ui-journeys.sh",
                     "scripts/run-local-app-store-screenshots.py", "scripts/ci-scope.py", "scripts/tests/test_ci_scope.py",
                     ".github/workflows/ci.yml", "docs/app-store-demo-photos/baby-girl.png", "unknown/tool.py",
                     "marketing/app-store/screenshots/new.swift", "Gemfile", ".swiftlint.yml"):
            with self.subTest(path=path):
                self.assertTrue(MODULE.ios_required([path]))

    def test_pull_requests_run_release_tools_only_for_release_inputs(self):
        for path, expected in (("fastlane/Fastfile", True), ("Gemfile.lock", True),
                               ("GrowingUp.xcodeproj/project.pbxproj", True), ("scripts/testflight.py", True),
                               ("scripts/testflight-ci-gate.py", True), (".github/workflows/ci.yml", True),
                               ("GrowingUp/Supporting Files/Info.plist", True), ("Widget/Widget.entitlements", True),
                               ("GrowingUp/App.swift", False), ("Core/Person.swift", False), ("docs/guide.md", False),
                               ("scripts/app-store-metadata.py", False)):
            with self.subTest(path=path):
                self.assertEqual(MODULE.release_required("pull_request", [path]), expected)

    def test_ui_journeys_require_manual_event_and_explicit_request(self):
        for event in ("pull_request", "push", "workflow_dispatch", "unknown"):
            for requested in (False, True):
                with self.subTest(event=event, requested=requested):
                    self.assertEqual(MODULE.ui_required(event, requested), event == "workflow_dispatch" and requested)


class CIScopeTests(unittest.TestCase):
    """The command line over real git history."""

    def setUp(self):
        self.directory = tempfile.TemporaryDirectory(prefix="growingup-ci-scope-")
        self.addCleanup(self.directory.cleanup)
        self.root = Path(self.directory.name)
        self.addCleanup(os.chdir, os.getcwd())
        os.chdir(self.root)
        self.git("init", "-q")
        for path in ("scripts/app-store-metadata.py", "scripts/tests/test_app_store_metadata.py",
                     "GrowingUp/App.swift", "docs/guide.md"):
            self.write(path, "base\n")
        self.base = self.commit()

    def git(self, *args):
        return subprocess.run(["git", *args], cwd=self.root, env=ENVIRONMENT, check=True, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE).stdout.decode().strip()

    def write(self, path, content="changed\n"):
        file = self.root / path
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(content)

    def commit(self):
        self.git("add", ".")
        self.git("commit", "-qm", "fixture")
        return self.git("rev-parse", "HEAD")

    def outputs(self, event="pull_request", base=None, head=None, requested=False):
        command = [str(SCRIPT), "--event", event,
                   "--base", self.base if base is None else base,
                   "--head", self.git("rev-parse", "HEAD") if head is None else head]
        if requested:
            command.append("--run-duo-ui-tests")
        # In-process: these tests classify dozens of commits, and an interpreter start for each took most of the time.
        with patch.object(sys, "argv", command), contextlib.redirect_stdout(io.StringIO()) as output:
            MODULE.main()
        return output.getvalue().splitlines()

    def classify(self, event="pull_request", base=None, head=None):
        return self.outputs(event, base, head)[0]

    def classify_release(self, event="pull_request", base=None, head=None):
        return self.outputs(event, base, head)[2]

    def test_uploader_tests_docs_and_committed_screenshots_need_only_tool_checks(self):
        for path in ("scripts/app-store-metadata.py", "scripts/tests/test_app_store_metadata.py",
                     "docs/guide.md", "docs/app-store-screenshots-preview.html", "docs/releases/notes.json",
                     "marketing/app-store/screenshots/ru/01-mia.png", "marketing/app-store/screenshots/source.json",
                     ".agents/skills/full-send/SKILL.md", ".agents/skills/full-send/agents/openai.yaml",
                     ".macroscope/correctness/correctness.md", ".coderabbit.yaml", "AGENTS.md"):
            self.write(path)
        self.commit()
        for event in ("pull_request", "push"):
            with self.subTest(event=event):
                self.assertEqual(self.classify(event), "ios_required=false")
        self.assertEqual(self.classify_release("pull_request"), "release_required=false")

    def test_both_sides_of_renames_are_classified(self):
        for old, new in (("GrowingUp/App.swift", "docs/archived.md"), ("docs/guide.md", "GrowingUp/New.swift")):
            with self.subTest(old=old, new=new):
                self.git("reset", "--hard", self.base)
                self.git("mv", old, new)
                self.commit()
                self.assertEqual(self.classify(), "ios_required=true")

    def test_docs_rename_stays_on_tool_checks(self):
        self.git("mv", "docs/guide.md", "docs/renamed guide.md")
        self.commit()
        self.assertEqual(self.classify(), "ios_required=false")

    def test_manual_unknown_events_missing_or_zero_base_and_unreadable_refs_need_ios(self):
        self.write("scripts/app-store-metadata.py")
        self.commit()
        for event, base in (("workflow_dispatch", self.base), ("unknown", self.base),
                            ("push", ""), ("push", "0" * 40), ("push", "f" * 40)):
            with self.subTest(event=event, base=base):
                self.assertEqual(self.classify(event, base), "ios_required=true")

    def test_pr_compares_branch_changes_and_push_compares_exact_commits(self):
        self.git("checkout", "-qb", "tooling")
        self.write("scripts/app-store-metadata.py")
        head = self.commit()
        self.git("checkout", "--detach", self.base)
        self.write("GrowingUp/App.swift")
        base_tip = self.commit()
        self.assertEqual(self.classify("pull_request", base_tip, head), "ios_required=false")
        self.assertEqual(self.classify("push", base_tip, head), "ios_required=true")

    def test_manual_run_starts_ui_journeys_only_with_the_flag(self):
        for requested in (False, True):
            self.assertEqual(self.outputs("workflow_dispatch", base="", requested=requested)[1],
                             f"ui_required={str(requested).lower()}")

    def test_pushes_manual_runs_and_untrusted_diffs_always_run_release_tools(self):
        self.write("GrowingUp/App.swift")
        self.commit()
        for event, base in (("push", None), ("workflow_dispatch", None), ("pull_request", ""), ("pull_request", "f" * 40)):
            with self.subTest(event=event, base=base):
                self.assertEqual(self.classify_release(event, base), "release_required=true")

    def test_command_line_prints_every_scope(self):
        self.write("docs/guide.md")
        result = subprocess.run([sys.executable, str(SCRIPT), "--event", "pull_request", "--base", self.base,
                                 "--head", self.commit()], cwd=self.root, check=True, stdout=subprocess.PIPE)
        self.assertEqual(result.stdout.decode().splitlines(),
                         ["ios_required=false", "ui_required=false", "release_required=false"])

    def test_empty_diff_fails_closed(self):
        self.assertEqual(self.classify(), "ios_required=true")


if __name__ == "__main__":
    unittest.main()
