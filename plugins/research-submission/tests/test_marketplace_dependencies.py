"""Tests for scripts/check_marketplace.py (capability marketplace-dependencies).

Each test carries a `spec-example:` marker naming the Example it checks.
The fragments use the invented marketplaces `m` and `other`.
"""
import importlib.util
import json
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
REPO = PLUGIN.parent.parent
SCRIPT = PLUGIN / "scripts" / "check_marketplace.py"
README_ROOT = REPO / "README.md"
README_PLUGIN = PLUGIN / "README.md"

REGISTER = "/plugin marketplace add PsychQuantHsu/propositions-projects"
INSTALL = "/plugin install research-submission@research-workflow"
# A version range in any of its forms: an operator followed by a number, or a number that ends in `.x`.
VERSION_RANGE = re.compile(r"(?:[\^~<>]=?|=)\s*v?\d|\d\.x")

_checker = None


def checker():
    """Load the script when a test needs it, so a missing script fails each test by itself."""
    global _checker
    if _checker is None:
        spec = importlib.util.spec_from_file_location("check_marketplace", SCRIPT)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        _checker = module
    return _checker


def market(deps, allow=None, version=None):
    """Hosting marketplace `m` with one plugin entry `a` that declares `deps`."""
    entry = {"name": "a", "source": "./plugins/a"}
    if deps is not None:
        entry["dependencies"] = deps
    if version is not None:
        entry["version"] = version
    mk = {"name": "m", "plugins": [entry]}
    if allow is not None:
        mk["allowCrossMarketplaceDependenciesOn"] = allow
    return mk


def write_root(root, mk, manifest=None):
    (root / ".claude-plugin").mkdir(parents=True)
    (root / ".claude-plugin" / "marketplace.json").write_text(json.dumps(mk), encoding="utf-8")
    plugin_dir = root / "plugins" / "a" / ".claude-plugin"
    plugin_dir.mkdir(parents=True)
    (plugin_dir / "plugin.json").write_text(json.dumps(manifest or {"name": "a"}), encoding="utf-8")


def run_script(root):
    return subprocess.run([sys.executable, str(SCRIPT), "--root", str(root)],
                          capture_output=True, text=True, timeout=60)


class AllowlistRule(unittest.TestCase):
    def test_allowlist_rule(self):
        # spec-example: marketplace-dependencies / allowlist rule
        other = {"name": "x", "marketplace": "other"}
        rows = [
            (other, None, 1, "other"),
            (other, ["other"], 0, ""),
            (other, ["unrelated"], 1, "other"),
            ({"name": "x", "marketplace": "m"}, None, 0, ""),
            ({"name": "x"}, None, 0, ""),
        ]
        for dep, allow, count, names in rows:
            with self.subTest(dep=dep, allow=allow):
                found = checker().violations(market([dep], allow), {})
                self.assertEqual(len(found), count, found)
                if count:
                    self.assertIn(names, found[0])
                    self.assertTrue(found[0].startswith("a:"), found[0])
                    self.assertIn("x", found[0])

    def test_string_and_object_forms(self):
        # spec-example: marketplace-dependencies / string and object forms
        rows = [
            ("x@other", None, 1, "other"),
            ({"name": "x", "marketplace": "other"}, None, 1, "other"),
            ("x@other", ["other"], 0, ""),
            ("x", None, 0, ""),
            ("x@m", None, 0, ""),
        ]
        for dep, allow, count, names in rows:
            with self.subTest(dep=dep, allow=allow):
                found = checker().violations(market([dep], allow), {})
                self.assertEqual(len(found), count, found)
                if count:
                    self.assertIn(names, found[0])
                    self.assertTrue(found[0].startswith("a:"), found[0])


class AllowlistType(unittest.TestCase):
    def test_allowlist_type(self):
        # spec-example: marketplace-dependencies / allowlist type
        other = {"name": "x", "marketplace": "other"}
        rows = [
            ("other", 2),
            (["other", 1], 2),
            ([], 1),
            (["other"], 0),
        ]
        for allow, count in rows:
            with self.subTest(allow=allow):
                found = checker().violations(market([other], allow), {})
                self.assertEqual(len(found), count, found)
                if count == 2:
                    self.assertEqual(sum(v.startswith("marketplace.json:") and "allowCrossMarketplaceDependenciesOn" in v
                                         for v in found), 1, found)
                    self.assertEqual(sum(v.startswith("a:") and "other" in v for v in found), 1, found)
                if count == 1:
                    self.assertTrue(found[0].startswith("a:") and "other" in found[0], found)


class DeclarationSite(unittest.TestCase):
    def test_declaration_site(self):
        # spec-example: marketplace-dependencies / declaration site
        rows = [
            (["x@other"], 1),
            ([{"name": "x", "marketplace": "other"}], 1),
            (["x"], 0),
            ([{"name": "x", "version": "^1.0"}], 0),
            (None, 0),
        ]
        for deps, count in rows:
            with self.subTest(deps=deps):
                manifest = {"name": "a"}
                if deps is not None:
                    manifest["dependencies"] = deps
                found = checker().violations(market(None, allow=["other"]), {"a": manifest})
                self.assertEqual(len(found), count, found)
                if count:
                    self.assertTrue(found[0].startswith("a:"), found[0])
                    self.assertIn("marketplace entry", found[0])


class VersionAgreement(unittest.TestCase):
    def test_version_agreement(self):
        # spec-example: marketplace-dependencies / version agreement
        rows = [
            ("0.10.0", "0.10.0", 0),
            ("0.10.0", "0.9.0", 1),
            (None, "0.9.0", 0),
        ]
        for manifest_version, entry_version, count in rows:
            with self.subTest(manifest=manifest_version, entry=entry_version):
                manifest = {"name": "a"}
                if manifest_version is not None:
                    manifest["version"] = manifest_version
                found = checker().violations(market(None, version=entry_version), {"a": manifest})
                self.assertEqual(len(found), count, found)
                if count:
                    self.assertIn("0.10.0", found[0])
                    self.assertIn("0.9.0", found[0])


class ExitStatus(unittest.TestCase):
    def test_exit_status(self):
        # spec-example: marketplace-dependencies / exit status
        other = {"name": "x", "marketplace": "other"}
        rows = [
            (market([other]), 1, True),
            (market([other], allow=["other"]), 0, False),
            (market(None), 0, False),
        ]
        for mk, status, prints in rows:
            with self.subTest(status=status, prints=prints):
                with tempfile.TemporaryDirectory() as tmp:
                    write_root(Path(tmp), mk)
                    result = run_script(tmp)
                lines = [line for line in result.stdout.splitlines() if line.strip()]
                self.assertEqual(result.returncode, status, result.stdout + result.stderr)
                if prints:
                    self.assertEqual(len(lines), 1, lines)
                    self.assertIn("other", lines[0])
                else:
                    self.assertEqual(lines, [])

    def test_unreadable_input_exits_2(self):
        # spec-example: marketplace-dependencies / exit status
        def missing(root):
            root.mkdir(exist_ok=True)

        def not_json(root):
            write_root(root, market(None))
            (root / ".claude-plugin" / "marketplace.json").write_text("{not json", encoding="utf-8")

        def plugins_hold_a_string(root):
            write_root(root, {"name": "m", "plugins": ["a"]})

        def manifest_dependencies_string(root):
            write_root(root, market(None), {"name": "a", "dependencies": "x@other"})

        def entry_name_is_a_list(root):
            write_root(root, {"name": "m", "plugins": [{"name": ["a"], "source": "./plugins/a"}]})

        def nested_too_deep(root):
            write_root(root, market(None))
            (root / ".claude-plugin" / "marketplace.json").write_text("[" * 100000 + "]" * 100000, encoding="utf-8")

        for label, build in (("no marketplace.json", missing), ("not JSON", not_json),
                             ("plugins holds a string", plugins_hold_a_string),
                             ("plugin.json dependencies is a string", manifest_dependencies_string),
                             ("entry name is a list", entry_name_is_a_list),
                             ("nested too deep", nested_too_deep)):
            with self.subTest(root=label):
                with tempfile.TemporaryDirectory() as tmp:
                    build(Path(tmp))
                    result = run_script(tmp)
                self.assertEqual(result.returncode, 2, result.stdout + result.stderr)
                self.assertEqual(result.stdout.strip(), "", result.stdout)
                self.assertNotEqual(result.stderr.strip(), "")
                self.assertNotIn("Traceback", result.stderr)


    def test_missing_plugin_json_is_skipped(self):
        # spec-example: marketplace-dependencies / exit status
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / ".claude-plugin").mkdir(parents=True)
            (root / ".claude-plugin" / "marketplace.json").write_text(
                json.dumps({"name": "m", "plugins": [{"name": "a", "source": "./plugins/missing", "version": "1.0.0"}]}),
                encoding="utf-8")
            result = run_script(tmp)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout.strip(), "")


class BundledMarketplace(unittest.TestCase):
    def test_bundled_marketplace_declaration(self):
        # spec-example: marketplace-dependencies / bundled marketplace declaration
        mk = json.loads((REPO / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
        self.assertIn("propositions-projects", mk.get("allowCrossMarketplaceDependenciesOn", []))
        entry = next(p for p in mk["plugins"] if p["name"] == "research-submission")
        listed = entry.get("dependencies", [])
        self.assertEqual(len(listed), 2, listed)
        self.assertTrue(all(isinstance(d, dict) for d in listed), listed)
        deps = {d["name"]: d for d in listed}
        self.assertEqual(set(deps), {"flow", "propositions"})
        self.assertEqual({k: v.get("marketplace") for k, v in deps.items()},
                         {"flow": "propositions-projects", "propositions": "propositions-projects"})
        for name, dep in deps.items():
            self.assertNotIn("version", dep, f"{name}: a range in a marketplace entry has no effect (issue 49)")
        manifest = json.loads((PLUGIN / ".claude-plugin" / "plugin.json").read_text(encoding="utf-8"))
        self.assertNotIn("dependencies", manifest)
        result = run_script(REPO)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class InstallSection(unittest.TestCase):
    def test_install_section(self):
        # spec-example: marketplace-dependencies / install section
        for path in (README_ROOT, README_PLUGIN):
            with self.subTest(file=path.name if path == README_ROOT else "plugin README"):
                text = path.read_text(encoding="utf-8")
                self.assertIn(REGISTER, text)
                sentences = [s for line in text.splitlines() for s in line.split("。") if "v2.1.319" in s]
                self.assertTrue(sentences, "no sentence names v2.1.319")
                self.assertTrue(all("更新" in s for s in sentences), sentences)
        text = README_ROOT.read_text(encoding="utf-8")
        self.assertIn(INSTALL, text)
        self.assertLess(text.index(REGISTER), text.index(INSTALL))


class PreinstalledNote(unittest.TestCase):
    def test_preinstalled_note(self):
        # spec-example: marketplace-dependencies / pre-installed dependencies note
        label = "**已經自己裝了 flow 或 propositions**"
        for path in (README_ROOT, README_PLUGIN):
            with self.subTest(file=path.name if path == README_ROOT else "plugin README"):
                text = path.read_text(encoding="utf-8")
                paragraph = next((p for p in text.split("\n\n") if p.startswith(label)), None)
                self.assertIsNotNone(paragraph, "no paragraph begins with the label")
                for sentence in ("在同一個 scope 的依賴，安裝 `research-submission` 時直接沿用，不會另外再裝一份",
                                 "還沒裝的依賴，裝的是 `propositions-projects` 目前的版本。",
                                 "`research-submission` 沒有限制依賴的版本，這兩個 plugin 可以照常更新。"):
                    self.assertIn(sentence, paragraph)
                self.assertIsNone(VERSION_RANGE.search(paragraph), paragraph)
                self.assertNotIn("超出範圍", text)


class NoVersionRangeNote(unittest.TestCase):
    def test_no_version_range_note(self):
        # spec-example: marketplace-dependencies / no version range note
        lines = [line.rstrip() for line in README_ROOT.read_text(encoding="utf-8").splitlines()]
        heading = "### 維護：依賴的版本"
        self.assertIn(heading, lines)
        self.assertNotIn("### 維護：依賴的版本範圍", lines)
        section = lines[lines.index(heading) + 1:]
        section = section[:next((i for i, line in enumerate(section) if line.startswith("#")), len(section))]
        text = "\n".join(section)
        for item in ("`research-submission` 沒有設 `flow` 與 `propositions` 的版本範圍：還沒裝的，裝的是 `propositions-projects` "
                     "目前的版本；已經裝好的，沿用原本的版本。這是刻意的", "#49", "2.1.353"):
            self.assertIn(item, text)
        for start in ("- 範圍寫在 `.claude-plugin/marketplace.json` 的條目裡沒有作用",
                      "- 範圍寫在 `plugin.json` 才有作用，但也會限制使用者自己裝的 `flow` 與 `propositions`",
                      "1. 用出問題的那一版依賴，在隔離的設定目錄",
                      "2. 同時升 `.claude-plugin/marketplace.json` 條目與 `plugins/research-submission/.claude-plugin/plugin.json` 的版本",
                      "3. 跑 `python3 plugins/research-submission/scripts/check_marketplace.py` 與 "
                      "`python3 -m unittest discover -s plugins/research-submission/tests`",
                      "4. 在發版說明請使用者一起更新 `flow` 與 `propositions`：更新 `research-submission` 不會連帶更新已經裝好的依賴"):
            self.assertTrue(any(line.startswith(start) for line in section), f"no line begins with: {start}")
        self.assertNotIn("放寬", text)


class CheckerInvocation(unittest.TestCase):
    def test_checker_invocation(self):
        # spec-example: marketplace-dependencies / checker invocation
        text = README_PLUGIN.read_text(encoding="utf-8")
        self.assertIn("python3 plugins/research-submission/scripts/check_marketplace.py", text)
        self.assertNotIn("${CLAUDE_PLUGIN_ROOT}/scripts/check_marketplace.py", text)


if __name__ == "__main__":
    unittest.main()
