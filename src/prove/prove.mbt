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
  let doc = @moonjson.loads(raw, @moonjson.commented)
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
/// Check that compile-fail diagnostics contain the expected message.
pub fn check_compile_fail(
  stderr_output : StringView,
  expected_substring : StringView,
) -> Bool {
  stderr_output.contains(expected_substring)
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
