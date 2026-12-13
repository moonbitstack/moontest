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
