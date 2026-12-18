// moontest documentation site — shared interactions.
// Theme/timezone instrument panel, language detection, scrollbar rail state,
// selection protection, copy buttons and the API reference filter.

(function () {
  "use strict";

  const root = document.documentElement;
  const body = document.body;
  const THEME_KEY = "mt-theme";
  const TZ_KEY = "mt-tz";
  const LANG_KEY = "mt-lang";
  const scheduleStart = 7;
  const scheduleEnd = 19;

  function store(key, value) {
    try {
      sessionStorage.setItem(key, value);
    } catch (e) {
      /* storage may be unavailable */
    }
  }

  function load(key) {
    try {
      return sessionStorage.getItem(key);
    } catch (e) {
      return null;
    }
  }

  // ---- language -------------------------------------------------------------
  const titleEn = document.title;
  const titleZh = body ? body.getAttribute("data-title-zh") : null;
  let lang = load(LANG_KEY);
  if (lang !== "zh" && lang !== "en") {
    const preferred = (navigator.languages && navigator.languages[0]) || navigator.language || "en";
    lang = preferred.toLowerCase().startsWith("zh") ? "zh" : "en";
  }

  const originals = new WeakMap();

  function applyLanguage(next) {
    lang = next === "zh" ? "zh" : "en";
    root.setAttribute("lang", lang);
    document.querySelectorAll("[data-zh]").forEach((el) => {
      if (!originals.has(el)) originals.set(el, el.textContent);
      el.textContent = lang === "zh" ? el.getAttribute("data-zh") : originals.get(el);
    });
    document.querySelectorAll("[data-zh-aria]").forEach((el) => {
      if (!originals.has(el)) originals.set(el, el.getAttribute("aria-label") || "");
      el.setAttribute(
        "aria-label",
        lang === "zh" ? el.getAttribute("data-zh-aria") : originals.get(el)
      );
    });
    document.querySelectorAll("[data-lang-btn]").forEach((btn) => {
      btn.setAttribute("aria-pressed", btn.getAttribute("data-lang-btn") === lang ? "true" : "false");
    });
    document.title = lang === "zh" && titleZh ? titleZh : titleEn;
    updateStatus();
  }

  document.querySelectorAll("[data-lang-btn]").forEach((btn) => {
    btn.addEventListener("click", () => {
      const next = btn.getAttribute("data-lang-btn");
      store(LANG_KEY, next);
      applyLanguage(next);
    });
  });

  // ---- theme + timezone -----------------------------------------------------
  let mode = load(THEME_KEY) || "system";
  if (!["system", "light", "dark", "scheduled"].includes(mode)) mode = "system";
  let timezone = load(TZ_KEY) || "";

  function validTimezone(tz) {
    if (!tz) return true;
    try {
      new Intl.DateTimeFormat("en", { timeZone: tz }).format(new Date());
      return true;
    } catch (e) {
      return false;
    }
  }

  function timeParts(tz) {
    const options = { hour12: false, hour: "2-digit", minute: "2-digit" };
    try {
      if (tz) options.timeZone = tz;
      const parts = new Intl.DateTimeFormat("en-GB", options).formatToParts(new Date());
      let hour = 0;
      let minute = "00";
      parts.forEach((p) => {
        if (p.type === "hour") hour = parseInt(p.value, 10) % 24;
        if (p.type === "minute") minute = p.value;
      });
      return { hour, text: String(hour).padStart(2, "0") + ":" + minute };
    } catch (e) {
      const now = new Date();
      return {
        hour: now.getHours(),
        text: String(now.getHours()).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0"),
      };
    }
  }

  function effectiveMode(tz) {
    if (mode === "light") return { dark: false, label: lang === "zh" ? "浅色" : "light" };
    if (mode === "dark") return { dark: true, label: lang === "zh" ? "深色" : "dark" };
    if (mode === "scheduled") {
      const hour = timeParts(tz).hour;
      const day = hour >= scheduleStart && hour < scheduleEnd;
      return {
        dark: !day,
        label: day ? (lang === "zh" ? "白班 07–19" : "day shift 07–19") : lang === "zh" ? "夜班 19–07" : "night shift 19–07",
      };
    }
    const prefersDark = window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches;
    return { dark: !!prefersDark, label: lang === "zh" ? "跟随系统" : "system" };
  }

  function resolveTheme() {
    const tzOk = validTimezone(timezone);
    const tzForUse = tzOk ? timezone : "";
    const result = effectiveMode(tzForUse);
    root.setAttribute("data-theme", result.dark ? "dark" : "light");
    root.setAttribute("data-mode", mode);
    root.setAttribute("data-tz-ok", tzOk ? "true" : "false");
    const radios = document.querySelectorAll('input[name="mt-theme"]');
    radios.forEach((radio) => {
      radio.checked = radio.value === mode;
    });
    const tzInput = document.getElementById("mt-tz");
    if (tzInput && document.activeElement !== tzInput) tzInput.value = timezone;
    updateStatus(result, tzForUse);
    applyStateMarks();
  }

  function applyStateMarks() {
    document.querySelectorAll("[data-mode-mark]").forEach((el) => {
      el.classList.toggle("is-on", el.getAttribute("data-mode-mark") === mode);
    });
  }

  function updateStatus(result, tzForUse) {
    const status = document.getElementById("mt-status");
    if (!status) return;
    const tzOk = validTimezone(timezone);
    const tzLabel = timezone || (lang === "zh" ? "浏览器本地时区" : "browser local zone");
    const clock = timeParts(tzOk ? timezone : "");
    if (!tzOk) {
      status.classList.add("is-bad");
      status.textContent =
        lang === "zh"
          ? "无法识别 IANA 时区“" + timezone + "”，已回退浏览器本地时区。"
          : "Unknown IANA time zone \u201c" + timezone + "\u201d; using the browser local zone.";
      return;
    }
    status.classList.remove("is-bad");
    const res = result || effectiveMode(tzForUse === undefined ? timezone : tzForUse);
    if (lang === "zh") {
      status.textContent =
        "当前：" +
        res.label +
        " · " +
        tzLabel +
        " " +
        clock.text +
        " · 偏好存于本次标签页会话（sessionStorage）。";
    } else {
      status.textContent =
        "Active: " +
        res.label +
        " · " +
        tzLabel +
        " " +
        clock.text +
        " · preference is scoped to this tab session (sessionStorage).";
    }
  }

  document.querySelectorAll('input[name="mt-theme"]').forEach((radio) => {
    radio.addEventListener("change", () => {
      if (!radio.checked) return;
      mode = radio.value;
      store(THEME_KEY, mode);
      resolveTheme();
    });
  });

  const tzInput = document.getElementById("mt-tz");
  const tzApply = document.getElementById("mt-tz-apply");
  function applyTimezone() {
    if (!tzInput) return;
    const value = tzInput.value.trim();
    if (value && !validTimezone(value)) {
      tzInput.setAttribute("aria-invalid", "true");
      const status = document.getElementById("mt-status");
      if (status) {
        status.classList.add("is-bad");
        status.textContent =
          lang === "zh"
            ? "无法识别 IANA 时区\u201c" + value + "\u201d，时区未修改；仍使用 " + (timezone || "浏览器本地时区") + "。"
            : "Unknown IANA time zone \u201c" + value + "\u201d; the zone was not changed and " + (timezone || "the browser local zone") + " stays active.";
      }
      return;
    }
    tzInput.removeAttribute("aria-invalid");
    timezone = value;
    if (value) store(TZ_KEY, value);
    else {
      try {
        sessionStorage.removeItem(TZ_KEY);
      } catch (e) {
        /* ignore */
      }
    }
    resolveTheme();
  }
  if (tzApply) tzApply.addEventListener("click", applyTimezone);
  if (tzInput) {
    tzInput.addEventListener("keydown", (ev) => {
      if (ev.key === "Enter") {
        ev.preventDefault();
        applyTimezone();
      }
    });
  }

  if (window.matchMedia) {
    const query = window.matchMedia("(prefers-color-scheme: dark)");
    if (query.addEventListener) query.addEventListener("change", resolveTheme);
    else if (query.addListener) query.addListener(resolveTheme);
  }
  setInterval(resolveTheme, 30000);

  const control = document.querySelector(".control");
  if (control) {
    document.addEventListener("click", (ev) => {
      if (control.open && !control.contains(ev.target)) control.open = false;
    });
    document.addEventListener("keydown", (ev) => {
      if (ev.key === "Escape" && control.open) control.open = false;
    });
  }

  // ---- scrollbar rail state -------------------------------------------------
  function markScroll() {
    root.classList.toggle("at-top", window.scrollY === 0);
  }
  window.addEventListener("scroll", markScroll, { passive: true });
  markScroll();

  // ---- selection, drag and whole-page Ctrl+A protections --------------------
  document.addEventListener("dragstart", (ev) => {
    const target = ev.target;
    if (target && target.closest && target.closest("img, svg, canvas, a")) {
      ev.preventDefault();
    }
  });

  document.addEventListener("keydown", (ev) => {
    if (!(ev.ctrlKey || ev.metaKey) || ev.key.toLowerCase() !== "a") return;
    const el = ev.target;
    const editable =
      el && (el.tagName === "INPUT" || el.tagName === "TEXTAREA" || el.tagName === "SELECT" || el.isContentEditable);
    if (editable) return;
    ev.preventDefault();
    const selection = window.getSelection();
    if (!selection) return;
    const anchor = selection.anchorNode;
    const holder = anchor && (anchor.nodeType === 1 ? anchor : anchor.parentElement);
    const pre = holder && holder.closest ? holder.closest("pre") : null;
    if (pre) {
      const range = document.createRange();
      range.selectNodeContents(pre);
      selection.removeAllRanges();
      selection.addRange(range);
    } else {
      selection.removeAllRanges();
    }
  });

  // ---- copy buttons ---------------------------------------------------------
  document.addEventListener("click", (ev) => {
    const btn = ev.target.closest && ev.target.closest("[data-copy]");
    if (!btn) return;
    const sel = btn.getAttribute("data-copy");
    let text = "";
    if (sel === "self") {
      const frame = btn.closest(".code-frame");
      const code = frame ? frame.querySelector("pre code") : null;
      text = code ? code.textContent : "";
    } else {
      const target = document.querySelector(sel);
      text = target ? target.textContent : "";
    }
    const done = () => {
      if (btn.dataset.busy) return;
      const label = btn.textContent;
      btn.dataset.busy = "1";
      btn.textContent = lang === "zh" ? "已抄录" : "Copied";
      setTimeout(() => {
        btn.textContent = label;
        delete btn.dataset.busy;
      }, 1400);
    };
    if (navigator.clipboard && navigator.clipboard.writeText) {
      navigator.clipboard.writeText(text.trim()).then(done, done);
    } else {
      done();
    }
  });

  // ---- API reference filter -------------------------------------------------
  const filter = document.getElementById("api-filter");
  if (filter) {
    const entries = Array.from(document.querySelectorAll(".api-entry"));
    const groups = Array.from(document.querySelectorAll(".api-group"));
    const packages = Array.from(document.querySelectorAll(".api-pkg"));
    const empty = document.getElementById("api-empty");
    const navGroups = Array.from(document.querySelectorAll(".api-nav-group"));
    const applyFilter = () => {
      const q = filter.value.trim().toLowerCase();
      let shown = 0;
      entries.forEach((entry) => {
        const hit = !q || entry.textContent.toLowerCase().includes(q);
        entry.classList.toggle("is-hidden", !hit);
        if (hit) shown += 1;
      });
      groups.forEach((group) => {
        const has = group.querySelector(".api-entry:not(.is-hidden)");
        group.classList.toggle("is-hidden", !has);
      });
      packages.forEach((pkg) => {
        const has = pkg.querySelector(".api-entry:not(.is-hidden)");
        pkg.classList.toggle("is-hidden", !!q && !has);
      });
      navGroups.forEach((nav) => {
        const items = Array.from(nav.querySelectorAll(".api-nav-items a"));
        let any = false;
        items.forEach((a) => {
          const id = a.getAttribute("href").slice(1);
          const target = document.getElementById(id);
          const hit = !q || !target || !target.classList.contains("is-hidden");
          a.classList.toggle("is-hidden", !!q && !hit);
          if (hit) any = true;
        });
        nav.classList.toggle("is-hidden", !!q && !any);
      });
      if (empty) {
        empty.classList.toggle("is-shown", shown === 0);
        empty.textContent =
          lang === "zh"
            ? "没有匹配的条目。"
            : "No entry matches that filter.";
      }
    };
    filter.addEventListener("input", applyFilter);
  }

  // ---- MoonBit syntax colouring (textContent is preserved for copy) --------
  const MB_TOKEN = /(\/\/[^\n]*)|("(?:\\.|[^"\\])*")|(#\|[^\n]*)|(^[ \t]*#[A-Za-z_][\w.]*(?:\([^)\n]*\))?)|(@[A-Za-z_]\w*(?:::[A-Za-z_]\w*)?)|(\b(?:test|async|fn|let|mut|if|else|while|for|in|match|try|catch|raise|pub|priv|impl|trait|struct|enum|type|typealias|suberror|guard|return|break|continue|true|false|ignore)\b)|(\b\d[\d_]*(?:\.\d+)?(?:[eE][+-]?\d+)?(?:[uUlL])?\b)|(\b[A-Z][A-Za-z0-9_]*\b)/gm;
  function highlightMoonBit(code) {
    const raw = code.textContent;
    if (!raw || code.dataset.highlighted) return;
    const frag = document.createDocumentFragment();
    MB_TOKEN.lastIndex = 0;
    let last = 0;
    let m;
    while ((m = MB_TOKEN.exec(raw)) !== null) {
      if (m.index > last) frag.appendChild(document.createTextNode(raw.slice(last, m.index)));
      const cls = m[1]
        ? "tok-com"
        : m[2]
          ? "tok-str"
          : m[3]
            ? "tok-str"
            : m[4]
              ? "tok-attr"
              : m[5]
                ? "tok-pkg"
                : m[6]
                  ? "tok-kw"
                  : m[7]
                    ? "tok-num"
                    : "tok-type";
      const span = document.createElement("span");
      span.className = cls;
      span.textContent = m[0];
      frag.appendChild(span);
      last = m.index + m[0].length;
    }
    if (last < raw.length) frag.appendChild(document.createTextNode(raw.slice(last)));
    code.replaceChildren(frag);
    code.dataset.highlighted = "1";
  }
  document.querySelectorAll('pre[data-lang="mbt"] code').forEach(highlightMoonBit);

  // ---- boot ---------------------------------------------------------------
  applyLanguage(lang);
  resolveTheme();
  applyLanguage(lang);
})();
