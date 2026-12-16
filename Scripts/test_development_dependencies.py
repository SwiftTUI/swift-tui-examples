"""Development-branch contracts for the examples with focused manifest checks."""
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
            dependency = next(item["sourceControl"][0] for item in dump["dependencies"]
                              if item["sourceControl"][0]["identity"] == "swift-tui")
            pin = next(p for p in lock["pins"] if p["identity"] == "swift-tui")
            with self.subTest(package=name), tempfile.TemporaryDirectory() as tmp:
                directory = Path(tmp)
                for kind, value in (("branch", "main"), ("revision", "abc"), ("branch", BRANCH)):
                    dependency["requirement"] = {kind: [value]}
                    source = directory / "Package.swift"
                    source.write_text(f'.package(url: "{URL}", {kind}: "{value}")')
                    def localize():
                        check["localize_manifest"](source, directory / "local", ROOT)

                    if value != BRANCH:
                        with self.assertRaises(check["ContractError"]):
                            check["validate_dump"](dump, None)
                        with self.assertRaises(check["ContractError"]):
                            localize()
                        continue
                    check["validate_dump"](dump, None)
                    localize()
                    self.assertIn('path:', (directory / "local").read_text())
                for branch in ("main", BRANCH):
                    pin["state"] = {"revision": "a" * 40, "branch": branch}
                    (directory / "Package.resolved").write_text(json.dumps(lock))
                    if branch == BRANCH:
                        check["validate_lock"](directory, True)
                    else:
                        with self.assertRaises(check["ContractError"]):
                            check["validate_lock"](directory, True)

    def test_localize_copy(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            source = root / "examples"
            (source / "Scripts").mkdir(parents=True)
            script = source / "Scripts/localize_siblings.sh"
            script.write_bytes((ROOT / "Scripts/localize_siblings.sh").read_bytes())
            work = root / ".build" / "out"
            command = ["bash", str(script), "--work-dir", str(work), "--no-check"]
            for option in ("swift-tui", "charts", "terminal-view"):
                sibling = root / option
                sibling.mkdir()
                (sibling / "Package.swift").write_text("")
                command.extend(["--" + option, str(sibling)])
            for kind, value in (("branch", BRANCH), ("branch", "main"), ("revision", "abc")):
                (source / "Package.swift").write_text(
                    f'.package(url: "{URL}", {kind}: "{value}"),\n'
                    f'.package(url: "{URL[:-4]}-charts.git", branch: "{BRANCH}"),\n'
                    f'.package(url: "{URL[:-4]}-terminal-view.git", branch: "{BRANCH}")')
                result = subprocess.run(command, capture_output=True, text=True)
                if value == BRANCH:
                    self.assertEqual(result.returncode, 0, result.stderr)
                    manifest = (work / "swift-tui-examples/Package.swift").read_text()
                    for name in ("swift-tui", "swift-tui-charts", "swift-tui-terminal-view"):
                        self.assertIn(f'.package(name: "{name}", path:', manifest)
                else:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertIn("un-localized", result.stderr)


if __name__ == "__main__":
    unittest.main()
