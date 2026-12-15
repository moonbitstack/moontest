///|
priv struct OkSubject {
  id : String
  val : Double
}

///|
impl @diff.Subject for OkSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for OkSubject with fn invoke(self, _input) {
  Json::number(self.val)
}

///|
priv struct BadSubject {
  id : String
}

///|
impl @diff.Subject for BadSubject with fn name(self) {
  self.id
}

///|
impl @diff.Subject for BadSubject with fn invoke(self, _input) {
  raise @moontest.AssertionFailed(msg="bad input", loc=self.id)
}

///|
fn main {
  let norm = @moontest.dd128_tol(abs_tol=1.0e-12)
  let eq_dd = norm.equivalent(
    Json::array([Json::number(1.0000000000001)]),
    Json::array([Json::number(1.0)]),
  )
  let eq_frac = @moontest.exact_fraction_eq("2/4", "1/2")
  println("dd128_tol equal: \{eq_dd}")
  println("exact_fraction_eq(2/4, 1/2): \{eq_frac}")

  let runner = @diff.DiffRunner::new(@diff.QuorumVoting(min_quorum=2))
  let s1 : OkSubject = { id: "v1", val: 7.0, }
  let s2 : OkSubject = { id: "v2", val: 7.0, }
  let s3 : BadSubject = { id: "bad", }
  try {
    let (outcome, faults) = runner.run_classified([s1, s2, s3], Json::null())
    println("passed=\{outcome.passed} faults=\{faults.length()}")
    for f in faults {
      let cls = match f.kind {
        @moonward.Refused => "Refused"
        @moonward.Broken => "Broken"
        _ => "Other"
      }
      println("fault: \{f.subject} -> \{cls}")
    }
  } catch {
    err => println("error: \{err}")
  }
}
