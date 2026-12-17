///|
priv struct FixedSubject {
  id : String
  out : Json
  caps : Array[String]
}

///|
impl @diff.Subject for FixedSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for FixedSubject with fn capabilities(self) {
  self.caps
}

///|
impl @diff.Subject for FixedSubject with fn invoke(self, _input) {
  self.out
}

///|
priv struct FaultSubject {
  id : String
  fail : Bool
}

///|
impl @diff.Subject for FaultSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for FaultSubject with fn invoke(self, _input) {
  if self.fail {
    raise @moonward.Unavailable
  }
  Json::string("ok")
}

///|
test "OracleVsCandidates reports dissent and missing oracle" {
  let runner = @diff.DiffRunner::new(@diff.OracleVsCandidates(oracle="golden"))
  let subjects : Array[&@diff.Subject] = [
    { id: "golden", out: Json::number(5.0), caps: [], },
    { id: "good", out: Json::number(5.0), caps: [], },
    { id: "drifter", out: Json::number(6.0), caps: [], },
  ]
  let outcome = runner.run(subjects, Json::null())
  assert_false(outcome.passed)
  assert_eq(outcome.consensus, Some(Json::number(5.0)))
  assert_eq(outcome.mismatches, ["drifter != oracle(golden)"])
  let missing = runner.run(
    [{ id: "good", out: Json::number(5.0), caps: [], }],
    Json::null(),
  )
  assert_false(missing.passed)
  assert_eq(missing.mismatches, ["missing oracle golden"])
}

///|
test "QuorumVoting fails without quorum and passes on majority" {
  let strict = @diff.DiffRunner::new(@diff.QuorumVoting(min_quorum=3))
  let split : Array[&@diff.Subject] = [
    { id: "a", out: Json::string("x"), caps: [], },
    { id: "b", out: Json::string("y"), caps: [], },
    { id: "c", out: Json::string("y"), caps: [], },
  ]
  let no_quorum = strict.run(split, Json::null())
  assert_false(no_quorum.passed)
  assert_true(no_quorum.consensus is None)
  let majority = @diff.DiffRunner::new(@diff.QuorumVoting(min_quorum=2))
  let ok = majority.run(split, Json::null())
  assert_false(ok.passed)
  assert_eq(ok.consensus, Some(Json::string("y")))
  assert_eq(ok.mismatches, ["a dissented from quorum"])
}

///|
test "PairwiseMatrix and Metamorphic topologies compare peers" {
  let tags = { "a": ["core"], "b": ["core"], "c": ["experimental"] }
  let pairwise = @diff.DiffRunner::new(
    @diff.PairwiseMatrix(capability_tags=tags),
  )
  let subjects : Array[&@diff.Subject] = [
    { id: "a", out: Json::number(1.0), caps: ["core"], },
    { id: "b", out: Json::number(2.0), caps: ["core"], },
    { id: "c", out: Json::number(3.0), caps: ["experimental"], },
  ]
  let diff = pairwise.run(subjects, Json::null())
  assert_false(diff.passed)
  assert_eq(diff.mismatches, ["a != b"])
  let meta = @diff.DiffRunner::new(@diff.Metamorphic(relations=["scan-index"]))
  let same = meta.run(
    [
      { id: "scan", out: Json::number(4.0), caps: [], },
      { id: "index", out: Json::number(4.0), caps: [], },
    ],
    Json::null(),
  )
  assert_true(same.passed)
  let broken = meta.run(
    [
      { id: "scan", out: Json::number(4.0), caps: [], },
      { id: "index", out: Json::number(5.0), caps: [], },
    ],
    Json::null(),
  )
  assert_false(broken.passed)
  assert_eq(broken.mismatches, ["index broke metamorphic invariance"])
}

///|
test "cassettes replay recorded answers and reject misses" {
  let cas = @diff.Cassette::new("tape", mode=@diff.CassetteMode::Replay)
  cas.record("\"ping\"", Json::string("pong"))
  let hit = @diff.Subject::invoke(cas, Json::string("ping"))
  assert_eq(hit, Json::string("pong"))
  assert_eq(cas.lookup("\"ping\""), Some(Json::string("pong")))
  let mut missed = false
  ignore(@diff.Subject::invoke(cas, Json::string("other"))) catch {
    e =>
      match e {
        @moontest.AssertionFailed(..) => missed = true
        _ => ()
      }
  }
  assert_true(missed)
}

///|
test "deviation registry ignores resolved entries and lists entries" {
  let reg = @diff.DeviationRegistry::from_toml(
    (
      #|[[deviations]]
      #|id = "DEV-1"
      #|subject = "old"
      #|reason = "legacy rounding"
      #|resolved = false
      #|
      #|[[deviations]]
      #|id = "DEV-2"
      #|subject = "fixed"
      #|reason = "already fixed"
      #|resolved = true
    ),
  )
  assert_true(reg.is_known("old"))
  assert_false(reg.is_known("fixed"))
  assert_false(reg.is_known("missing"))
  let entries = reg.entries()
  assert_eq(entries.length(), 2)
  assert_eq(entries[1].id, "DEV-2")
  assert_true(entries[1].resolved)
}

///|
priv struct IncrementModel {
  id : String
  mut state : Int32
}

///|
impl @diff.Subject for IncrementModel with fn name(self) {
  self.id
}

///|
impl @diff.Subject for IncrementModel with fn invoke(self, input) {
  @diff.RefModel::step_model(self, input)
}

///|
impl @diff.RefModel for IncrementModel with fn step_model(self, input) {
  match input {
    Number(n, ..) => {
      self.state = self.state + n.to_int()
      Json::number(self.state.to_double())
    }
    _ => Json::number(self.state.to_double())
  }
}

///|
test "scoreboard checks transactions and coverage ratios" {
  let sb = @diff.Scoreboard::new({ id: "ref", state: 0, })
  let first = sb.check_tx(Json::number(2.0), Json::number(2.0))
  let second = sb.check_tx(Json::number(3.0), Json::number(4.0))
  assert_true(first)
  assert_false(second)
  assert_eq(sb.mismatches().length(), 1)
  assert_true(sb.mismatches()[0].contains("expected 5"))
  let cov = @diff.CovGroup::new("arith")
  assert_eq(cov.hit_ratio(["add", "mul"]), 0.0)
  cov.sample("add")
  cov.sample("add")
  assert_eq(cov.hit_ratio(["add", "mul"]), 0.5)
  assert_eq(cov.hit_ratio([]), 1.0)
}

///|
test "run_classified waives known faults and records fault classes" {
  let reg = @diff.DeviationRegistry::from_toml(
    (
      #|[[deviations]]
      #|id = "DEV-FAULT"
      #|subject = "known-broken"
      #|reason = "tracked upstream"
      #|resolved = false
    ),
  )
  let runner = @diff.DiffRunner::new(
    @diff.QuorumVoting(min_quorum=2),
    deviations=reg,
  )
  let subjects : Array[&@diff.Subject] = [
    { id: "a", out: Json::string("ok"), caps: [], },
    { id: "b", out: Json::string("ok"), caps: [], },
    { id: "known-broken", fail: true, },
  ]
  let (outcome, faults) = runner.run_classified(subjects, Json::null())
  assert_true(outcome.passed)
  assert_eq(outcome.waived, ["known-broken"])
  assert_eq(faults.length(), 1)
  assert_eq(faults[0].kind, @moonward.Broken)
  assert_eq(
    @diff.classify_subject_error(@moonward.Unavailable),
    @moonward.Broken,
  )
}
