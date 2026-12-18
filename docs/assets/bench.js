// moontest docs — verification bench.
// Imports the freshly compiled MoonBit module (engine/moontest.js, built from
// src/examples/browser by the Docs workflow) and renders real return values.

const $ = (id) => document.getElementById(id);
const root = document.documentElement;

function lang() {
  return root.getAttribute("lang") === "zh" ? "zh" : "en";
}

function t(en, zh) {
  return lang() === "zh" ? zh : en;
}

function pretty(raw) {
  try {
    return JSON.stringify(JSON.parse(raw), null, 2);
  } catch (e) {
    return raw;
  }
}

const JSON_TOKEN = /("(?:\\u[a-fA-F0-9]{4}|\\[^u]|[^\\"])*"(?=\s*:))|("(?:\\u[a-fA-F0-9]{4}|\\[^u]|[^\\"])*")|(-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?)|(\btrue\b|\bfalse\b|\bnull\b)/g;

function appendJson(node, text) {
  JSON_TOKEN.lastIndex = 0;
  let last = 0;
  let m;
  while ((m = JSON_TOKEN.exec(text)) !== null) {
    if (m.index > last) node.appendChild(document.createTextNode(text.slice(last, m.index)));
    const span = document.createElement("span");
    span.className = m[1] ? "j-key" : m[2] ? "j-str" : m[3] ? "j-num" : "j-lit";
    span.textContent = m[0];
    node.appendChild(span);
    last = m.index + m[0].length;
  }
  if (last < text.length) node.appendChild(document.createTextNode(text.slice(last)));
}

function make(tag, cls, text) {
  const node = document.createElement(tag);
  if (cls) node.className = cls;
  if (text !== undefined && text !== null) node.textContent = text;
  return node;
}

let api = null;
const engineNote = $("engine-note");
try {
  api = await import("../engine/moontest.js");
} catch (e) {
  api = null;
  if (engineNote) engineNote.classList.remove("is-hidden");
}

const verdictWords = {
  consensus: ["AGREES", "一致"],
  dissent: ["DISSENTS", "异议"],
  waived: ["WAIVED", "豁免"],
  fault: ["FAULT", "故障"],
  absent: ["ABSENT", "缺席"],
};

function candidateMask() {
  let mask = 0;
  document.querySelectorAll("[data-cand]").forEach((box) => {
    if (box.checked) mask |= 1 << parseInt(box.getAttribute("data-cand"), 10);
  });
  return mask;
}

function syncOutputs() {
  const pairs = [
    ["quorum", "quorum-val"],
    ["load", "load-val"],
    ["threshold", "threshold-val"],
    ["seed", "seed-val"],
  ];
  pairs.forEach(([inputId, outId]) => {
    const input = $(inputId);
    const out = $(outId);
    if (input && out) out.textContent = input.value;
  });
}

function renderArbitrate() {
  const stamp = $("verdict-stamp");
  const table = $("cand-table");
  const msgList = $("msg-list");
  if (!stamp || !table || !msgList) return;
  if (!api) {
    stamp.className = "verdict-stamp fail";
    stamp.innerHTML = "NO ENGINE<small>LIVE MODULE NOT BUILT</small>";
    table.replaceChildren();
    msgList.replaceChildren(
      make("li", "", t("docs/engine/moontest.js is missing in this preview.", "此预览中缺少 docs/engine/moontest.js。"))
    );
    return;
  }
  const topology = $("topo").value;
  const scenario = $("scenario").value;
  const norm = $("norm").value;
  const minQuorum = parseInt($("quorum").value, 10);
  const load = parseInt($("load").value, 10);
  const waiver = $("waiver").checked;
  const mask = candidateMask();
  let result;
  try {
    result = JSON.parse(api.demo_arbitrate(topology, minQuorum, mask, scenario, norm, waiver, load));
  } catch (e) {
    stamp.className = "verdict-stamp fail";
    stamp.innerHTML = "ERROR<small>MODULE EXCEPTION</small>";
    msgList.replaceChildren(make("li", "", String(e)));
    return;
  }
  const passed = !!result.passed;
  stamp.className = "verdict-stamp " + (passed ? "pass" : "fail");
  stamp.innerHTML = "";
  stamp.append(
    document.createTextNode(passed ? t("PASS", "合格") : t("FAIL", "超差")),
    Object.assign(document.createElement("small"), {
      textContent: passed ? "IN TOLERANCE" : "OUT OF TOLERANCE",
    })
  );
  const factTopology = $("fact-topology");
  const factNorm = $("fact-normalizer");
  const factWaived = $("fact-waived");
  const factScenario = $("fact-scenario");
  if (factTopology) factTopology.textContent = result.topology;
  if (factNorm) factNorm.textContent = result.normalizer;
  if (factWaived) factWaived.textContent = result.waived.length ? result.waived.join(", ") : "—";
  if (factScenario) factScenario.textContent = result.scenario;

  msgList.replaceChildren();
  (result.mismatches || []).forEach((text) => msgList.append(make("li", "", text)));
  (result.faults || []).forEach((fault) => {
    const waived = (result.waived || []).includes(fault.subject);
    const line =
      t("fault", "故障") +
      " · " +
      fault.subject +
      " → " +
      fault.kind +
      (waived ? t(" (recorded and waived)", "（已登记并豁免）") : t(" (blocking)", "（阻断）"));
    msgList.append(make("li", "", line));
  });
  if (!msgList.children.length) {
    msgList.append(
      make("li", "ok", t("No mismatches. Every enabled candidate agrees under the active normalizer.", "无失配：所有启用的候选在所选归一化器下达成一致。"))
    );
  }

  table.replaceChildren();
  const head = make("div", "cand-row is-head");
  head.append(make("div", "", t("Subject", "受试体")), make("div", "", t("Verdict", "裁定")), make("div", "", t("Reading / normalized", "原始读数 / 归一化结果")));
  table.append(head);
  (result.candidates || []).forEach((cand) => {
    const row = make("div", "cand-row");
    const idCell = make("div", "c-id");
    idCell.append(document.createTextNode(cand.id));
    const sub = document.createElement("small");
    sub.textContent = cand.label;
    idCell.append(sub);
    const verdictCell = make("div");
    const words = verdictWords[cand.verdict] || [cand.verdict, cand.verdict];
    verdictCell.append(make("span", "verdict-chip " + cand.verdict, t(words[0], words[1])));
    const rawCell = make("div", "c-raw");
    if (cand.raw) {
      const rawBlock = make("div", "j-block");
      appendJson(rawBlock, pretty(cand.raw));
      rawCell.append(rawBlock);
      if (cand.normalized) {
        const normBlock = make("div", "c-norm j-block");
        const normLabel = make("span", "j-label", t("normalized → ", "归一化 → "));
        normBlock.append(normLabel);
        appendJson(normBlock, pretty(cand.normalized));
        rawCell.append(normBlock);
      }
    } else {
      rawCell.textContent = "—";
    }
    row.append(idCell, verdictCell, rawCell);
    table.append(row);
  });
}

function renderNorm() {
  const mode = $("norm-mode");
  const payload = $("payload");
  const out = $("norm-out");
  if (!mode || !payload || !out) return;
  if (!api) {
    out.replaceChildren();
    appendJson(out, JSON.stringify({ ok: false, error: "engine not loaded" }, null, 2));
    return;
  }
  let res;
  try {
    res = JSON.parse(api.demo_normalize(mode.value, payload.value));
  } catch (e) {
    out.textContent = JSON.stringify({ ok: false, error: String(e) }, null, 2);
    return;
  }
  if (!res.ok) {
    out.textContent = JSON.stringify(res, null, 2);
    return;
  }
  out.replaceChildren();
  appendJson(out, pretty(res.normalized));
}

function renderShrink() {
  const kind = $("shrink-kind");
  const threshold = $("threshold");
  const seed = $("seed");
  const ruler = $("ruler");
  const status = $("shrink-status");
  if (!kind || !threshold || !seed || !ruler) return;
  ruler.replaceChildren();
  if (!api) {
    $("raw-val").textContent = "—";
    $("shrunk-val").textContent = "—";
    $("shrink-status").textContent = t("engine missing", "缺少引擎模块");
    return;
  }
  const max = 100;
  const runs = 100;
  let res;
  try {
    res = JSON.parse(
      api.demo_shrink(kind.value, parseInt(threshold.value, 10), max, runs, parseInt(seed.value, 10))
    );
  } catch (e) {
    $("shrink-status").textContent = String(e);
    return;
  }
  $("raw-run").textContent = res.raw_run ? "#" + res.raw_run : "—";
  $("runs-used").textContent = String(res.runs_used);
  $("seed-out").textContent = String(parseInt(seed.value, 10));
  if (res.passed) {
    $("raw-val").textContent = "—";
    $("shrunk-val").textContent = t("none", "无反例");
    $("shrink-status").textContent = t("no failure in " + runs + " runs", runs + " 轮内未否证");
    $("shrink-msg").textContent = t(
      "The property held for every sample in this run; move the threshold to force a counterexample.",
      "本次运行中该性质始终成立；调整阈值以触发反例。"
    );
    return;
  }
  const raw = res.raw_first_failure;
  const shrunk = res.shrunk_counterexample;
  $("raw-val").textContent = raw === null || raw === undefined ? "—" : String(raw);
  $("shrunk-val").textContent = shrunk === null || shrunk === undefined ? "—" : String(shrunk);
  $("shrink-status").textContent = t("falsified · shrunk", "已否证 · 已缩减");
  $("shrink-msg").textContent = res.failure_msg || "";
  const addMark = (value, cls, label) => {
    if (value === null || value === undefined) return;
    const pos = Math.min(94, Math.max(6, (Number(value) / max) * 100));
    const mark = make("span", "ruler-mark " + cls, label + " " + value);
    mark.style.left = pos + "%";
    ruler.append(mark);
  };
  if (raw !== shrunk) {
    addMark(raw, "raw", t("first draw", "首次抽样"));
  }
  addMark(shrunk, "shrunk", t("counterexample", "反例"));
}

function wire() {
  const rigControls = ["topo", "scenario", "norm", "quorum", "load", "waiver"];
  rigControls.forEach((id) => {
    const node = $(id);
    if (!node) return;
    node.addEventListener("input", () => {
      syncOutputs();
      renderArbitrate();
    });
    node.addEventListener("change", () => {
      syncOutputs();
      renderArbitrate();
    });
  });
  document.querySelectorAll("[data-cand]").forEach((box) => {
    box.addEventListener("change", renderArbitrate);
  });
  const normMode = $("norm-mode");
  const payload = $("payload");
  if (normMode) normMode.addEventListener("change", renderNorm);
  if (payload) payload.addEventListener("input", renderNorm);
  const shrinkControls = ["shrink-kind", "threshold", "seed"];
  shrinkControls.forEach((id) => {
    const node = $(id);
    if (!node) return;
    node.addEventListener("input", () => {
      syncOutputs();
      renderShrink();
    });
    node.addEventListener("change", () => {
      syncOutputs();
      renderShrink();
    });
  });
  document.addEventListener("click", (ev) => {
    if (ev.target.closest && ev.target.closest("[data-lang-btn]")) {
      setTimeout(() => {
        renderArbitrate();
        renderNorm();
        renderShrink();
      }, 0);
    }
  });
  syncOutputs();
  renderArbitrate();
  renderNorm();
  renderShrink();
}

if (document.readyState === "loading") {
  document.addEventListener("DOMContentLoaded", wire);
} else {
  wire();
}
