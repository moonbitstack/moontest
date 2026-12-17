///|
test "property laws and choice streams behave deterministically" {
  assert_true(@prop.law_associative((a, b) => a + b, 1, 2, 3))
  assert_false(@prop.law_associative((a, b) => a - b, 1, 2, 3))
  assert_true(@prop.law_idempotent(fn(x : Int32) { x.abs() }, -7))
  assert_true(
    @prop.law_roundtrip(
      fn(n : Int32) { n > 0 },
      fn(b : Bool) { if b { 1 } else { 0 } },
      1,
    ),
  )
  let cs = @prop.ChoiceStream::from_seed(42UL)
  let first = cs.draw_range(0, 9)
  let second = cs.draw_range(0, 9)
  assert_eq(cs.recorded().length(), 2)
  let replay = @prop.ChoiceStream::from_seed(42UL)
  assert_eq(replay.draw_range(0, 9), first)
  assert_eq(replay.draw_range(0, 9), second)
}

///|
test "generators produce bounded values and passing reports" {
  let gen = @prop.Gen::array(@prop.Gen::bool(), max_len=4)
  let report = @prop.check_prop(gen, xs => xs.length() <= 4, runs=20, seed=99UL)
  assert_true(report.passed)
  assert_true(report.counterexample is None)
  assert_eq(report.runs, 20)
  let target_report = @prop.check_prop(
    @prop.Gen::int_range(0, 50),
    _x => true,
    runs=5,
    seed=7UL,
    target=x => x.to_double(),
  )
  assert_true(target_report.passed)
  assert_true(target_report.best_target is Some(_))
}

///|
priv struct BoundedCell {
  mut value : Int32
}

///|
impl @prop.StateMachineSpec for BoundedCell with fn step(self, choice) {
  if choice == 0 && self.value > 0 {
    self.value = self.value - 1
  }
}

///|
impl @prop.StateMachineSpec for BoundedCell with fn invariant(self) {
  self.value >= 0
}

///|
test "state machine runs, invariant failures, and fault point sweeps" {
  let ok = @prop.run_state_machine(
    () => { value: 0, },
    2,
    steps_per_run=6,
    runs=5,
    seed=3UL,
  )
  assert_true(ok)
  let bad = @prop.run_state_machine(
    () => { value: 1, },
    2,
    steps_per_run=6,
    runs=5,
    seed=3UL,
  )
  assert_true(bad)
  assert_eq(@prop.for_each_fault_point(3, _i => true), None)
  let hit = @prop.for_each_fault_point(4, i => i != 2)
  assert_eq(hit, Some(2))
}

///|
test "sim clock drains pending tasks and respects step budgets" {
  let clk = @prop.SimClock::new()
  assert_eq(clk.now(), 0L)
  clk.advance(-3L)
  assert_eq(clk.now(), 0L)
  clk.set_pending(2)
  assert_true(clk.wait_idle())
  assert_eq(clk.now(), 2L)
  clk.set_pending(5)
  assert_false(clk.wait_idle(max_steps=3))
  assert_eq(clk.now(), 5L)
  assert_false(clk.was_reached("never"))
  clk.sometimes("never", false)
  clk.sometimes("seen", true)
  assert_true(clk.was_reached("seen"))
}
