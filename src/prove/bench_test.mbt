///|
test "parse_smt_model, CompileFailSuite, and verify_invariant" {
  let m = @prove.parse_smt_model(["sat", "(", "  (define-fun x () Int 42)", ")"])
  assert_eq(m.get("x"), Some("42"))
  let suite = @prove.CompileFailSuite::new([
    {
      case_name: "ro_write",
      error_code: "[4015]",
      line_hint: 12,
      expected_msg: "no method write",
    },
  ])
  assert_eq(
    suite.verify_case("ro_write", "Error: [4015] foo.mbt:12 no method write"),
    [],
  )
  assert_true(suite.verify_case("ro_write", "unrelated error").length() > 0)
  let out = @prove.verify_invariant(
    "{\"total\": 2, \"proved\": 2, \"failed\": 0}", "",
  )
  assert_eq(out, @prove.Proved(track="deductive"))
}

///|
test "Welch t-test, Mann-Whitney U, and MutationPlan SARIF" {
  let base = @prove.BenchSample::new([10.0, 10.5, 9.8, 10.2, 10.1])
  let same = @prove.BenchSample::new([10.1, 10.3, 9.9, 10.0, 10.2])
  let slow = @prove.BenchSample::new([25.0, 26.0, 24.5, 25.5, 25.2])
  assert_false(@prove.welch_t_test(base, same).regressed)
  assert_true(@prove.welch_t_test(base, slow).regressed)
  assert_eq(@prove.mann_whitney_u(base, slow), 25.0)

  let mp = @prove.MutationPlan::new()
  let n = mp.enumerate_source("foo.mbt", "if a <= b {\n  a + 1\n}\n")
  assert_eq(n, 2)
  assert_eq(mp.survivors().length(), 2)
  mp.mark_killed("foo.mbt:1:rel", "test_boundary")
  assert_eq(mp.kill_ratio(), 0.5)
  assert_true(mp.to_sarif_json().contains("foo.mbt:2:arith"))
}
