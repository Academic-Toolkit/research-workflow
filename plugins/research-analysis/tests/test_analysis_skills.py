"""The plugin is registered in the marketplace, every skill is named after its directory and listed,
and each SKILL.md states the rules its spec requires.

spec-example: analysis-setup / registration of research-analysis
spec-example: analysis-setup / the two skills of the plugin
spec-example: analysis-setup / layer rows and stated rules
spec-example: references-to-md / stated rules of the conversion skill
"""
import json
import re
import unittest
from pathlib import Path

PLUGIN = Path(__file__).resolve().parent.parent
REPO = PLUGIN.parent.parent
SKILLS = PLUGIN / "skills"
README = PLUGIN / "README.md"
MANIFEST = PLUGIN / ".claude-plugin" / "plugin.json"
MARKETPLACE = REPO / ".claude-plugin" / "marketplace.json"
ROOT_README = REPO / "README.md"


def frontmatter(path: Path) -> dict[str, str]:
    text = path.read_text(encoding="utf-8")
    match = re.match(r"---\n(.*?)\n---\n", text, flags=re.S)
    if match is None:
        return {}
    fields: dict[str, str] = {}
    for line in match.group(1).splitlines():
        key, sep, value = line.partition(":")
        if sep and re.fullmatch(r"[a-z_-]+", key):
            fields[key] = value.strip()
    return fields


class PluginIsRegistered(unittest.TestCase):
    """spec-example: analysis-setup / registration of research-analysis"""

    def entry(self) -> dict:
        plugins = json.loads(MARKETPLACE.read_text(encoding="utf-8"))["plugins"]
        matches = [p for p in plugins if p.get("name") == "research-analysis"]
        self.assertEqual(len(matches), 1, "exactly one marketplace entry named research-analysis")
        return matches[0]

    def test_marketplace_entry_points_to_the_plugin(self) -> None:
        self.assertEqual(self.entry()["source"], "./plugins/research-analysis")

    def test_marketplace_version_equals_the_manifest_version(self) -> None:
        manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
        self.assertEqual(manifest["name"], "research-analysis")
        self.assertEqual(self.entry()["version"], manifest["version"])

    def test_root_readme_lists_the_plugin_and_its_install_command(self) -> None:
        text = ROOT_README.read_text(encoding="utf-8")
        self.assertIn("[`research-analysis`]", text)
        self.assertIn("/plugin install research-analysis@research-workflow", text)


class SkillsAreListed(unittest.TestCase):
    """spec-example: analysis-setup / the two skills of the plugin"""

    def test_the_plugin_has_both_skills(self) -> None:
        names = sorted(p.name for p in SKILLS.iterdir() if p.is_dir())
        self.assertEqual(names, ["analysis-setup", "references-to-md"])

    def test_each_skill_has_its_own_name_and_a_description(self) -> None:
        for directory in sorted(p for p in SKILLS.iterdir() if p.is_dir()):
            with self.subTest(skill=directory.name):
                fields = frontmatter(directory / "SKILL.md")
                self.assertEqual(fields.get("name"), directory.name)
                self.assertTrue(fields.get("description"))

    def test_the_readme_lists_each_skill(self) -> None:
        readme = README.read_text(encoding="utf-8")
        for directory in sorted(p for p in SKILLS.iterdir() if p.is_dir()):
            with self.subTest(skill=directory.name):
                self.assertIn(f"| `{directory.name}` |", readme)


class AnalysisSetupStatesItsRules(unittest.TestCase):
    """spec-example: analysis-setup / layer rows and stated rules"""

    def setUp(self) -> None:
        self.text = (SKILLS / "analysis-setup" / "SKILL.md").read_text(encoding="utf-8")

    def test_the_five_layers_in_order_and_no_other(self) -> None:
        rows = re.findall(r"(?m)^\| `data/([a-z_]+)/` \|", self.text)
        self.assertEqual(
            rows, ["rawdata", "raw_data", "staged_data", "transformed_data", "processed_data"]
        )

    def test_the_layer_list_is_closed(self) -> None:
        self.assertIn("封閉列舉", self.text)

    def test_the_checks_are_stated(self) -> None:
        for word in ("git diff", "BOM", "NFC"):
            with self.subTest(word=word):
                self.assertIn(word, self.text)

    def test_the_raw_data_and_excel_statements_are_present(self) -> None:
        for word in ("逐格複本", "`references/`", "不會自動刪", "公式"):
            with self.subTest(word=word):
                self.assertIn(word, self.text)

    def test_the_language_rule_is_stated(self) -> None:
        line = next(l for l in self.text.splitlines() if "範本的語言" in l)
        for language in ("R", "Swift", "Python"):
            with self.subTest(language=language):
                self.assertIn(language, line)



class ReferencesToMdStatesItsRules(unittest.TestCase):
    """spec-example: references-to-md / stated rules of the conversion skill"""

    def test_the_four_statements_are_present(self) -> None:
        text = (SKILLS / "references-to-md" / "SKILL.md").read_text(encoding="utf-8")
        for word in (".gitignore", "僅線上", "--use_llm", "OllamaService", "table_rows", "marker-pdf[full]", "SIP", "子資料夾"):
            with self.subTest(word=word):
                self.assertIn(word, text)

    def test_a_conflict_is_resolved_by_deleting_its_output_folder(self) -> None:
        text = (SKILLS / "references-to-md" / "SKILL.md").read_text(encoding="utf-8")
        lines = [l for l in text.splitlines() if "CONFLICT" in l and "references/md/<類別>/<主檔名>/" in l]
        self.assertTrue(lines)

    def test_the_report_step_is_skipped_only_when_every_row_is_ok(self) -> None:
        text = (SKILLS / "references-to-md" / "SKILL.md").read_text(encoding="utf-8")
        self.assertIn("報告每一列都是 `ok`", text)

    def test_the_plugin_readme_names_the_full_install(self) -> None:
        self.assertIn("marker-pdf[full]", (SKILLS.parent / "README.md").read_text(encoding="utf-8"))

    def test_a_replaced_source_is_explained_with_skip_existing(self) -> None:
        text = (SKILLS / "references-to-md" / "SKILL.md").read_text(encoding="utf-8")
        paragraph = next(line for line in text.splitlines() if "--skip_existing" in line and "刪掉" in line)
        self.assertTrue(paragraph)


if __name__ == "__main__":
    unittest.main()
