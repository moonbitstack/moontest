#!/usr/bin/env python3
"""Generate docs/api.html from each package's pkg.generated.mbti and the `///`
comments in its sources, so the reference cannot drift from the code.

Deterministic: the same inputs produce the same bytes on every platform.
Usage: python3 scripts/gen_api.py
"""

from __future__ import annotations

import html
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
TEMPLATE = ROOT / "scripts" / "api_page.template.html"
OUT = ROOT / "docs" / "api.html"

# (package name, source folder, plate label, blurb)
PACKAGES = [
    (
        "moonbitstack/moontest",
        "src",
        "I",
        "The root package: a one-stop same-layer test context, typed fixture lookup through "
        "`moondi`, soft and fatal assertions, composable normalizers, deterministic clocks and "
        "streams, step traces, LTP events, and five report protocols.",
    ),
    (
        "moonbitstack/moontest/prop",
        "src/prop",
        "II",
        "Generative property testing with choice-stream shrinking, state-machine model "
        "checking, algebraic laws, fault-point sweeps, and deterministic simulation with "
        "`SimClock`.",
    ),
    (
        "moonbitstack/moontest/diff",
        "src/diff",
        "III",
        "Four-dimensional differential arbitration over named `Subject` implementations: oracle, "
        "quorum, pairwise, and metamorphic topologies, plus `RefModel` scoreboards, deviation "
        "ledgers, cassettes, and functional coverage groups.",
    ),
    (
        "moonbitstack/moontest/prove",
        "src/prove",
        "IV",
        "The isolated formal layer: `moon prove` report parsing, SMT-LIB refutation and "
        "counterexample checks through `moonsmt`, compile-fail diagnostics, mutation kill "
        "gates, and benchmark regression gates.",
    ),
    (
        "moonbitstack/moontest/bare",
        "src/bare",
        "V",
        "Zero-OS and bare-metal harness pieces: `BareCase` suites, line-oriented `ConsoleSink` "
        "implementations, and an in-memory ring sink for exit-code and TAP assertions.",
    ),
    (
        "moonbitstack/moontest/laws",
        "src/laws",
        "VI",
        "Formal laws for quorum thresholds and bisection shrinking, accepted by `moon prove` "
        "and exercised by ordinary tests as well.",
    ),
    (
        "moonbitstack/moontest/cmd/test",
        "src/cmd/test",
        "VII",
        "The build-time `#test.*` annotation generator: expands fixture, parametrize, hook, "
        "compile-fail, and bare-entry annotations into source snippets through `moonast`.",
    ),
]

PUB_BLOCK = re.compile(r"^(?:pub(?:\((?:all|open)\))?\s+)?(struct|enum|suberror|trait|type)\s+([A-Za-z_]\w*)")
PUB_FN = re.compile(r"^pub\s+(?:async\s+)?fn(?:\[[^\]]*\])?\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)\(")
PUB_LET = re.compile(r"^pub\s+let\s+([A-Za-z_]\w*)\b(.*)$")
PUB_TYPE = re.compile(r"^(?:pub\s+)?type\s+([A-Za-z_]\w*)\b(.*)$")
PUB_IMPL = re.compile(r"^pub\s+impl\s+(.+?)\s+for\s+(.+?)\s*$")
TRAIT_METHOD = re.compile(r"^(?:async\s+)?fn(?:\[[^\]]*\])?\s+([A-Za-z_]\w*)\(")

DECL = re.compile(
    r"^\s*(?:pub(?:\((?:all|open)\))?\s+)?(?:async\s+)?"
    r"(fn(?:\[[^\]]*\])?|struct|enum|suberror|trait|type|let)\s+([A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)"
)

KIND_LABEL = {
    "fn": "fn",
    "async_fn": "async fn",
    "struct": "struct",
    "enum": "enum",
    "suberror": "error",
    "trait": "trait",
    "let": "let",
    "type": "type",
    "method": "method",
    "impl": "impl",
}

KIND_CLASS = {
    "fn": "kind-value",
    "async_fn": "kind-value",
    "let": "kind-value",
    "method": "kind-value",
    "struct": "kind-type",
    "enum": "kind-type",
    "trait": "kind-type",
    "type": "kind-type",
    "suberror": "kind-error",
    "impl": "kind-trait",
}


class Item:
    def __init__(self, kind, name, sig, attrs=None):
        self.kind = kind
        self.name = name
        self.sig = sig
        self.attrs = attrs or []
        self.fields = []
        self.variants = []
        self.methods = []
        self.impls = []

    @property
    def anchor_name(self):
        return self.name


def paren_balanced(text):
    depth = 0
    for ch in text:
        if ch == "(":
            depth += 1
        elif ch == ")":
            depth -= 1
    return depth <= 0


def parse_mbti(text):
    """Return (values, types, errors, traits, aliases, impls) from an mbti file."""
    lines = text.splitlines()
    blocks = {}
    values = []
    impl_lines = []
    pending_attrs = []
    block = None
    block_lines = []
    i = 0

    def finish_block():
        nonlocal block, block_lines, pending_attrs
        if not block:
            return
        for raw in block_lines:
            body = raw.strip()
            if not body or body.startswith("//"):
                continue
            if block.kind == "trait":
                m = TRAIT_METHOD.match(body)
                if m:
                    method_name = block.name + "::" + m.group(1)
                    block.methods.append(
                        Item("method", method_name, body, [])
                    )
                continue
            if block.kind == "struct":
                block.fields.append(body.rstrip(","))
            else:
                block.variants.append(body.rstrip(","))
        blocks[block.name] = block
        block = None
        block_lines = []
        pending_attrs = []

    while i < len(lines):
        raw = lines[i]
        line = raw.strip()
        i += 1
        if not line:
            continue

        if block is not None:
            if line == "}":
                finish_block()
            else:
                block_lines.append(raw)
            continue

        if line.startswith("//"):
            continue
        if line.startswith("#"):
            if not line.startswith("#derive"):
                pending_attrs.append(line)
            continue
        if line.startswith("pub impl ") or line.startswith("impl "):
            if line.startswith("pub impl "):
                impl_lines.append((line, list(pending_attrs)))
            pending_attrs = []
            continue

        m = PUB_BLOCK.match(line)
        if m:
            kw, name = m.group(1), m.group(2)
            kind = "suberror" if kw == "suberror" else kw
            item = Item(kind, name, line, list(pending_attrs))
            pending_attrs = []
            if line.endswith("{"):
                block = item
                block_lines = []
            else:
                blocks[name] = item
            continue

        m = PUB_FN.match(line)
        if m:
            name = m.group(1)
            sig = line
            while not paren_balanced(sig) and i < len(lines):
                sig += " " + lines[i].strip()
                i += 1
            kind = "async_fn" if "async fn" in sig else "fn"
            values.append(Item(kind, name, sig, list(pending_attrs)))
            pending_attrs = []
            continue

        m = PUB_LET.match(line)
        if m:
            values.append(Item("let", m.group(1), line, list(pending_attrs)))
            pending_attrs = []
            continue

        m = PUB_TYPE.match(line)
        if m:
            values.append(Item("type", m.group(1), line, list(pending_attrs)))
            pending_attrs = []
            continue

        pending_attrs = []

    finish_block()

    # Attach Type::method functions to their owner block.
    standalone = []
    for item in values:
        if item.kind in ("fn", "async_fn") and "::" in item.name:
            owner = item.name.split("::", 1)[0]
            if owner in blocks:
                blocks[owner].methods.append(item)
                continue
        standalone.append(item)

    for block_item in blocks.values():
        block_item.methods.sort(key=lambda m: m.name)

    # Attach impl lines to their target when the target lives in this package.
    standalone_impls = []
    for line, attrs in impl_lines:
        m = PUB_IMPL.match(line)
        if not m:
            continue
        trait_part, target = m.group(1).strip(), m.group(2).strip()
        if target in blocks:
            blocks[target].impls.append(trait_part)
        else:
            standalone_impls.append((line, trait_part, target, attrs))

    values_out = [v for v in standalone if v.kind in ("fn", "async_fn", "let")]
    aliases = [v for v in standalone if v.kind == "type"]
    types = sorted([b for b in blocks.values() if b.kind in ("struct", "enum")], key=lambda x: x.name)
    errors = sorted([b for b in blocks.values() if b.kind == "suberror"], key=lambda x: x.name)
    traits = sorted([b for b in blocks.values() if b.kind == "trait"], key=lambda x: x.name)
    values_out.sort(key=lambda x: x.name)
    aliases.sort(key=lambda x: x.name)
    return values_out, types, errors, traits, aliases, standalone_impls


def parse_source_fallback(folder):
    """For packages without a generated mbti (the executable generator), read
    top-level `pub fn` declarations from source."""
    values = []
    for path in sorted(folder.glob("*.mbt")):
        if path.name.endswith(("_test.mbt", "_wbtest.mbt")):
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        i = 0
        while i < len(lines):
            m = PUB_FN.match(lines[i].strip())
            if not m:
                i += 1
                continue
            sig = lines[i].strip()
            j = i + 1
            while "{" not in sig and j < len(lines):
                sig += " " + lines[j].strip()
                j += 1
            sig = sig.split("{", 1)[0].strip()
            kind = "async_fn" if "async fn" in sig else "fn"
            values.append(Item(kind, m.group(1), sig, []))
            i = j
    values.sort(key=lambda x: x.name)
    return values


def docs_for(folder, pkg_name):
    out = {}
    if not folder.is_dir():
        return out
    for path in sorted(folder.glob("*.mbt")):
        if path.name.endswith(("_test.mbt", "_wbtest.mbt")):
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        buf = []
        current_trait = None
        for line in lines:
            stripped = line.strip()
            if stripped == "///|":
                buf = []
                continue
            if stripped.startswith("///"):
                buf.append(stripped[3:].lstrip())
                continue
            if stripped.startswith("#"):
                continue
            if current_trait is not None and stripped == "}" and not line.startswith(" "):
                current_trait = None
            if not stripped:
                continue
            m = DECL.match(line)
            if m:
                kind = m.group(1)
                name = m.group(2)
                if kind == "trait":
                    current_trait = name
                    key = name
                elif kind.startswith("fn") and current_trait and "::" not in name:
                    key = current_trait + "::" + name
                else:
                    if kind in ("struct", "enum", "suberror", "type"):
                        current_trait = None
                    key = name
                if buf:
                    text = " ".join(x for x in buf if x)
                    if text:
                        out.setdefault(pkg_name + "::" + key, text)
                buf = []
            else:
                buf = []
    return out


def inline(text):
    escaped = html.escape(text, quote=False)
    escaped = re.sub(r"`([^`]+)`", r"<code>\1</code>", escaped)
    escaped = re.sub(r"\*\*([^*]+)\*\*", r"<strong>\1</strong>", escaped)
    return escaped


def esc(text):
    return html.escape(text, quote=True)


def slug_of(pkg_name):
    base = pkg_name.split("moonbitstack/", 1)[-1]
    return re.sub(r"[^a-z0-9]+", "-", base.lower()).strip("-")


def anchor_id(pkg_name, name):
    raw = slug_of(pkg_name) + "-" + name
    return re.sub(r"[^a-z0-9]+", "-", raw.lower()).strip("-")


def coverage_name(pkg_name, item_name):
    return pkg_name + "::" + item_name


def desc_html(docs, keys, fallback):
    for key in keys:
        if key in docs:
            return "<p>" + inline(docs[key]) + "</p>"
    return "<p>" + inline(fallback) + "</p>"


def render_attrs(attrs):
    if not attrs:
        return ""
    lines = "".join("<div>" + esc(a) + "</div>" for a in attrs)
    return '<div class="api-attrs">' + lines + "</div>"


def render_entry(pkg_name, item, docs, is_method=False, is_impl=False):
    anchor = anchor_id(pkg_name, item.name)
    kind_label = KIND_LABEL.get(item.kind, item.kind)
    kind_class = KIND_CLASS.get(item.kind, "kind-value")
    classes = "api-entry"
    if is_method:
        classes += " is-method"
    parts = ['<article class="' + classes + '" id="' + anchor + '">']
    parts.append(
        '<div class="api-sig"><span class="api-kind ' + kind_class + '">' + esc(kind_label) + "</span>"
        '<span class="sig-text">' + esc(item.sig) + "</span>"
        '<a class="anchor" href="#' + anchor + '" aria-label="Link to ' + esc(item.name) + '">#</a></div>'
    )
    if item.attrs:
        parts.append(render_attrs(item.attrs))
    if is_impl:
        fallback = "Trait implementation."
        keys = []
    else:
        fallback = "Public " + kind_label + " of `" + pkg_name + "`."
        keys = [coverage_name(pkg_name, item.name)]
        if "::" in item.name:
            keys.append(coverage_name(pkg_name, item.name.split("::")[-1]))
        else:
            keys.append(item.name)
    parts.append('<div class="api-desc">' + desc_html(docs, keys, fallback) + "</div>")

    if item.fields:
        parts.append('<ul class="api-members">')
        for field in item.fields:
            parts.append('<li><span class="m-name">' + esc(field) + "</span></li>")
        parts.append("</ul>")
    if item.variants:
        parts.append('<ul class="api-members">')
        for variant in item.variants:
            parts.append('<li><span class="m-name">' + esc(variant) + "</span></li>")
        parts.append("</ul>")
    if item.impls:
        impl_text = ", ".join("<span>" + esc(t) + "</span>" for t in sorted(item.impls))
        parts.append('<div class="api-impls">Implements: ' + impl_text + "</div>")
    parts.append("</article>")
    return "\n".join(parts)


def render_impl_entry(pkg_name, line, trait_part, target, docs):
    kind_label = "impl"
    name = "impl " + trait_part + " for " + target
    anchor = anchor_id(pkg_name, name)
    parts = ['<article class="api-entry" id="' + anchor + '">']
    parts.append(
        '<div class="api-sig"><span class="api-kind kind-trait">' + esc(kind_label) + "</span>"
        '<span class="sig-text">' + esc(line) + "</span>"
        '<a class="anchor" href="#' + anchor + '" aria-label="Link to ' + esc(name) + '">#</a></div>'
    )
    desc = "Implements `" + trait_part + "` for `" + target + "`."
    parts.append('<div class="api-desc"><p>' + inline(desc) + "</p></div>")
    parts.append("</article>")
    return "\n".join(parts)


def render_package(pkg_name, folder_rel, plate, blurb):
    pkg_slug = slug_of(pkg_name)
    folder = ROOT / folder_rel
    mbti_path = folder / "pkg.generated.mbti"
    if mbti_path.exists():
        values, types, errors, traits, aliases, impls = parse_mbti(
            mbti_path.read_text(encoding="utf-8")
        )
    else:
        values = parse_source_fallback(folder)
        types, errors, traits, aliases, impls = [], [], [], [], []
    docs = docs_for(folder, pkg_name)

    nav = ['<div class="api-nav-group">']
    nav.append('<a href="#pkg-' + pkg_slug + '">' + esc(pkg_name.replace("moonbitstack/", "")) + "</a>")
    nav.append('<div class="api-nav-items">')

    body = ['<section class="api-pkg" id="pkg-' + pkg_slug + '">']
    entries_count = 0
    missing = []

    def count_entry(item):
        nonlocal entries_count
        entries_count += 1

    all_top = values + types + errors + traits + aliases
    for item in all_top:
        count_entry(item)
        for method in item.methods:
            count_entry(method)
    count_impls = len(impls)

    body.append('<header class="pkg-head">')
    body.append('<span class="plate-no">Plate ' + plate + " · " + str(entries_count + count_impls) + " entries</span>")
    body.append("<h2>" + esc(pkg_name) + "</h2>")
    body.append('<div class="pkg-path">package "' + esc(pkg_name) + '" · ' + esc(folder_rel) + "/moon.pkg</div>")
    body.append("<p>" + inline(blurb) + "</p>")
    body.append("</header>")

    def add_nav(anchor, label, sub=False):
        cls = ' class="sub"' if sub else ""
        nav.append('<a' + cls + ' href="#' + anchor + '">' + esc(label) + "</a>")

    def group(title, slug, render_fn, items):
        if not items:
            return
        body.append('<div class="api-group">')
        body.append('<h3 class="api-group-title" id="' + pkg_slug + "-group-" + slug + '">' + esc(title) + "</h3>")
        for item in items:
            render_fn(item)
        body.append("</div>")

    def render_simple(item):
        body.append(render_entry(pkg_name, item, docs))
        add_nav(anchor_id(pkg_name, item.name), item.name, sub=True)
        if coverage_name(pkg_name, item.name) not in docs:
            missing.append((pkg_name, item.name, item.sig))

    def render_type_like(item):
        body.append(render_entry(pkg_name, item, docs))
        add_nav(anchor_id(pkg_name, item.name), item.name, sub=True)
        if coverage_name(pkg_name, item.name) not in docs:
            missing.append((pkg_name, item.name, item.sig))
        for method in sorted(item.methods, key=lambda m: m.name):
            body.append(render_entry(pkg_name, method, docs, is_method=True))
            add_nav(anchor_id(pkg_name, method.name), method.name, sub=True)
            if coverage_name(pkg_name, method.name) not in docs:
                missing.append((pkg_name, method.name, method.sig))

    group("Values", "values", render_simple, values)
    group("Types", "types", render_type_like, types)
    group("Errors", "errors", render_type_like, errors)
    group("Traits", "traits", render_type_like, traits)
    group("Type aliases", "aliases", render_simple, aliases)

    if impls:
        body.append('<div class="api-group">')
        body.append('<h3 class="api-group-title" id="' + pkg_slug + '-group-impls">Trait implementations</h3>')
        for line, trait_part, target, attrs in sorted(impls, key=lambda x: x[0]):
            body.append(render_impl_entry(pkg_name, line, trait_part, target, docs))
            add_nav(anchor_id(pkg_name, "impl " + trait_part + " for " + target), line, sub=True)
        body.append("</div>")

    body.append("</section>")
    nav.append("</div>")
    nav.append("</div>")
    return "\n".join(nav), "\n".join(body), entries_count + count_impls, missing


def build():
    template = TEMPLATE.read_text(encoding="utf-8")
    nav_parts = []
    body_parts = []
    total_entries = 0
    all_missing = []
    for pkg_name, folder_rel, plate, blurb in PACKAGES:
        nav, body, count, missing = render_package(pkg_name, folder_rel, plate, blurb)
        nav_parts.append(nav)
        body_parts.append(body)
        total_entries += count
        all_missing.extend(missing)

    meta = (
        "<span><strong>" + str(len(PACKAGES)) + "</strong> packages</span>"
        "<span><strong>" + str(total_entries) + "</strong> public entries</span>"
        "<span><strong>4</strong> build targets</span>"
        "<span>generated by <code>scripts/gen_api.py</code></span>"
    )
    page = template.replace("<!-- API_NAV -->", "\n".join(nav_parts))
    page = page.replace("<!-- API_META -->", meta)
    page = page.replace("<!-- API_BODY -->", "\n".join(body_parts))
    if "<!--SHELL_TOP-->" in page:
        print(
            "template still contains shell placeholders; expand the page shell first",
            file=sys.stderr,
        )
        return 1
    OUT.write_text(page, encoding="utf-8", newline="\n")
    print(f"wrote {OUT.relative_to(ROOT).as_posix()}: {len(PACKAGES)} packages, {total_entries} entries")
    if all_missing:
        print("missing doc comments:", file=sys.stderr)
        for pkg, name, sig in all_missing:
            print(f"  {pkg} :: {name}  [{sig}]", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(build())
