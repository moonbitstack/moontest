///|
priv struct ConstSubject {
  id : String
  out : Json
}

///|
impl @diff.Subject for ConstSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for ConstSubject with fn invoke(self, _input) {
  self.out
}

///|
test "QuorumVoting and DeviationRegistry" {
  let reg = @diff.DeviationRegistry::from_toml(
    (
      #|[[deviations]]
      #|id = "DEV-1"
      #|subject = "legacy"
      #|reason = "known rounding bug"
      #|resolved = false
    ),
  )
  assert_true(reg.is_known("legacy"))
  let runner = @diff.DiffRunner::new(
    @diff.QuorumVoting(min_quorum=2),
    deviations=reg,
  )
  let s1 : ConstSubject = { id: "v1", out: Json::number(42.0), }
  let s2 : ConstSubject = { id: "v2", out: Json::number(42.0), }
  let s3 : ConstSubject = { id: "legacy", out: Json::number(41.0), }
  let res = runner.run([s1, s2, s3], Json::null())
  assert_true(res.passed)
  assert_eq(res.waived, ["legacy"])
}

///|
priv struct FailingSubject {
  id : String
  kind : String
}

///|
impl @diff.Subject for FailingSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for FailingSubject with fn invoke(self, _input) {
  if self.kind == "refused" {
    raise @moontest.AssertionFailed(msg="bad input", loc=self.id)
  }
  raise @moonward.Unavailable
}

///|
test "run_classified maps subject faults via moonward ErrorClass" {
  assert_eq(
    @diff.classify_subject_error(@moontest.AssertionFailed(msg="x", loc="t")),
    @moonward.Refused,
  )
  assert_eq(
    @diff.classify_subject_error(@moonward.Unavailable),
    @moonward.Broken,
  )
  let runner = @diff.DiffRunner::new(@diff.QuorumVoting(min_quorum=2))
  let s1 : ConstSubject = { id: "v1", out: Json::number(7.0), }
  let s2 : ConstSubject = { id: "v2", out: Json::number(7.0), }
  let s3 : FailingSubject = { id: "bad", kind: "refused", }
  let (outcome, faults) = runner.run_classified([s1, s2, s3], Json::null())
  assert_false(outcome.passed)
  assert_eq(faults.length(), 1)
  assert_eq(faults[0].subject, "bad")
  assert_eq(faults[0].kind, @moonward.Refused)
}
