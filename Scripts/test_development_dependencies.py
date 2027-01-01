"""Alpha contracts for the examples with focused manifest checks."""
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
URL = "https://github.com/SwiftTUI/swift-tui.git"
BRANCH = "1.0.0-dev"


class DevelopmentDependencies(unittest.TestCase):
    def test_focused_contracts(self):
        for name in ("mrkdwn", "csvui"):
            package = ROOT / name
            check = runpy.run_path(str(package / "Scripts/check_manifest_contract.py"))
            dump = json.loads(subprocess.check_output(
                ["swiftly", "run", "swift", "package", "dump-package"], cwd=package))
            lock = json.loads((package / "Package.resolved").read_text())
            check["validate_dump"](dump, None)
            check["validate_lock"](package)
            for identity in ("swift-tui", "swift-tui-core"):
                dependency = next(item["sourceControl"][0] for item in dump["dependencies"]
                                  if item["sourceControl"][0]["identity"] == identity)
                pin = next(p for p in lock["pins"] if p["identity"] == identity)
                with self.subTest(package=name, identity=identity), tempfile.TemporaryDirectory() as tmp:
                    directory = Path(tmp)
                    original = dependency["requirement"]
                    state = pin["state"]
                    prefix, number = state["version"].rsplit(".", 1)
                    other_alpha = f"{prefix}.{int(number) + 1}"
                    for kind, value in (("branch", "main"), ("revision", "abc"), ("branch", BRANCH),
                                        ("exact", other_alpha)):
                        dependency["requirement"] = {kind: [value]}
                        with self.assertRaises(check["ContractError"]):
                            check["validate_dump"](dump, None)
                        pin["state"] = {"revision": "a" * 40, kind: value}
                        (directory / "Package.resolved").write_text(json.dumps(lock))
                        with self.assertRaises(check["ContractError"]):
                            check["validate_lock"](directory)
                    dependency["requirement"] = original
                    pin["state"] = state
                    check["localize_manifest"](package / "Package.swift", directory / "local", ROOT)
                    self.assertEqual((directory / "local").read_text().count(".package(name:"), 2)

    def test_localize_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "examples"
            (source / "Scripts").mkdir(parents=True)
            script = source / "Scripts/localize_siblings.sh"
            script.write_bytes((ROOT / "Scripts/localize_siblings.sh").read_bytes())
            work = root / ".build" / "out"
            command = ["bash", str(script), "--work-dir", str(work), "--no-check"]
            for option in ("swift-tui", "core", "charts", "effects", "terminal-view"):
                sibling = root / option
                sibling.mkdir()
                (sibling / "Package.swift").write_text("")
                command.extend(["--" + option, str(sibling)])
            (root / "swift-tui/Package.swift").write_text(
                f'.package(url: "{URL[:-4]}-core.git", exact: "1.0.0-alpha.13", traits: coreTraits)')
            for kind, value in (("exact", "1.0.0-alpha.12"), ("branch", BRANCH), ("branch", "main"), ("revision", "abc")):
                (source / "Package.swift").write_text(
                    f'.package(url: "{URL}", {kind}: "{value}"),\n'
                    f'.package(url: "{URL[:-4]}-core.git", exact: "1.0.0-alpha.13"),\n'
                    f'.package(url: "{URL[:-4]}-charts.git", exact: "1.0.0-alpha.12"),\n'
                    f'.package(url: "{URL[:-4]}-effects.git", exact: "1.0.0-alpha.12"),\n'
                    f'.package(url: "{URL[:-4]}-terminal-view.git", exact: "1.0.0-alpha.12")')
                result = subprocess.run(command, capture_output=True, text=True)
                if kind == "exact":
                    self.assertEqual(result.returncode, 0, result.stderr)
                    launcher = (work / "swift-tui/Package.swift").read_text()
                    self.assertIn('traits: coreTraits)', launcher)
                    self.assertIn('.package(name: "swift-tui-core", path:', launcher)
                    manifest = (work / "swift-tui-examples/Package.swift").read_text()
                    for name in ("swift-tui", "swift-tui-core", "swift-tui-charts", "swift-tui-effects", "swift-tui-terminal-view"):
                        self.assertIn(f'.package(name: "{name}", path:', manifest)
                else:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("un-localized", result.stderr)


if __name__ == "__main__":
    unittest.main()
