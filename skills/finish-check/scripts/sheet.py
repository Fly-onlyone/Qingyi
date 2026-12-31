"""One page of pictures for the user, and the gate in front of it.

  sheet.py compare DIR [--title TEXT]
      Puts pictures side by side. DIR holds PNG files named <column>-<row>.png: A-main.png,
      B-main.png, model-toolbar.png, ours-toolbar.png, before-menu.png, after-menu.png.
      <column>.txt, when there, is the caption of that column.

  sheet.py init DIR --feature NAME [--look look.md] [--taste FILE] [--built PATH] [--base REF]
      Writes DIR/check.json with the rows to fill in: the states, the places, every bullet under
      "## Settled" in look.md, and every bullet of the taste file. Pictures go into DIR. The chosen
      pictures beside look.md, chosen.png and chosen-<state or area>.png, are shown beside the
      built ones.

  sheet.py build DIR
      Checks check.json. Lists each gap and exits 1, or writes DIR/sheet.html and exits 0.

A row is closed by its picture ("open.png", or several: "open.png, tooltip.png") or by a reason in
"skip"; a rule by a verdict ("yes", "n/a" or "left out") with its proof; a finding by its outcome
("fixed", "fixed, not seen again" or "left out: what the user will still see, and why"). PATH of --built is the file that a build
replaces: for .NET the .dll, not the .exe. A leftover such as TODO that belongs there goes into
"leftovers_allowed" as {"part of the line": "why"}.

Run it in the folder of the project. Both pages are one file without network access. Each picture
has a number and a box for a comment, and one button copies all comments. Needs Python 3.11 or
newer; no packages.
"""
import argparse, base64, hashlib, html, json, re, struct, subprocess, sys, time
from pathlib import Path

STATES = {
    "normal": "usual window size, real content",
    "narrow": "the smallest window and pane that the app allows",
    "wide": "a maximised window on a large screen",
    "zoom": "the app's zoom at 200 %, or the largest it has",
    "crowded": "every pane that can be open beside it is open",
    "long": "the longest names, values and help texts",
    "empty": "no data yet, or a search without a result",
    "many": "hundreds of entries, scrolled to the middle",
    "failure": "the error, or the wait when it is slow",
    "theme": "the opposite theme (dark or light), with a menu or popup open",
    "open": "each menu, dropdown, tooltip and dialog of the feature, open",
    "keyboard": "keyboard focus on a control, beside a selected and a disabled one",
    "hover": "the pointer on a button, a row and a chip or tab of the feature",
    "motion": "three pictures while something of the feature opens",
    "inactive": "the window without the focus",
}
PLACES = {
    "menu": "main menu",
    "context menu": "right click on the thing itself",
    "button": "toolbar or button, with icon and tooltip",
    "settings": "its settings, and the search of the settings",
    "search": "command palette or the app's own search",
    "shortcut": "a shortcut, and the list of shortcuts",
    "guide": "help, guide, README",
    "first run": "onboarding, sample data",
    "languages": "every language that the app has",
    "other views": "other lists, windows, exports and imports that show the same thing",
}
TOP = 7  # lines of "Left Out" that the user sees without a click
LEFTOVERS = re.compile(r"\b(TODO|FIXME|XXX|[Ll]orem ipsum|[Cc]oming soon|LOOK-VERSION|TEMP-STYLE-EDITOR)\b")


def bullets(path, heading=None):
    """The top-level bullets of a Markdown file, or of one of its sections, continuation lines joined."""
    out, inside = [], heading is None
    for line in Path(path).read_text(encoding="utf-8-sig").splitlines():
        if heading and line.startswith("#"):
            inside = line.lstrip("# ").strip().lower() == heading.lower()
        elif inside and re.match(r"[-*] ", line):
            out.append(re.sub(r"^\[[ xX]\] ", "", line[2:].strip()))
        elif inside and out and re.match(r"\s+\S", line):
            out[-1] += " " + line.strip()
    return out


def png(path):
    """Width, height and compressed bytes per pixel; None when the file is no PNG."""
    data = path.read_bytes()
    if data[:8] != b"\x89PNG\r\n\x1a\n":
        return None
    width, height = struct.unpack(">II", data[16:24])
    return width, height, len(data) / max(1, width * height)


def pictures(row):
    return [name.strip() for name in row["picture"].split(",") if name.strip()]


def init(args):
    folder = Path(args.dir)
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / "check.json"
    if target.exists():
        sys.exit(f"{target} exists: go on with it, or delete it to start over")
    rules = lambda items: [{"rule": rule, "verdict": "", "proof": ""} for rule in items]
    settled = bullets(args.look, "Settled") if args.look else []
    if args.look and not settled:
        sys.exit(f'{args.look} has no bullets under "## Settled"')
    found = sorted(Path(args.look).resolve().parent.glob("chosen*.png")) if args.look else []
    chosen = {path.stem.removeprefix("chosen").lstrip("-") or "normal": str(path) for path in found}
    # A model app is chosen area by area: each area is one more picture to take.
    states = STATES | {name: "the same part as in the chosen picture" for name in chosen if name not in STATES}
    check = {
        "feature": args.feature,
        "chosen": chosen,
        "built": args.built or "",
        "base": args.base or "",
        "leftovers_allowed": {},
        "states": [{"state": k, "means": v, "picture": "", "skip": ""} for k, v in states.items()],
        "places": [{"place": k, "means": v, "where": "", "skip": ""} for k, v in PLACES.items()],
        "left_out": None,
        "settled": rules(settled),
        "taste": rules(bullets(args.taste) if args.taste else []),
        "findings": None,
    }
    target.write_text(json.dumps(check, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"{target}: {len(states)} states, {len(PLACES)} places, {len(settled)} settled, {len(check['taste'])} taste rules")


def inspect(check, folder):
    """The gaps that stop the sheet."""
    gaps, seen, sizes = [], {}, {}
    built = Path(check["built"]) if check["built"] else None
    if built and not built.exists():
        gaps.append(f'"built": {built} does not exist')
        built = None
    for row in check["states"]:
        name = row["state"]
        if not pictures(row) and not row["skip"].strip():
            gaps.append(f"state {name}: no picture and no reason ({row['means']})")
        for picture in pictures(row):
            path = folder / picture
            if not path.is_file():
                gaps.append(f"state {name}: {picture} does not exist")
                continue
            size = png(path)
            if not size:
                gaps.append(f"state {name}: {picture} is not a PNG file")
                continue
            sizes.setdefault(name, size)
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            if digest in seen:
                gaps.append(f"state {name}: {picture} shows the same as the picture of {seen[digest]}: the state was not reached")
            seen.setdefault(digest, name)
            if size[2] < 0.006:
                gaps.append(f"state {name}: {picture} looks blank")
            if built and path.stat().st_mtime < built.stat().st_mtime:
                gaps.append(f"state {name}: {picture} is older than the last build, take it again")
    for name, wrong in (("narrow", lambda a, b: a >= b), ("wide", lambda a, b: a <= b)):
        if name in sizes and "normal" in sizes and wrong(sizes[name][0], sizes["normal"][0]):
            gaps.append(f"state {name}: {sizes[name][0]} px wide, normal is {sizes['normal'][0]} px")
    for row in check["places"]:
        if not row["where"].strip() and not row["skip"].strip():
            gaps.append(f"place {row['place']}: neither where it is nor why not ({row['means']})")
    if check["left_out"] is None:
        gaps.append('"left_out": write the list of what is missing or simpler than asked, [] when nothing is')
    for part in ("settled", "taste"):
        for row in check[part]:
            if row["verdict"] not in ("yes", "n/a", "left out"):
                gaps.append(f'{part}: "{row["rule"][:70]}" has the verdict "{row["verdict"]}", not yes, n/a or left out')
            elif not row["proof"].strip():
                gaps.append(f'{part}: "{row["rule"][:70]}" has no proof')
    if check["findings"] is None:
        gaps.append('"findings": the second agent has not looked at the pictures')
    for row in check["findings"] or []:
        if not re.match(r"fixed\b|left out: \S", row.get("outcome", "")):
            gaps.append(f'finding "{row["finding"][:70]}" is open')
    if check["base"]:
        allowed = check.get("leftovers_allowed", {})
        gaps += [gap for gap in leftovers(check["base"], folder) if not any(text in gap and why for text, why in allowed.items())]
    return gaps


def leftovers(base, folder):
    """Placeholders and throwaway markers in the lines that were added since base."""
    run = lambda *a: subprocess.run(["git", *a], capture_output=True, text=True, encoding="utf-8", errors="replace")
    diff = run("diff", "--unified=0", base)
    if diff.returncode:
        return [f'"base": git diff {base} failed: {diff.stderr.strip()[:120]}']
    found, name = [], ""
    for line in diff.stdout.splitlines():
        if line.startswith("+++ "):
            name = line[6:]
        elif line.startswith("+") and LEFTOVERS.search(line):
            found.append(f"leftover in {name}: {line[1:].strip()[:90]}")
    top = run("rev-parse", "--show-toplevel").stdout.strip()
    for name in run("ls-files", "-z", "--others", "--exclude-standard", "--full-name", ":/").stdout.split("\0"):
        path = Path(top, name)
        if not path.is_file() or path.resolve().is_relative_to(folder.resolve()) or path.stat().st_size > 1_000_000:
            continue
        for line in path.read_text(encoding="utf-8", errors="ignore").splitlines():
            if LEFTOVERS.search(line):
                found.append(f"leftover in {name}: {line.strip()[:90]}")
    return found


class Page:
    def __init__(self, title, storage):
        # The time keeps the comments of an earlier sheet out of this one.
        self.title, self.storage, self.count, self.parts = title, f"{storage} {time.time():.0f}", 0, []

    def add(self, text):
        self.parts.append(text)

    def picture(self, path, label):
        self.count += 1
        label = label[:1].upper() + label[1:]
        data = base64.b64encode(Path(path).read_bytes()).decode()
        e = html.escape
        return (f'<figure><figcaption><b>{self.count}</b> {e(label)}</figcaption>'
                f'<a href="#p{self.count}" id="p{self.count}"><img alt="{e(label)}" src="data:image/png;base64,{data}"></a>'
                f'<textarea rows="1" data-n="{self.count}" data-label="{e(label)}" placeholder="Comment on {self.count}"></textarea></figure>')

    def write(self, path):
        body = "\n".join(self.parts)
        path.write_text(TEMPLATE.replace("@TITLE@", html.escape(self.title)).replace("@KEY@", html.escape(self.storage)).replace("@BODY@", body), encoding="utf-8")
        print(path.resolve())


def plain(text):
    text = str(text).replace("**", "")
    return html.escape(text[:1].upper() + text[1:])


def table(head, rows):
    cells = lambda tag, row: "".join(f"<{tag}>{plain(c)}</{tag}>" for c in row)
    return f"<table><tr>{cells('th', head)}</tr>" + "".join(f"<tr>{cells('td', r)}</tr>" for r in rows) + "</table>"


def build(args):
    folder = Path(args.dir)
    check = json.loads((folder / "check.json").read_text(encoding="utf-8-sig"))
    gaps = inspect(check, folder)
    if gaps:
        print(f"{len(gaps)} gaps, no sheet written:")
        print("\n".join(f"- {gap}" for gap in gaps))
        sys.exit(1)
    page = Page(check["feature"], str(folder.resolve()))
    findings = check["findings"]
    out = list(check["left_out"])
    out += [f'{r["rule"]} ({r["proof"]})' for p in ("settled", "taste") for r in check[p] if r["verdict"] == "left out"]
    out += [r["outcome"][9:].strip() for r in findings if r["outcome"].startswith("left out:")]
    items = lambda rows: "<ul>" + "".join(f"<li>{plain(o)}</li>" for o in rows) + "</ul>"
    page.add("<h2>Left Out</h2>" + (items(out[:TOP]) if out else "<p>Nothing.</p>"))
    if out[TOP:]:
        page.add(f"<details><summary>{len(out) - TOP} smaller things</summary>{items(out[TOP:])}</details>")
    shots = [(r, name) for r in check["states"] for name in pictures(r)]
    pairs = [(r, pictures(r)[0]) for r in check["states"] if r["state"] in check["chosen"] and pictures(r)]
    if pairs:
        page.add("<h2>Chosen and Built</h2>" + "".join(
            "<div class=row>" + page.picture(check["chosen"][r["state"]], f'chosen, {r["state"]}')
            + page.picture(folder / name, f'built, {r["state"]}') + "</div>" for r, name in pairs))
        shots = [r for r in shots if r not in pairs]
    page.add("<h2>States</h2><div class=grid>" + "".join(
        page.picture(folder / name, f'{r["state"]}: {r["means"]}') for r, name in shots) + "</div>")
    skipped = [(r["state"], r["skip"]) for r in check["states"] if not pictures(r)]
    if skipped:
        page.add("<h3>Not Tried</h3>" + table(("State", "Why"), skipped))
    page.add("<h2>Where It Appears</h2>" + table(("Place", "Where, or why not"), [(r["place"], r["where"] or "no: " + r["skip"]) for r in check["places"]]))
    rules = [(r["rule"], r["verdict"], r["proof"]) for p in ("settled", "taste") for r in check[p]]
    if rules:
        page.add(f"<details><summary>{len(rules)} rules checked</summary>" + table(("Rule", "Holds", "Proof"), rules) + "</details>")
    if findings:
        page.add(f"<details><summary>{len(findings)} findings of the second agent</summary>"
                 + table(("Finding", "Outcome"), [(r["finding"], r["outcome"]) for r in findings]) + "</details>")
    page.write(folder / "sheet.html")


def compare(args):
    folder = Path(args.dir)
    cells = {}
    for path in sorted(folder.glob("*.png")):
        column, dash, row = path.stem.partition("-")
        if dash:
            cells.setdefault(row, {})[column] = path
    columns = sorted({c for row in cells.values() for c in row}, key=lambda c: (c not in ("model", "before"), c))
    if len(columns) < 2:
        sys.exit(f"{folder}: needs pictures of two columns or more, named <column>-<row>.png")
    page = Page(args.title or folder.resolve().name, str(folder.resolve()))
    captions = {c: (folder / f"{c}.txt") for c in columns}
    page.add("<ul>" + "".join(f"<li><b>{html.escape(c)}</b> {html.escape(p.read_text(encoding='utf-8-sig').strip())}</li>" for c, p in captions.items() if p.exists()) + "</ul>")
    for row, found in sorted(cells.items(), key=lambda c: (c[0] not in ("normal", "main"), c[0])):
        page.add(f"<h2>{html.escape(row.capitalize())}</h2><div class=row>" + "".join(page.picture(found[c], f"{c}, {row}") for c in columns if c in found) + "</div>")
        missing = [c for c in columns if c not in found]
        if missing:
            print(f"note: row {row} has no picture of {', '.join(missing)}")
    page.write(folder / "sheet.html")


TEMPLATE = """<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>@TITLE@</title><style>
:root{color-scheme:light dark;--line:light-dark(#d5d9de,#3b4048);--soft:light-dark(#f3f5f7,#22262b);--accent:light-dark(#0b5cad,#7ab8ff)}
body{font:15px/1.5 system-ui,sans-serif;margin:0 auto;padding:24px 24px 96px;max-width:1800px;background:light-dark(#fff,#181b1f);color:light-dark(#1b1f24,#e6e9ed)}
h2{margin:32px 0 8px}.row{display:flex;gap:16px;overflow-x:auto;margin-bottom:16px}.row figure{flex:1 1 0;min-width:380px}
.grid{display:grid;gap:16px;grid-template-columns:repeat(auto-fill,minmax(min(100%,520px),1fr))}
figure{margin:0;padding:12px;border:1px solid var(--line);border-radius:8px;background:var(--soft)}
figcaption{margin-bottom:8px}figcaption b{color:var(--accent);font-size:18px;margin-right:4px}
img{max-width:100%;display:block;border-radius:4px}figure:has(a:target){grid-column:1/-1;flex-basis:100%}
textarea{box-sizing:border-box;width:100%;margin-top:8px;padding:8px;font:inherit;border:1px solid var(--line);border-radius:6px;field-sizing:content}
table{border-collapse:collapse;margin:8px 0}td,th{border:1px solid var(--line);padding:6px 10px;text-align:left;vertical-align:top}
summary{cursor:pointer;margin-top:24px;font-weight:600}
#bar{position:fixed;inset:auto 0 0 0;padding:12px 24px;background:var(--soft);border-top:1px solid var(--line);display:flex;gap:12px;align-items:center}
button{font:inherit;padding:8px 16px;border:0;border-radius:6px;background:var(--accent);color:light-dark(#fff,#111);cursor:pointer}
</style><body data-key="@KEY@"><h1>@TITLE@</h1>
@BODY@
<h2>Anything Else</h2><textarea rows="3" data-n="" data-label="general" placeholder="Comments that belong to no picture"></textarea>
<div id="bar"><button>Copy all comments</button><span>Click a picture to enlarge it. Write under it, then copy everything into the chat.</span></div>
<script>
const boxes=[...document.querySelectorAll('textarea')],key='sheet '+document.body.dataset.key+' ',say=document.querySelector('#bar span');
for(const b of boxes){try{b.value=localStorage.getItem(key+b.dataset.n+b.dataset.label)||''}catch{}
b.oninput=()=>{try{localStorage.setItem(key+b.dataset.n+b.dataset.label,b.value)}catch{}}}
document.querySelector('#bar button').onclick=async()=>{
const all=boxes.filter(b=>b.value.trim()).map(b=>(b.dataset.n?b.dataset.n+' ('+b.dataset.label+'): ':'')+b.value.trim()).join('\\n');
if(!all){say.textContent='No comments yet.';return}
try{await navigator.clipboard.writeText(all)}catch{const t=document.createElement('textarea');t.value=all;document.body.append(t);t.select();document.execCommand('copy');t.remove()}
say.textContent='Copied. Paste it into the chat.'};
</script></body></html>
"""

if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    for name in ("compare", "init", "build"):
        sub = commands.add_parser(name)
        sub.add_argument("dir")
        if name == "compare":
            sub.add_argument("--title")
        if name == "init":
            sub.add_argument("--feature", required=True)
            for option in ("--look", "--taste", "--built", "--base"):
                sub.add_argument(option)
    args = parser.parse_args()
    {"compare": compare, "init": init, "build": build}[args.command](args)
