///|
test "Conjecture shrinking, algebraic laws, and SimClock DST" {
  let gen = @prop.Gen::int_range(0, 100)
  let rep = @prop.check_prop(gen, x => x < 10, runs=100)
  assert_false(rep.passed)
  assert_eq(rep.counterexample, Some(10))
  assert_true(@prop.law_commutative((a, b) => a + b, 3, 7))
  let clk = @prop.SimClock::new()
  clk.set_pending(3)
  assert_true(clk.wait_idle())
  clk.sometimes("drained", clk.now() == 3L)
  assert_true(clk.was_reached("drained"))
}
