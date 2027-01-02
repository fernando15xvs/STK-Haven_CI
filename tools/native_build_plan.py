#!/usr/bin/env python3
"""Select expensive native artifact jobs without skipping product tests.

A fast run is allowed only after comparing the checked-out commit with its
event base. A manual run, [ci full], or uncertain comparison requests both.
"""
import json
import os
from pathlib import Path
import re
import subprocess
import sys
from typing import NamedTuple


class Plan(NamedTuple):
    android: bool
    ios: bool
    reason: str


RECIPE_PATHS = (
    ".github/workflows/flutter_ci.yml",
    "ci/public/flutter_ci.yml",
)
SHA = re.compile(r"[0-9a-f]{40}")
APP = "apps/app_mobile/"


def full(reason):
    return Plan(True, True, reason)


def classify_paths(paths):
    """Check the complete snapshot delta, including deleted/renamed files."""
    android = ios = False
    for path in paths:
        parts = path.split("/")
        mobile = path.startswith(APP)
        package = path.startswith("packages/")
        basename = parts[-1]
        if (path in ("pubspec.yaml", "pubspec.lock", ".flutter-version", ".fvmrc")
                or ((mobile or package)
                    and basename in ("pubspec.yaml", "pubspec.lock", ".fvmrc", ".flutter-version"))):
            android = ios = True
        elif (path.startswith(APP + "android/")
              or path.startswith(APP + "lib/platform/android/")
              or path == APP + "lib/main_android.dart"
              or path in ("ci/public/install_android_ndk_with_retry.sh",
                          "ci/public/maven_central_mirror.gradle")):
            android = True
        elif (path.startswith(APP + "ios/")
              or path.startswith(APP + "lib/platform/ios/")
              or path == APP + "lib/main_ios.dart"):
            ios = True
        elif (path.startswith(APP + "lib/platform/")
              or path.startswith(APP + "lib/core/platform/")
              or path == APP + "lib/main.dart"):
            android = ios = True
        elif package and "android" in parts[2:-1] and "test" not in parts:
            android = True
        elif package and ("ios" in parts[2:-1] or "darwin" in parts[2:-1]) and "test" not in parts:
            ios = True
        elif ((mobile or package) and "/lib/" in path
              and basename.endswith(".dart")
              and any(token in basename for token in
                      ("native_services", "method_channel", "event_channel",
                       "notification_permission", "platform_capabilities"))):
            android = ios = True
        elif (mobile or package) and basename.endswith(
                (".kt", ".java", ".gradle", ".gradle.kts", ".aar")):
            android = True
        elif (mobile or package) and basename.endswith(
                (".swift", ".m", ".mm", ".podspec", ".entitlements", ".xcconfig")):
            # macOS is outside the product CI scope.
            if "macos" not in parts:
                ios = True
    return android, ios


def recipe_sections(source):
    """Extract existing build recipes and shared env, not routing conditions.

    Workflow files intentionally use the repository's stable YAML layout.
    Unknown formatting is treated as uncertainty, never as permission to skip.
    """
    sections = {}
    env = re.search(r"(?m)^env:\s*\n(.*?)(?=^\S|\Z)", source, re.S | re.M)
    if env is None:
        raise ValueError("workflow environment missing")
    sections["env"] = env.group(1).strip()
    for job in ("android", "ios"):
        match = re.search(
            rf"(?ms)^  {job}:\s*\n(.*?)(?=^  [\w-]+:\s*$|\Z)",
            source,
        )
        if match is None:
            raise ValueError("native job missing")
        lines = match.group(1).splitlines()
        if not any(line == "    steps:" for line in lines):
            raise ValueError("native steps missing")
        # The two scheduling controls do not change the native recipe.
        sections[job] = "\n".join(
            line for line in lines
            if not re.match(r"^    (?:needs|if):", line)
        ).strip()
    return sections


def git(*args):
    return subprocess.run(
        ["git", *args], check=True, stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    ).stdout


def ensure_commit(sha):
    if not isinstance(sha, str) or not SHA.fullmatch(sha) or sha == "0" * 40:
        raise ValueError("invalid or missing event base")
    try:
        git("cat-file", "-e", sha + "^{commit}")
    except subprocess.CalledProcessError:
        # The checkout is shallow. Fetch only the event's base snapshot;
        # no merge-base or full repository history is necessary.
        git("fetch", "--no-tags", "--depth=1", "origin", sha)
        git("cat-file", "-e", sha + "^{commit}")


def event_base(event_name, event):
    if event_name == "push":
        return event.get("before")
    if event_name == "pull_request":
        return event.get("pull_request", {}).get("base", {}).get("sha")
    return None


def select(event_name, event, expected_head=None):
    if event_name == "workflow_dispatch":
        return full("manual full validation")
    if event_name not in ("push", "pull_request"):
        return full("unrecognized event; conservative full validation")
    try:
        head = git("rev-parse", "HEAD").decode("ascii").strip()
        if not SHA.fullmatch(head) or (expected_head and expected_head != head):
            return full("checkout identity uncertain")
        message = git("log", "-1", "--format=%B", head).decode("utf-8", errors="replace")
        if "[ci full]" in message.lower():
            return full("explicit [ci full] marker")
        # Pull requests check out a synthetic merge commit, not necessarily
        # the contributor commit that requested full validation. The PR title
        # is an explicit, event-scoped request and can only enable more jobs.
        if event_name == "pull_request":
            title = event.get("pull_request", {}).get("title", "")
            if not isinstance(title, str):
                return full("pull request title uncertain")
            if "[ci full]" in title.lower():
                return full("explicit [ci full] pull request title")
        # PR uses the actual checked-out merge snapshot vs the event's base.
        # Push uses before vs after even for multi-commit/force pushes.
        base = event_base(event_name, event)
        ensure_commit(base)
        raw = git("diff", "--name-only", "-z", "--no-renames", base, head, "--")
        paths = [os.fsdecode(p) for p in raw.split(b"\0") if p]
        android, ios = classify_paths(paths)
        for path in RECIPE_PATHS:
            if path not in paths:
                continue
            old = recipe_sections(git("show", f"{base}:{path}").decode("utf-8"))
            new = recipe_sections(git("show", f"{head}:{path}").decode("utf-8"))
            if old["env"] != new["env"]:
                android = ios = True
            android |= old["android"] != new["android"]
            ios |= old["ios"] != new["ios"]
        return Plan(android, ios, "native configuration changed" if android or ios
                    else "no native configuration changed; artifacts deferred")
    except (OSError, ValueError, TypeError, AttributeError, subprocess.CalledProcessError):
        return full("could not verify base/delta/recipe; conservative full validation")


def main():
    try:
        event = json.loads(Path(os.environ["GITHUB_EVENT_PATH"]).read_text(encoding="utf-8"))
        plan = select(os.environ.get("GITHUB_EVENT_NAME", ""), event,
                      os.environ.get("GITHUB_SHA"))
    except (KeyError, OSError, ValueError, TypeError):
        plan = full("event metadata unavailable; conservative full validation")
    # Missing output destination is a real job failure (not a green bypass).
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as out:
        out.write(f"android={str(plan.android).lower()}\nios={str(plan.ios).lower()}\n")
    summary = (
        "## Native artifact validation\n\n"
        f"- Android: {'required' if plan.android else 'deferred'}\n"
        f"- iOS: {'required' if plan.ios else 'deferred'}\n"
        f"- Decision: {plan.reason}\n"
        "- Core, Mobile, snapshot parity and existing automatic QA remain required.\n"
        "- A deferred artifact is **not** an executed build. Final validation "
        "requires both native jobs on the final snapshot.\n"
    )
    print(summary)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as out:
            out.write(summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
