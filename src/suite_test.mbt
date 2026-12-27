///|
test "TestConfig three-layer merge and provenance" {
  let base = @moontest.TestConfig::new(prop_runs=50, timeout_ms=5000)
  let resolved = @moontest.TestConfig::resolve(base~, prop_runs=250)
  assert_eq(resolved.prop_runs, 250)
  assert_eq(resolved.timeout_ms, 5000)
  assert_eq(resolved.seed, 0x5EED_2026UL)
  let (cfg2, prov) = @moontest.TestConfig::resolve_with_provenance(
    base~,
    timeout_ms=1234,
  )
  assert_eq(cfg2.timeout_ms, 1234)
  assert_true(prov.contains("timeout_ms"))
}

///|
test "insta-style snapshot store, review mode, and patience diff" {
  let store = @moontest.MemSnapshotStore::new()
  let norm = @moontest.scrub_dynamic()
  let r1 = @moontest.expect_snapshot(
    "greeting",
    "2026-12-27T10:00:00Z",
    store,
    mode=Update,
    normalizer=norm,
  )
  assert_eq(r1, @moontest.Updated)
  let r2 = @moontest.expect_snapshot(
    "greeting",
    "2026-12-27T10:00:00Z",
    store,
    mode=Check,
    normalizer=norm,
  )
  assert_eq(r2, @moontest.Matched)
  let r3 = @moontest.expect_snapshot("greeting", "changed", store, mode=Review)
  assert_true(r3 is @moontest.PendingNew(..))
  assert_true(store.pending_of("greeting.snap.new") is Some("changed"))
  let diff = @moontest.patience_diff("a\nb\nc", "a\nX\nc")
  assert_true(diff.contains("-b") && diff.contains("+X"))
  @moontest.expect_inline_snapshot("hello", "hello")
}

///|
test "extended matchers, regex, and ErrorClass assertions" {
  @moontest.expect([1, 2, 3]).to_contain(2)
  @moontest.expect([1, 2, 3]).to_have_length(3)
  @moontest.expect(1.0 + 1.0e-10).to_approx_eq(1.0)
  @moontest.expect("abc-123").to_match_regex("^abc.*3$")
  assert_false(@moontest.match_regex("^xyz", "abc"))
  let reg : Map[String, @moontest.Matcher[Int32]] = Map([])
  @moontest.expect_extend(
    reg,
    "even",
    @moontest.matcher("even", x => x % 2 == 0),
  )
  @moontest.expect(4).to_match(reg["even"])
  @moontest.to_raise_class(
    () => {
      raise @moontest.AssertionFailed(msg="boom", loc="test")
      0
    },
    @moonward.Refused,
  )
}

///|
test "LPT shard balancer, flaky classification, and waterfall trace" {
  let plan = @moontest.shard_lpt(
    [("a", 10.0), ("b", 9.0), ("c", 2.0), ("d", 1.0)],
    2,
  )
  assert_true(plan.spread() <= 2.0)
  assert_eq(@moontest.classify_flaky(false, true), @moontest.Flaky)
  assert_eq(@moontest.classify_flaky(true, true), @moontest.Stable)
  let rec = @moontest.TraceRecorder::new()
  rec.record("step1", ["root", "step1"], 1L, 5L, true, "ok")
  assert_true(rec.to_waterfall_json().contains("moontest-waterfall-v1"))
}
