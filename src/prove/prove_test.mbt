///|
test "moonsmt prove check_unsat and mutation/bench gates" {
  let unsat_smt =
    #|(set-logic QF_LIA)
    #|(declare-const x Int)
    #|(assert (> x 5))
    #|(assert (< x 5))
    #|(check-sat)
  assert_true(@prove.check_unsat(unsat_smt))
  assert_true(@prove.check_mutation_gate(9, 10))
  assert_false(@prove.check_mutation_gate(5, 10))
  assert_true(@prove.bench_regression_ok(100.0, 110.0))
}
