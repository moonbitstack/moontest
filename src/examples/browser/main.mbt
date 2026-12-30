// Thin foreign-library package that re-exposes moontest's differential
// arbitration, normalization, and property shrinking to the docs site.
// Built with `moon build --target js --release src/examples/browser`; the
// docs workflow copies the generated module to docs/engine/moontest.js.

///|
priv struct Kernel {
  id : String
  label : String
  caps : Array[String]
  sep_style : Int32
  uuid : String
  stamp : String
  variant : String
  scenario : String
}

///|
fn load_value(load : Int32) -> Double {
  let n = if load < 1 { 1 } else if load > 12 { 12 } else { load }
  n.to_double() * 0.37
}

///|
fn stimulus(load : Int32) -> Json {
  Json::object({
    "weights": Json::array([
      Json::number(0.5),
      Json::number(1.25),
      Json::number(2.0),
      Json::number(0.75),
      Json::number(1.0),
    ]),
    "values": Json::array([
      Json::number(1.1),
      Json::number(2.2),
      Json::number(3.3),
      Json::number(4.4),
      Json::number(load_value(load)),
    ]),
  })
}

///|
fn values_of(input : Json) -> (Array[Double], Array[Double]) {
  let weights : Array[Double] = match input {
    Object(m) =>
      match m.get("weights") {
        Some(Array(items)) =>
          items.map(x => {
            match x {
              Number(v, ..) => v
              _ => 0.0
            }
          })
        _ => []
      }
    _ => []
  }
  let values : Array[Double] = match input {
    Object(m) =>
      match m.get("values") {
        Some(Array(items)) =>
          items.map(x => {
            match x {
              Number(v, ..) => v
              _ => 0.0
            }
          })
        _ => []
      }
    _ => []
  }
  (weights, values)
}

///|
fn dot_order(
  weights : Array[Double],
  values : Array[Double],
  reverse : Bool,
) -> Double {
  let n = if weights.length() < values.length() {
    weights.length()
  } else {
    values.length()
  }
  let mut acc = 0.0
  for i = 0; i < n; i = i + 1 {
    let idx = if reverse { n - 1 - i } else { i }
    acc = acc + weights[idx] * values[idx]
  }
  acc
}

///|
fn kernel_score(kernel : Kernel, input : Json) -> Double {
  let (weights, values) = values_of(input)
  let base = match kernel.variant {
    "reordered" =>
      if kernel.scenario == "drift" {
        let n = if weights.length() < values.length() {
          weights.length()
        } else {
          values.length()
        }
        let mut acc : Float = Float::from_double(0.0)
        for i = 0; i < n; i = i + 1 {
          acc = acc +
            Float::from_double(weights[i]) * Float::from_double(values[i])
        }
        (acc / Float::from_double(3.0) + Float::from_double(7.0)).to_double()
      } else {
        dot_order(weights, values, false) / 3.0 + 7.0
      }
    "legacy" =>
      match kernel.scenario {
        "outlier" => dot_order(weights, values, false) / 3.0 + 7.25
        "split" => dot_order(weights, values, false) / 3.0 + 7.5
        _ => dot_order(weights, values, false) / 3.0 + 7.0
      }
    _ => dot_order(weights, values, false) / 3.0 + 7.0
  }
  base
}

///|
fn kernel_output(kernel : Kernel, input : Json) -> Json {
  let score = kernel_score(kernel, input)
  let keep_volatile = kernel.scenario == "volatile"
  let (trace_id, stamp, artifact) = if keep_volatile {
    (
      kernel.uuid,
      kernel.stamp,
      if kernel.sep_style == 0 {
        "C:\\build\\runner\\out.json"
      } else {
        "C:/build/runner/out.json"
      },
    )
  } else {
    (
      "123e4567-e89b-12d3-a456-426614174000", "2026-12-18T01:02:03Z", "C:/build/runner/out.json",
    )
  }
  Json::object({
    "score": Json::number(score),
    "trace_id": Json::string(trace_id),
    "built_at": Json::string(stamp),
    "artifact": Json::string(artifact),
  })
}

///|
impl @diff.Subject for Kernel with fn name(self) {
  self.id
}

///|
impl @diff.Subject for Kernel with fn capabilities(self) {
  self.caps
}

///|
impl @diff.Subject for Kernel with fn invoke(self, input) {
  if self.variant == "legacy" && self.scenario == "fault" {
    raise @moontest.AssertionFailed(msg="malformed device frame", loc=self.id)
  }
  kernel_output(self, input)
}

///|
fn kernels(scenario : String) -> Array[Kernel] {
  [
    {
      id: "ref",
      label: "Reference",
      caps: ["f64", "core"],
      sep_style: 1,
      uuid: "123e4567-e89b-12d3-a456-426614174000",
      stamp: "2026-12-18T01:02:03Z",
      variant: "ref",
      scenario,
    },
    {
      id: "kahan",
      label: "Compensated",
      caps: ["f64", "core"],
      sep_style: 1,
      uuid: "223e4567-e89b-12d3-a456-426614174001",
      stamp: "2026-12-18T02:04:05Z",
      variant: "kahan",
      scenario,
    },
    {
      id: "reordered",
      label: "Reordered",
      caps: ["f64", "core"],
      sep_style: 1,
      uuid: "323e4567-e89b-12d3-a456-426614174002",
      stamp: "2026-12-18T03:06:07Z",
      variant: "reordered",
      scenario,
    },
    {
      id: "legacy",
      label: "Legacy",
      caps: ["f64", "legacy"],
      sep_style: 0,
      uuid: "423e4567-e89b-12d3-a456-426614174003",
      stamp: "2026-12-18T04:08:09Z",
      variant: "legacy",
      scenario,
    },
  ]
}

///|
fn parse_registry(doc : String) -> @diff.DeviationRegistry? {
  Some(@diff.DeviationRegistry::from_toml(doc)) catch {
    _ => None
  }
}

///|
fn normalizer_of(mode : String) -> &@moontest.Normalizer? {
  match mode {
    "scrub" => Some(@moontest.scrub_dynamic())
    "float" => Some(@moontest.float_tol(abs_tol=1.0e-6, rel_tol=1.0e-6))
    "dd128" => Some(@moontest.dd128_tol(abs_tol=1.0e-6, rel_tol=1.0e-6))
    _ => None
  }
}

///|
fn norm_json(norm : &@moontest.Normalizer?, j : Json) -> Json {
  match norm {
    Some(n) => n.normalize_json(j)
    None => j
  }
}

///|
fn norm_equal(norm : &@moontest.Normalizer?, a : Json, b : Json) -> Bool {
  match norm {
    Some(n) => n.equivalent(a, b)
    None => @moonjson.dumps(a, sort=true) == @moonjson.dumps(b, sort=true)
  }
}

///|
fn json_array_of_strings(items : Array[String]) -> Json {
  Json::array(items.map(s => Json::string(s)))
}

///|
/// Run the four-dimensional differential rig on the browser bench.
#export_name("demo_arbitrate")
pub fn demo_arbitrate(
  topology : String,
  min_quorum : Int32,
  mask : Int32,
  scenario : String,
  norm_mode : String,
  waiver : Bool,
  load : Int32,
) -> String {
  let input = stimulus(load)
  let all_kernels = kernels(scenario)
  let enabled : Array[Kernel] = []
  for i = 0; i < all_kernels.length(); i = i + 1 {
    if (mask & (1 << i)) != 0 {
      enabled.push(all_kernels[i])
    }
  }
  let reg_doc = if waiver {
    (
      #|[[deviations]]
      #|id = "DEV-LEGACY"
      #|subject = "legacy"
      #|reason = "tracked legacy rounding offset"
      #|resolved = false
    )
  } else {
    ""
  }
  let reg_opt = match parse_registry(reg_doc) {
    Some(r) => Some(r)
    None => None
  }
  let norm = normalizer_of(norm_mode)
  let topo = match topology {
    "oracle" => @diff.OracleVsCandidates(oracle="ref")
    "pairwise" =>
      @diff.PairwiseMatrix(capability_tags={
        "ref": ["f64", "core"],
        "kahan": ["f64", "core"],
        "reordered": ["f64", "core"],
        "legacy": ["f64", "legacy"],
      })
    "metamorphic" => @diff.Metamorphic(relations=["forward", "compensated"])
    _ => @diff.QuorumVoting(min_quorum~)
  }
  let runner = match reg_opt {
    Some(reg) => @diff.DiffRunner::new(topo, normalizer?=norm, deviations=reg)
    None => @diff.DiffRunner::new(topo, normalizer?=norm)
  }
  let subjects : Array[&@diff.Subject] = enabled.map(k => (k : &@diff.Subject))
  let (outcome, faults) = runner.run_classified(subjects, input) catch {
    e =>
      (
        {
          passed: false,
          consensus: None,
          mismatches: ["runner failed: \{e}"],
          waived: [],
        },
        [],
      )
  }
  let candidates : Array[Json] = []
  for i = 0; i < all_kernels.length(); i = i + 1 {
    let k = all_kernels[i]
    let on = (mask & (1 << i)) != 0
    let raw = if on && !(k.variant == "legacy" && scenario == "fault") {
      Some(kernel_output(k, input))
    } else {
      None
    }
    let verdict = if !on {
      "absent"
    } else {
      let faulted = faults.iter().any(f => f.subject == k.id)
      if outcome.waived.contains(k.id) {
        "waived"
      } else if faulted {
        "fault"
      } else {
        match (raw, outcome.consensus) {
          (Some(r), Some(c)) =>
            if norm_equal(norm, r, c) {
              "consensus"
            } else {
              "dissent"
            }
          _ => "dissent"
        }
      }
    }
    let raw_json = match raw {
      Some(j) => Json::string(@moonjson.dumps(j, sort=true))
      None => Json::null()
    }
    let normed_json = match raw {
      Some(j) =>
        if norm_mode == "none" {
          Json::null()
        } else {
          Json::string(@moonjson.dumps(norm_json(norm, j), sort=true))
        }
      None => Json::null()
    }
    candidates.push(
      Json::object({
        "id": Json::string(k.id),
        "label": Json::string(k.label),
        "enabled": Json::boolean(on),
        "verdict": Json::string(verdict),
        "raw": raw_json,
        "normalized": normed_json,
      }),
    )
  }
  let fault_json = faults.map(f => {
    let kind = match f.kind {
      @moonward.Refused => "Refused"
      @moonward.Broken => "Broken"
      _ => "Other"
    }
    Json::object({
      "subject": Json::string(f.subject),
      "kind": Json::string(kind),
      "detail": Json::string(f.detail),
    })
  })
  let consensus = match outcome.consensus {
    Some(c) => Json::string(@moonjson.dumps(c, sort=true))
    None => Json::null()
  }
  @moonjson.dumps(
    Json::object({
      "topology": Json::string(topology),
      "scenario": Json::string(scenario),
      "normalizer": Json::string(norm_mode),
      "min_quorum": Json::number(min_quorum.to_double()),
      "passed": Json::boolean(outcome.passed),
      "consensus": consensus,
      "mismatches": json_array_of_strings(outcome.mismatches),
      "waived": json_array_of_strings(outcome.waived),
      "faults": Json::array(fault_json),
      "candidates": Json::array(candidates),
    }),
  )
}

///|
/// Run the choice-stream property runner and report both the raw first
/// falsifying draw and the shrunk minimal counterexample.
#export_name("demo_shrink")
pub fn demo_shrink(
  kind : String,
  threshold : Int32,
  max_value : Int32,
  runs : Int32,
  seed : Int32,
) -> String {
  let max_v = if max_value > 1 { max_value } else { 100 }
  let run_count = if runs > 0 { runs } else { 100 }
  let limit = if threshold < 0 {
    0
  } else if threshold > max_v {
    max_v
  } else {
    threshold
  }
  let gen = @prop.Gen::int_range(0, max_v)
  let prop : (Int32) -> Bool raise = x => {
    match kind {
      "even" => x % 2 == 0
      _ => x < limit
    }
  }
  let seed_base = if seed < 0 { 1UL } else { seed.to_uint64() + 1UL }
  let report = @prop.check_prop(gen, prop, runs=run_count, seed=seed_base)
  let mut raw = -1
  let mut raw_run = 0
  for i = 0; i < run_count; i = i + 1 {
    let cs = @prop.ChoiceStream::from_seed(seed_base + i.to_uint64())
    let sample = (gen.draw)(cs)
    let ok = prop(sample) catch { _ => false }
    if !ok {
      raw = sample
      raw_run = i + 1
      break
    }
  }
  let counterexample = match report.counterexample {
    Some(v) => Json::number(v.to_double())
    None => Json::null()
  }
  let raw_json = if raw >= 0 {
    Json::number(raw.to_double())
  } else {
    Json::null()
  }
  @moonjson.dumps(
    Json::object({
      "kind": Json::string(kind),
      "threshold": Json::number(limit.to_double()),
      "max": Json::number(max_v.to_double()),
      "passed": Json::boolean(report.passed),
      "raw_first_failure": raw_json,
      "raw_run": Json::number(raw_run.to_double()),
      "shrunk_counterexample": counterexample,
      "runs_used": Json::number(report.runs.to_double()),
      "failure_msg": match report.failure_msg {
        Some(m) => Json::string(m)
        None => Json::null()
      },
    }),
  )
}

///|
/// Expose the normalized JSON for a sample payload so the bench can display
/// algebra normalization independently of arbitration.
#export_name("demo_normalize")
pub fn demo_normalize(mode : String, payload : String) -> String {
  let norm = normalizer_of(mode)
  let parsed = @moonjson.loads(payload, flavor=@moonjson.commented) catch {
    _ =>
      return @moonjson.dumps(
        Json::object({
          "ok": Json::boolean(false),
          "error": Json::string("invalid JSON"),
        }),
      )
  }
  match norm {
    Some(n) =>
      @moonjson.dumps(
        Json::object({
          "ok": Json::boolean(true),
          "normalized": Json::string(
            @moonjson.dumps(n.normalize_json(parsed), sort=true),
          ),
        }),
      )
    None =>
      @moonjson.dumps(
        Json::object({
          "ok": Json::boolean(true),
          "normalized": Json::string(@moonjson.dumps(parsed, sort=true)),
        }),
      )
  }
}

///|
test "browser rig exports run end to end" {
  let out = demo_arbitrate("quorum", 2, 15, "clean", "none", false, 3)
  assert_true(out.contains("\"passed\":true"))
  let shrunk = demo_shrink("lt", 10, 100, 100, 7)
  assert_true(shrunk.contains("\"shrunk_counterexample\":10"))
  let normed = demo_normalize(
    "scrub", "{\"id\":\"123e4567-e89b-12d3-a456-426614174000\"}",
  )
  assert_true(normed.contains("<UUID>"))
}
