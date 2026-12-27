"""Add missing LIPC properties to the kindlemodding.org pages. Names, types and modes only: values can be personal.
usage: lipc_docs.py <names.json> <kindle-apps-and-services dir>"""
import json, os, re, sys

names, out = json.load(open(sys.argv[1])), sys.argv[2]
SKIP = {"com.github.koreader.kindlepowerd"}  # registered by KOReader, not by the firmware
ROW = re.compile(r"^\|\s*(\S+)\s*\|\s*(Int|Str|Has)\s*\|\s*(rw|r|w)\s*\|")
template = open(os.path.join(out, "_template.md"), encoding="utf8").read()
pages = props = added = 0

def table(rows):
    rows = [["ID", "Type", "R/W/RW", "Value", "Description"]] + rows
    widths = [max(len(r[i]) for r in rows) for i in range(5)]
    line = lambda r: "|" + "".join(" " + c.ljust(w) + " |" for c, w in zip(r, widths))
    return "\n".join([line(rows[0]), "|" + "".join(":" + "-" * w + ":|" for w in widths)] + [line(r) for r in rows[1:]])

for service, found in sorted(names.items()):
    if service in SKIP or not found:
        continue
    value = lambda t: "[*NOT SHOWN*]" if t == "Has" else ""
    path = os.path.join(out, service + ".md")
    if not os.path.exists(path):
        rows = [[p, t, m, value(t), "TODO"] for p, (t, m) in sorted(found.items())]
        open(path, "w", encoding="utf8").write(template.replace("<TITLE>", service).replace("<LIPC>", table(rows)))
        pages, props = pages + 1, props + len(rows)
        continue
    # Existing page: leave every existing line alone, append the missing rows after the last one
    lines = open(path, encoding="utf8", newline="").read().split("\n")
    idx = [i for i, l in enumerate(lines) if ROW.match(l)]
    known = {ROW.match(lines[i])[1] for i in idx}
    missing = sorted(set(found) - known)
    if not missing:
        continue
    if not idx:
        print("no table, skipped:", service, len(missing)); continue
    head = next(l for l in lines if re.match(r"^\|\s*ID\s*\|", l))
    widths = [len(c) for c in head.rstrip("\r").strip().strip("|").split("|")]
    eol = "\r" if lines[idx[-1]].endswith("\r") else ""
    if not lines[idx[-1]].rstrip("\r").endswith("|"):
        print("odd last row, skipped:", service); continue
    cells = lambda p: [p, *found[p], value(found[p][0]), "TODO"][:len(widths)]
    new = ["|" + "|".join((" " + c + " ").ljust(w) for c, w in zip(cells(p), widths)) + "|" + eol for p in missing]
    at = idx[-1] + 1
    if at == len(lines) and eol == "": pass
    lines[at:at] = new
    open(path, "w", encoding="utf8", newline="").write("\n".join(lines))
    added += len(missing)
print(f"new pages {pages} ({props} properties), added to existing pages {added}")
