#!/usr/bin/env python3
"""Apply the shared SwiftPM contract to this example."""
from pathlib import Path
import runpy

package = Path(__file__).resolve().parents[1]
contract = runpy.run_path(str(package.parent / "Scripts/manifest_contract.py"),
                          init_globals={"EXAMPLE": package.name})
if __name__ == "__main__":
    raise SystemExit(contract["main"]())
globals().update({key: value for key, value in contract.items() if not key.startswith("_")})
