///|
struct EchoDriver {
  log : Array[String]
}

///|
impl @diff.UvmDriver for EchoDriver with fn drive(self, stim) {
  self.log.push(@moonjson.dumps(stim))
}

///|
struct QueueMonitor {
  items : Array[Json]
}

///|
impl @diff.UvmMonitor for QueueMonitor with fn sample(self) {
  if self.items.length() > 0 {
    Some(self.items.remove(0))
  } else {
    None
  }
}

///|
struct IncModel {}

///|
impl @diff.Subject for IncModel with fn name(_self) {
  "inc"
}

///|
impl @diff.Subject for IncModel with fn invoke(_self, j) {
  j
}

///|
impl @diff.RefModel for IncModel with fn step_model(_self, stim) {
  match stim {
    Number(x, ..) => Json::number(x + 1.0)
    _ => stim
  }
}

///|
test "DeviationRegistry is_known_for and unexpected_passes" {
  let toml =
    #|[[deviations]]
    #|id = "DEV-1"
    #|subject = "legacy"
    #|reason = "known quirk"
    #|resolved = false
  let reg = @diff.DeviationRegistry::from_toml(toml)
  assert_true(reg.is_known_for("DEV-1", "legacy"))
  assert_false(reg.is_known_for("DEV-2", "legacy"))
  assert_eq(reg.unexpected_passes(["legacy", "other"]), ["legacy"])
}

///|
test "Scoreboard tagged OOO, Bundle, UvmAgent, and PhaseExecutor" {
  let sb = @diff.Scoreboard::new((IncModel::{ } : &@diff.RefModel))
  sb.expect_tagged("t1", Json::number(1.0))
  sb.expect_tagged("t2", Json::number(10.0))
  assert_true(sb.observe_tagged("t2", Json::number(11.0)))
  assert_false(sb.observe_tagged("t1", Json::number(99.0)))
  assert_eq(sb.mismatches().length(), 1)

  let b = @diff.Bundle::new("axi")
  b.set("valid", Json::boolean(true))
  assert_eq(b.get("valid"), Some(Json::boolean(true)))

  let drv : EchoDriver = { log: [], }
  let mon : QueueMonitor = { items: [Json::number(7.0)], }
  let agent = @diff.UvmAgent::active("ag0", drv, mon)
  assert_true(agent.drive(Json::number(3.0)))
  assert_eq(drv.log, ["3"])
  assert_eq(agent.observe(), Some(Json::number(7.0)))

  let pe = @diff.PhaseExecutor::new()
  pe.register(@diff.Run, 1, "low", () => ())
  pe.register(@diff.Run, 10, "high", () => ())
  assert_eq(pe.run_phase(@diff.Run), ["high", "low"])
}

///|
test "CoverPoint bins, Cross matrix, and DualCoverageReport" {
  let cp = @diff.CoverPoint::new("fsm", [
    ("idle", @diff.Value(0)),
    ("low", @diff.Range(lo=1, hi=3)),
    ("boot", @diff.Transition(from=0, to=2)),
    ("bad", @diff.Illegal(9)),
  ])
  let _ = cp.sample(0)
  let _ = cp.sample(2)
  assert_eq(cp.coverage_ratio(), 1.0)
  assert_eq(cp.illegal_hits().length(), 0)
  let _ = cp.sample(9)
  assert_eq(cp.illegal_hits().length(), 1)

  let cr = @diff.Cross::new("op_mode", ["r", "w"], ["u", "s"])
  cr.sample("r", "u")
  cr.sample("w", "s")
  assert_eq(cr.coverage_ratio(), 0.5)
  assert_eq(cr.uncovered_pairs(), ["rxs", "wxu"])

  let dual = @diff.merge_dual_coverage(0.9, 0.85)
  assert_true(dual.combined_ok)
}
