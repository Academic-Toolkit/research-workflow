"""The plugin is registered in the marketplace, and every skill is named after its directory and listed.

spec-example: analysis-setup / registration of research-analysis
spec-example: analysis-setup / the two skills of the plugin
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


if __name__ == "__main__":
    unittest.main()
