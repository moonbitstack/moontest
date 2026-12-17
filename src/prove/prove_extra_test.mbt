///|
test "prove report parser and SMT solver classifications" {
  let report = @prove.parse_prove_json(
    (
      #|{
      #|  "total": 4,
      #|  "proved": 3,
      #|  "failed": 1
      #|}
    ),
  )
  assert_eq(report.total, 4)
  assert_eq(report.proved, 3)
  assert_eq(report.failed, 1)
  let sat_smt =
    #|(set-logic QF_LIA)
    #|(declare-const x Int)
    #|(assert (> x 5))
    #|(check-sat)
  assert_true(@prove.find_counterexample(sat_smt))
  assert_false(@prove.check_unsat(sat_smt))
  let unsat_smt =
    #|(set-logic QF_LIA)
    #|(declare-const x Int)
    #|(assert (> x 5))
    #|(assert (< x 5))
    #|(check-sat)
  assert_true(@prove.check_unsat(unsat_smt))
  assert_false(@prove.find_counterexample(unsat_smt))
}

///|
test "compile fail, mutation gate, and bench regression gates" {
  assert_true(
    @prove.check_compile_fail("Error: missing field", "missing field"),
  )
  assert_false(
    @prove.check_compile_fail("Error: missing field", "type mismatch"),
  )
  assert_true(@prove.check_mutation_gate(8, 10))
  assert_false(@prove.check_mutation_gate(7, 10))
  assert_true(@prove.check_mutation_gate(3, 4, min_ratio=0.75))
  assert_true(@prove.check_mutation_gate(0, 0))
  assert_true(@prove.bench_regression_ok(100.0, 110.0))
  assert_false(@prove.bench_regression_ok(100.0, 116.0))
  assert_false(
    @prove.bench_regression_ok(100.0, 120.0, max_regression_ratio=1.1),
  )
  assert_true(@prove.bench_regression_ok(0.0, 50.0))
}
