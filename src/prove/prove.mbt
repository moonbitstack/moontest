///|
/// Summary parsed from `moon prove --output-json`.
#derive(Eq, @debug.Debug)
pub(all) struct ProveReport {
  total : Int32
  proved : Int32
  failed : Int32
}

///|
/// Parse the JSON report emitted by `moon prove` in commented JSON mode.
pub fn parse_prove_json(raw : StringView) -> ProveReport raise {
  let doc = @moonjson.loads(raw, flavor=@moonjson.commented)
  let total = @moonjson.dig(doc, ["total"]).bind(@moonjson.as_int).unwrap_or(0)
  let proved = @moonjson.dig(doc, ["proved"])
    .bind(@moonjson.as_int)
    .unwrap_or(0)
  let failed = @moonjson.dig(doc, ["failed"])
    .bind(@moonjson.as_int)
    .unwrap_or(0)
  { total, proved, failed, }
}

///|
/// Solve an SMT-LIB script and return whether the final answer is `unsat`.
pub fn check_unsat(smt2 : StringView) -> Bool raise {
  let res = @moonsmt.solve_smt2(smt2)
  res.length() > 0 && res[res.length() - 1] == "unsat"
}

///|
/// Solve an SMT-LIB script and return whether the final answer is `sat`.
pub fn find_counterexample(smt2 : StringView) -> Bool raise {
  let res = @moonsmt.solve_smt2(smt2)
  res.length() > 0 && res[res.length() - 1] == "sat"
}

///|
/// Extract `(name -> value)` assignments from SMT-LIB `(get-model)` output lines.
pub fn parse_smt_model(lines : Array[String]) -> Map[String, String] {
  let model : Map[String, String] = Map([])
  for line in lines {
    let trimmed = line.trim().to_owned()
    if trimmed.contains("define-fun ") {
      let parts = trimmed.split(" ").map(p => p.to_owned()).collect()
      let mut name = ""
      for i = 0; i < parts.length(); i = i + 1 {
        if (parts[i] == "define-fun" || parts[i] == "(define-fun") &&
          i + 1 < parts.length() {
          name = parts[i + 1]
          break
        }
      }
      if name != "" && parts.length() >= 2 {
        let raw_val = parts[parts.length() - 1]
        let clean = raw_val.trim_end(chars=")").to_owned()
        model[name] = clean
      }
    }
  }
  model
}

///|
/// Run an SMT-LIB script appending `(get-model)` and return `(status, model_map)`.
pub fn solve_with_model(
  smt2 : StringView,
) -> (String, Map[String, String]) raise {
  let script = "\{smt2}\n(get-model)"
  let lines = @moonsmt.solve_smt2(script)
  let status = if lines.length() > 0 { lines[0] } else { "unknown" }
  let model = parse_smt_model(lines)
  (status, model)
}

///|
/// Check that compile-fail diagnostics contain the expected message.
pub fn check_compile_fail(
  stderr_output : StringView,
  expected_substring : StringView,
) -> Bool {
  stderr_output.contains(expected_substring)
}

///|
/// Expected diagnostic specification modeled after `trybuild` negative compile tests.
#derive(Eq, @debug.Debug)
pub(all) struct CompileFailExpect {
  case_name : String
  error_code : String
  line_hint : Int32
  expected_msg : String
}

///|
/// Suite verifying stderr diagnostics against expected error codes, lines, and messages.
pub struct CompileFailSuite {
  cases : Array[CompileFailExpect]
}

///|
/// Create a `CompileFailSuite` from expected diagnostic cases.
pub fn CompileFailSuite::new(
  cases : Array[CompileFailExpect],
) -> CompileFailSuite {
  { cases, }
}

///|
/// Verify one case's stderr output, returning any mismatch descriptions.
pub fn CompileFailSuite::verify_case(
  self : CompileFailSuite,
  case_name : String,
  stderr_output : String,
) -> Array[String] {
  let errs : Array[String] = []
  let mut found : CompileFailExpect? = None
  for c in self.cases {
    if c.case_name == case_name {
      found = Some(c)
      break
    }
  }
  guard found is Some(exp) else { return ["unknown compile_fail case"] }
  if exp.error_code != "" && !stderr_output.contains(exp.error_code) {
    errs.push("missing error code \{exp.error_code}")
  }
  if exp.line_hint > 0 && !stderr_output.contains(":\{exp.line_hint}") {
    errs.push("missing line hint :\{exp.line_hint}")
  }
  if exp.expected_msg != "" && !stderr_output.contains(exp.expected_msg) {
    errs.push("missing message '\{exp.expected_msg}'")
  }
  errs
}

///|
/// Return whether the killed-over-total mutation ratio meets the minimum.
pub fn check_mutation_gate(
  killed : Int32,
  total : Int32,
  min_ratio~ : Double = 0.8,
) -> Bool {
  if total <= 0 {
    return true
  }
  killed.to_double() / total.to_double() >= min_ratio
}

///|
/// Return whether current timing stays within the regression ratio of baseline.
pub fn bench_regression_ok(
  baseline_ns : Double,
  current_ns : Double,
  max_regression_ratio~ : Double = 1.15,
) -> Bool {
  if baseline_ns <= 0.0 {
    return true
  }
  current_ns <= baseline_ns * max_regression_ratio
}

///|
/// Combined certificate produced by the three-track `verify_invariant` orchestrator.
#derive(Eq, @debug.Debug)
pub(all) enum ProveOutcome {
  Proved(track~ : String)
  Counterexample(track~ : String, witness~ : String)
  Unknown(reason~ : String)
}

///|
/// Three-track verifier: deductive report, bounded SMT search, then optional property witness.
pub fn verify_invariant(
  prove_json : StringView,
  smt2 : StringView,
  prop_witness? : () -> String?,
) -> ProveOutcome {
  let rep_opt : ProveReport? = Some(parse_prove_json(prove_json)) catch {
    _ => None
  }
  if rep_opt is Some(rep) &&
    rep.total > 0 &&
    rep.failed == 0 &&
    rep.proved == rep.total {
    return Proved(track="deductive")
  }
  let smt_opt : (String, Map[String, String])? = Some(solve_with_model(smt2)) catch {
    _ => None
  }
  if smt_opt is Some((status, model)) {
    if status == "unsat" {
      return Proved(track="smt")
    }
    if status == "sat" {
      let pairs : Array[String] = []
      for k, v in model {
        pairs.push("\{k}=\{v}")
      }
      pairs.sort()
      return Counterexample(track="smt", witness=pairs.join(", "))
    }
  }
  if prop_witness is Some(pw) {
    if pw() is Some(w) {
      return Counterexample(track="prop", witness=w)
    }
  }
  Unknown(reason="no track proved or falsified invariant")
}
