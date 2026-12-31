"""Packs lazbis as a Hailstone add-on, with the hailstone-client checkout's tools/make_addon.py.

  python tools/make_hailstone_addon.py --client <hailstone-client> --out <release folder>

The release is not signed. Hailstone pins the key of an add-on's first signed version, so sign from the first release on
or not at all (docs/addons.md of hailstone-client).
"""
import argparse
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FILES = ["init.lua", "bis.lua", "spells.lua", "bisclient.lua", "itemids.lua", "bis.png", "icon_lazbis.png",
         "LICENSE", "README.md", "CHANGELOG"]

ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
ap.add_argument("--client", required=True)
ap.add_argument("--out", required=True)
a = ap.parse_args()

version = re.search(r"version = '([^']+)'", (ROOT / "init.lua").read_text(encoding="utf-8")).group(1)
with tempfile.TemporaryDirectory(prefix="lazbis-addon-") as tmp:
    stage = Path(tmp) / "lazbis"
    stage.mkdir()
    for name in FILES:
        shutil.copy(ROOT / name, stage / name)
    sys.exit(subprocess.run([
        sys.executable, str(Path(a.client) / "tools" / "make_addon.py"), "--name", "lazbis", "--kind", "script",
        "--version", version,
        # chat announces who needs an item, web opens the Links tab's pages, actions opens an item's window
        "--caps", "read,commands,events,chat,actions,web,ui",
        "--required-tlos", "Me,Zone,EverQuest,FindItem,FindItemCount,FindItemBank,FindItemBankCount,InvSlot,Hailstone",
        "--suggested-tlos", "Group,Raid,Window,Plugin,MacroQuest",
        "--ingame", "/lua run lazbis 0 dumpinv",
        "--dir", str(stage), "--title", "Lazarus BIS", "--author", "aquietone",
        "--description", "Which of your characters have or need which best in slot items on Project Lazarus.",
        "--out", str(Path(a.out).resolve())]).returncode)
