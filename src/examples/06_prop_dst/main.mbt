///|
priv struct CounterModel {
  mut value : Int32
}

///|
impl @prop.StateMachineSpec for CounterModel with fn step(self, choice) {
  if choice % 2 == 0 {
    self.value = self.value + 1
  } else if self.value > 0 {
    self.value = self.value - 1
  }
}

///|
impl @prop.StateMachineSpec for CounterModel with fn invariant(self) {
  self.value >= 0
}

///|
fn main {
  // 1. Conjecture ChoiceStream shrinking finds minimal counterexample 10
  let rep = @prop.check_prop(
    @prop.Gen::int_range(0, 100),
    x => x < 10,
    runs=100,
  )
  // 2. StateMachineSpec invariant checking
  let sm_ok = @prop.run_state_machine(
    () => { value: 0, },
    4,
    steps_per_run=12,
    runs=10,
    seed=7UL,
  )
  // 3. SimClock deterministic simulation + sometimes reachability
  let clk = @prop.SimClock::new()
  clk.set_pending(4)
  let drained = clk.wait_idle()
  clk.sometimes("drained", clk.now() == 4L)
  let reached = clk.was_reached("drained")
  // 4. Algebraic law & fault-point sweep
  let comm = @prop.law_commutative((a, b) => a + b, 3, 7)
  let fault_at = try! @prop.for_each_fault_point(3, i => i != 1)
  println(
    "moontest 06_prop_dst: shrunk=\{rep.counterexample == Some(10)} sm=\{sm_ok} dst=\{drained && reached} comm=\{comm} fault=\{fault_at == Some(1)}",
  )
}
