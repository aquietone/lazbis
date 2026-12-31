"""Writes itemids.lua: the ids of the items in bis.lua, so that Hailstone, which has no MQ2LinkDB, can show them.

  python tools/make_itemids.py <MQ2LinkDB_Emu.db>

Names which the database does not have, or has more than once, are left out.
"""
import re
import sqlite3
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
names = set()
for quoted in re.findall(r"'((?:[^'\\\n]|\\.)*)'", (ROOT / "bis.lua").read_text(encoding="utf-8")):
    for part in quoted.replace("\\'", "'").split("/"):
        names.add(part.split("|")[0])

ids = defaultdict(list)
db = sqlite3.connect(f"{Path(sys.argv[1]).resolve().as_uri()}?mode=ro&immutable=1", uri=True)
for item, name in db.execute("SELECT item_id, item_name FROM item_links"):
    ids[(name or "").lower()].append(item)

lines = ["-- Written by tools/make_itemids.py: item name to item id, for Hailstone", "return {"]
for name in sorted(names):
    found = ids.get(name.strip().lower(), [])
    if name.strip() and len(found) == 1:
        lines.append('\t["%s"] = %d,' % (name.replace("\\", "\\\\").replace('"', '\\"'), found[0]))
(ROOT / "itemids.lua").write_text("\n".join(lines + ["}", ""]), encoding="utf-8")
print(len(lines) - 2, "items")
