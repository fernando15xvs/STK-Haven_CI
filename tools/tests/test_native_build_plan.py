import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import native_build_plan as plan


class NativeBuildPlanTest(unittest.TestCase):
    def test_normal_dart_and_ci_manifest_defer_artifacts(self):
        self.assertEqual(plan.classify_paths([
            "packages/core/lib/domain/models/workout_session.dart",
            "apps/app_mobile/lib/features/workout/presentation/page.dart",
            "ci/public/product_snapshot.json",
            "tools/native_build_plan.py",
        ]), (False, False))

    def test_android_and_ios_changes_run_only_affected_platform(self):
        cases = (
            ("apps/app_mobile/android/app/src/main/AndroidManifest.xml", (True, False)),
            ("apps/app_mobile/ios/Runner/Info.plist", (False, True)),
            ("apps/app_mobile/lib/main_android.dart", (True, False)),
            ("apps/app_mobile/lib/platform/ios/ios_platform_services.dart", (False, True)),
            ("packages/plugin/android/src/main/Plugin.kt", (True, False)),
            ("packages/plugin/ios/Plugin.swift", (False, True)),
            ("ci/public/install_android_ndk_with_retry.sh", (True, False)),
        )
        for path, expected in cases:
            with self.subTest(path=path):
                self.assertEqual(plan.classify_paths([path]), expected)

    def test_shared_dependencies_and_native_bridge_require_both(self):
        for path in (
            "pubspec.lock", "pubspec.yaml", "packages/core/pubspec.yaml",
            "apps/app_mobile/pubspec.yaml",
            "apps/app_mobile/lib/platform/reminders/mobile_notification_permission.dart",
            "packages/core/lib/features/workout/application/workout_native_services_port.dart",
        ):
            with self.subTest(path=path):
                self.assertEqual(plan.classify_paths([path]), (True, True))

    def test_manual_and_unknown_events_fail_open_to_full(self):
        for event in ("workflow_dispatch", "schedule"):
            self.assertEqual(plan.select(event, {})[:2], (True, True))

    def test_missing_or_unavailable_base_runs_both(self):
        head = "a" * 40
        with patch.object(plan, "git", side_effect=[head.encode(), b"normal"]):
            self.assertEqual(plan.select("push", {"before": "0" * 40})[:2],
                             (True, True))

    def test_explicit_marker_runs_both_without_diff(self):
        head = "a" * 40
        with patch.object(plan, "git", side_effect=[head.encode(), b"ci: final [ci full]"]):
            self.assertEqual(plan.select("push", {})[:2], (True, True))

    def test_pr_title_requests_full_even_on_synthetic_merge(self):
        head = "a" * 40
        event = {"pull_request": {"title": "Final validation [CI FULL]",
                                  "base": {"sha": "b" * 40}}}
        with patch.object(plan, "git", side_effect=[head.encode(), b"Merge PR"]) as git:
            self.assertEqual(plan.select("pull_request", event, head),
                             plan.full("explicit [ci full] pull request title"))
            self.assertEqual(git.call_count, 2)

    def test_recipe_routing_changes_are_not_native_recipe_changes(self):
        original = """name: CI
env:
  FLUTTER_VERSION: "3.38.9"
jobs:
  android:
    name: Android
    runs-on: ubuntu-latest
    steps:
      - run: flutter build apk
  ios:
    name: iOS
    runs-on: macos-latest
    steps:
      - run: flutter build ios
"""
        routed = original.replace("    name: Android\n",
            "    name: Android\n    needs: native-build-plan\n    if: conditional\n")
        self.assertEqual(plan.recipe_sections(original), plan.recipe_sections(routed))
        changed = routed.replace("flutter build apk", "flutter build apk --release")
        self.assertNotEqual(plan.recipe_sections(original)["android"],
                            plan.recipe_sections(changed)["android"])
        self.assertEqual(plan.recipe_sections(original)["ios"],
                         plan.recipe_sections(changed)["ios"])
        changed_env = original.replace("3.38.9", "3.38.10")
        self.assertNotEqual(plan.recipe_sections(original)["env"],
                            plan.recipe_sections(changed_env)["env"])
        with self.assertRaises(ValueError):
            plan.recipe_sections("jobs:\n  android:\n    steps: []\n")

    def test_push_delta_includes_earlier_commits_and_deletions(self):
        with tempfile.TemporaryDirectory() as folder:
            previous = os.getcwd()
            os.chdir(folder)
            try:
                subprocess.run(["git", "init", "-q"], check=True)
                subprocess.run(["git", "config", "user.name", "CI test"], check=True)
                subprocess.run(["git", "config", "user.email", "ci@example.invalid"], check=True)
                android = Path("apps/app_mobile/android/app/build.gradle")
                android.parent.mkdir(parents=True)
                android.write_text("old", encoding="utf-8")
                Path("README.md").write_text("initial", encoding="utf-8")
                subprocess.run(["git", "add", "."], check=True)
                subprocess.run(["git", "commit", "-qm", "initial"], check=True)
                base = plan.git("rev-parse", "HEAD").decode().strip()
                android.unlink()
                subprocess.run(["git", "add", "-A"], check=True)
                subprocess.run(["git", "commit", "-qm", "native deletion"], check=True)
                Path("README.md").write_text("final", encoding="utf-8")
                subprocess.run(["git", "commit", "-qam", "docs"], check=True)
                self.assertEqual(plan.select("push", {"before": base})[:2], (True, False))
                self.assertEqual(plan.select("pull_request", {
                    "pull_request": {"base": {"sha": base}}})[:2], (True, False))
            finally:
                os.chdir(previous)


if __name__ == "__main__":
    unittest.main()
