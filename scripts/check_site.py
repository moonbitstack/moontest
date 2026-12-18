#!/usr/bin/env python3
"""Static checks for the moontest documentation site and repository docs.

Verifies the shared certificate shell, required pages and anchors, favicon
data URI, asset references, scrollbar/selection CSS rules, workflow presence,
and the English-only README and skill. Prints a concise report and exits
non-zero on the first failing category.

Usage: python3 scripts/check_site.py
"""

from __future__ import annotations

import html.parser
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ROOT / "docs"
CSS = DOCS / "assets" / "site.css"
SITE_JS = DOCS / "assets" / "site.js"
BENCH_JS = DOCS / "assets" / "bench.js"
LOGO = DOCS / "assets" / "logo.svg"
REPO_URL = "https://github.com/moonbitstack/moontest"
PAGES = ["index.html", "guide.html", "api.html", "showcase.html"]
REQUIRED_ANCHORS = ["index.html", "guide.html", "api.html", "showcase.html", REPO_URL]

errors: list[str] = []


def fail(message: str) -> None:
    errors.append(message)


def read(path: pathlib.Path) -> str:
    return path.read_text(encoding="utf-8")


class PageParser(html.parser.HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.ids = set()
        self.hrefs = []
        self.srcs = []
        self.lang = None
        self.title = ""
        self.in_title = False
        self.meta_description = ""
        self.icon_hrefs = []
        self.stylesheets = []
        self.scripts = []
        self.has_letterhead = False
        self.has_footer = False
        self.has_main = False
        self.theme_values = set()
        self.lang_buttons = set()
        self.control_ids = set()

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.ids.add(attrs["id"])
        if tag == "html":
            self.lang = attrs.get("lang")
        elif tag == "title":
            self.in_title = True
        elif tag == "meta" and attrs.get("name") == "description":
            self.meta_description = attrs.get("content", "")
        elif tag == "link":
            rel = attrs.get("rel", "")
            href = attrs.get("href", "")
            if "icon" in rel.split():
                self.icon_hrefs.append(href)
            if rel == "stylesheet":
                self.stylesheets.append(href)
        elif tag == "script":
            if "src" in attrs:
                self.scripts.append(attrs["src"])
        elif tag == "a":
            if "href" in attrs:
                self.hrefs.append(attrs["href"])
        elif tag == "img" and "src" in attrs:
            self.srcs.append(attrs["src"])
        elif tag == "textarea" and "src" in attrs:
            pass
        if tag in ("a", "link", "img"):
            if "src" in attrs:
                self.srcs.append(attrs["src"])
        cls = attrs.get("class", "")
        if "letterhead" in cls.split():
            self.has_letterhead = True
        if "footer" in cls.split():
            self.has_footer = True
        if tag == "main":
            self.has_main = True
        if tag == "input" and attrs.get("name") == "mt-theme":
            self.theme_values.add(attrs.get("value", ""))
        if tag == "button" and "data-lang-btn" in attrs:
            self.lang_buttons.add(attrs.get("data-lang-btn", ""))
        if attrs.get("id") in ("mt-tz", "mt-status", "mt-tz-apply", "api-filter"):
            self.control_ids.add(attrs["id"])

    def handle_endtag(self, tag):
        if tag == "title":
            self.in_title = False

    def handle_data(self, data):
        if self.in_title:
            self.title += data


def check_pages():
    for name in PAGES:
        path = DOCS / name
        if not path.exists():
            fail(f"missing page docs/{name}")
            continue
        text = read(path)
        parser = PageParser()
        parser.feed(text)
        if parser.lang != "en":
            fail(f"{name}: <html lang> must default to 'en', got {parser.lang!r}")
        if not parser.title.strip():
            fail(f"{name}: missing <title>")
        if not parser.meta_description.strip():
            fail(f"{name}: missing meta description")
        if not parser.has_main:
            fail(f"{name}: missing <main id=\"main\">")
        if 'class="letterhead-cert"' not in text:
            fail(f"{name}: missing the letterhead certificate title")
        if 'class="cert-seal"' not in text:
            fail(f"{name}: missing the footer verification seal")
        if not parser.has_letterhead or not parser.has_footer:
            fail(f"{name}: missing certificate letterhead or footer")
        if "main" not in parser.ids:
            fail(f"{name}: missing id=\"main\" for skip link")
        icon_ok = False
        for href in parser.icon_hrefs:
            if (
                href.startswith("data:image/svg+xml,")
                and "xmlns=" in href
                and "'http://www.w3.org/2000/svg'" in href
                and "Assay%20Vessel" in href
            ):
                icon_ok = True
        if not icon_ok:
            fail(f"{name}: favicon must embed the Assay Vessel mark as a data:image/svg+xml URI with xmlns and single quotes")
        if "assets/site.css" not in parser.stylesheets:
            fail(f"{name}: missing assets/site.css stylesheet")
        if "assets/site.js" not in parser.scripts:
            fail(f"{name}: missing assets/site.js script")
        if "assets/logo.svg" not in parser.srcs:
            fail(f"{name}: header must reference assets/logo.svg")
        if name == "showcase.html" and "assets/bench.js" not in parser.scripts:
            fail(f"{name}: missing assets/bench.js module script")
        if parser.theme_values != {"system", "light", "dark", "scheduled"}:
            fail(f"{name}: theme control must offer system/light/dark/scheduled, got {sorted(parser.theme_values)}")
        if parser.lang_buttons != {"en", "zh"}:
            fail(f"{name}: language switch must offer en and zh")
        for req in ("mt-tz", "mt-status", "mt-tz-apply"):
            if req not in parser.control_ids:
                fail(f"{name}: missing control #{req}")
        for target in REQUIRED_ANCHORS:
            count = parser.hrefs.count(target)
            if count < 2:
                fail(f"{name}: expected top and bottom links to {target}, found {count}")
        if REPO_URL not in text or "GitHub" not in text:
            fail(f"{name}: missing GitHub repository entry")
        # local references exist and same-page anchors resolve
        missing_refs = []
        for ref in parser.hrefs + parser.srcs:
            if not ref or ref.startswith(("http://", "https://", "mailto:", "data:", "#")):
                continue
            target = ref.split("#", 1)[0].split("?", 1)[0]
            if not target:
                continue
            if target == "engine/moontest.js":
                continue
            if not (DOCS / target).exists():
                missing_refs.append(ref)
        if missing_refs:
            fail(f"{name}: missing local asset/link targets: {sorted(set(missing_refs))}")
        for href in parser.hrefs:
            if href.startswith("#"):
                anchor = href[1:]
                if anchor and anchor not in parser.ids:
                    fail(f"{name}: internal anchor #{anchor} has no matching id")
        # placeholder residue
        for token in ("<!--SHELL_", "<!-- API_", "CHANGE-ME"):
            if token in text:
                fail(f"{name}: leftover template placeholder {token!r}")
        # emoji-free pages (symbols such as check marks are fine)
        for ch in text:
            cp = ord(ch)
            if 0x1F000 <= cp <= 0x1FAFF:
                fail(f"{name}: unexpected emoji codepoint U+{cp:04X}")
                break


def check_css_and_js():
    if not CSS.exists():
        fail("missing docs/assets/site.css")
        return
    css = read(CSS)
    # 1. standard scrollbar properties only inside @supports not selector(::-webkit-scrollbar)
    guard = "@supports not selector(::-webkit-scrollbar)"
    intervals = []
    pos = 0
    while True:
        idx = css.find(guard, pos)
        if idx == -1:
            break
        brace = css.find("{", idx)
        if brace == -1:
            break
        depth = 0
        end = brace
        for j in range(brace, len(css)):
            if css[j] == "{":
                depth += 1
            elif css[j] == "}":
                depth -= 1
                if depth == 0:
                    end = j + 1
                    break
        intervals.append((brace, end))
        pos = end
    for m in re.finditer(r"scrollbar-(?:width|color)\s*:", css):
        if not any(a <= m.start() < b for a, b in intervals):
            line = css.count("\n", 0, m.start()) + 1
            fail(f"site.css:{line}: scrollbar-width/color outside the @supports not selector guard")
    # 2. no single-side border combined with border-radius in one rule
    def strip_comments(text):
        return re.sub(r"/\*.*?\*/", "", text, flags=re.S)

    clean = strip_comments(css)
    for m in re.finditer(r"([^{}]+)\{([^{}]*)\}", clean):
        selector = m.group(1).strip()
        if selector.startswith("@"):
            continue
        decls = m.group(2)
        has_side = re.search(r"border-(?:left|top|right|bottom)(?:-[a-z]+)?\s*:", decls)
        has_radius = re.search(r"border-radius\s*:", decls)
        if has_side and has_radius and has_side.group(0).split("-")[1] in ("left", "top"):
            line = clean.count("\n", 0, m.start()) + 1
            fail(f"site.css:{line}: left/top border combined with border-radius in rule {selector!r}")
    # 3. required policies
    required_snippets = [
        ("font-variant-ligatures: no-contextual", "ligatures disabled"),
        ("user-select: none", "page selection disabled"),
        ("user-select: text", "code/input selection enabled"),
        ("prefers-reduced-motion: reduce", "reduced motion respected"),
    ]
    for snippet, label in required_snippets:
        if snippet not in css:
            fail(f"site.css: missing {label} ({snippet})")
    # 4. JS behaviours
    js = read(SITE_JS) if SITE_JS.exists() else ""
    for token, label in [
        ("sessionStorage", "session-scoped theme/language/timezone"),
        ("prefers-color-scheme", "system theme detection"),
        ("scheduled", "scheduled theme mode"),
        ("Intl.DateTimeFormat", "IANA timezone clock"),
        ("dragstart", "drag-start interception"),
        (".toLowerCase() !== \"a\"", "Ctrl/Cmd+A interception"),
        ("scrollY === 0", "page scrollbar rail state"),
    ]:
        if token not in js:
            fail(f"site.js: missing {label}")
    bench = read(BENCH_JS) if BENCH_JS.exists() else ""
    if 'import("../engine/moontest.js")' not in bench:
        fail("bench.js must import the compiled docs/engine/moontest.js module")
    if "demo_arbitrate" not in bench or "demo_shrink" not in bench or "demo_normalize" not in bench:
        fail("bench.js must call demo_arbitrate, demo_shrink, and demo_normalize")


def check_repo_docs():
    readme = read(ROOT / "README.md")
    for url in [
        "https://moonbitstack.github.io/moontest/",
        "https://moonbitstack.github.io/moontest/guide.html",
        "https://moonbitstack.github.io/moontest/api.html",
        "https://mooncakes.io/docs/#/moonbitstack/moontest/",
    ]:
        if url not in readme:
            fail(f"README.md: missing entry link {url}")
    if "docs/assets/logo.svg" not in readme and "logo.svg" not in readme:
        fail("README.md: missing logo reference")
    if not all(ord(ch) < 128 or ch in "\u2014\u2013\u2018\u2019\u201c\u201d" for ch in readme):
        fail("README.md: expected English-only prose")
    skill = DOCS / "skills" / "moontest" / "SKILL.md"
    if not skill.exists():
        fail("missing docs/skills/moontest/SKILL.md")
    else:
        text = read(skill)
        if "name: moontest" not in text or "description:" not in text:
            fail("SKILL.md: frontmatter must declare name and description")
        if not all(ord(ch) < 128 for ch in text):
            fail("SKILL.md: expected English-only content")
    logo = read(LOGO) if LOGO.exists() else ""
    if "<svg" not in logo or "xmlns=" not in logo or "<rect" in logo or "border" in logo:
        fail("logo.svg: expected an original SVG mark without boxed container rectangles")
    if "quorum" not in logo or "test" not in logo.lower():
        fail("logo.svg: expected the witness-bead quorum mark on the test vessel")
    if "beaker" not in logo.lower() or "assay" not in logo.lower():
        fail("logo.svg: expected the beaker-led assay vessel mark")
    template = read(ROOT / "scripts" / "api_page.template.html")
    if "Assay%20Vessel" not in template:
        fail("api_page.template.html: favicon must embed the Assay Vessel mark")
    for asset in ["guilloche.svg", "site.css", "site.js", "bench.js", "logo.svg"]:
        if not (DOCS / "assets" / asset).exists():
            fail(f"missing docs/assets/{asset}")
    css_text = read(CSS)
    for token in ["guilloche.svg", "Italianno", "cert-seal", "letterhead-cert", "plate-sign", "tok-kw"]:
        if token not in css_text and token not in read(SITE_JS):
            fail(f"site refinement missing {token!r}")
    for wf in [ROOT / ".github/workflows/ci.yml", ROOT / ".github/workflows/docs.yml"]:
        if not wf.exists():
            fail(f"missing workflow {wf.relative_to(ROOT).as_posix()}")
    docs_yml = read(ROOT / ".github/workflows/docs.yml") if (ROOT / ".github/workflows/docs.yml").exists() else ""
    for token in ["name: Docs", "ubuntu-26.04", "actions/configure-pages@v6", "actions/upload-pages-artifact@v5", "actions/deploy-pages@v5", "src/examples/browser", "docs/engine/moontest.js", "scripts/gen_api.py", "scripts/check_snippets.py", "scripts/check_site.py"]:
        if token not in docs_yml:
            fail(f"docs.yml: missing {token!r}")
    ci_yml = read(ROOT / ".github/workflows/ci.yml") if (ROOT / ".github/workflows/ci.yml").exists() else ""
    for token in ["scripts/gen_api.py", "scripts/check_snippets.py", "scripts/check_site.py", "--target all --deny-warn", "moon test --target all"]:
        if token not in ci_yml:
            fail(f"ci.yml: missing {token!r}")
    gitignore = read(ROOT / ".gitignore")
    if "docs/engine/" not in gitignore:
        fail(".gitignore: must ignore docs/engine/")
    moonignore = read(ROOT / ".moonignore")
    if "src/examples/" not in moonignore:
        fail(".moonignore: must exclude src/examples/")


def main():
    check_pages()
    check_css_and_js()
    check_repo_docs()
    if errors:
        print(f"site check failed ({len(errors)} issue(s)):")
        for item in errors:
            print("  - " + item)
        return 1
    print(
        f"site check passed: {len(PAGES)} pages, {len(list(DOCS.glob('assets/*')))} assets, "
        "certificate shell, scrollbars, selection policy, and workflows verified"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
