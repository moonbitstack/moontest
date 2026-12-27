///|
/// Statistical summary of repeated benchmark latency observations (nanoseconds).
pub struct BenchSample {
  samples : Array[Double]
}

///|
/// Build a benchmark sample set.
pub fn BenchSample::new(samples : Array[Double]) -> BenchSample {
  { samples, }
}

///|
/// Sample mean.
pub fn BenchSample::mean(self : BenchSample) -> Double {
  let n = self.samples.length()
  if n == 0 {
    return 0.0
  }
  let mut sum = 0.0
  for x in self.samples {
    sum = sum + x
  }
  sum / n.to_double()
}

///|
/// Unbiased sample variance (`n - 1` denominator).
pub fn BenchSample::variance(self : BenchSample) -> Double {
  let n = self.samples.length()
  if n <= 1 {
    return 0.0
  }
  let mu = self.mean()
  let mut acc = 0.0
  for x in self.samples {
    let d = x - mu
    acc = acc + d * d
  }
  acc / (n - 1).to_double()
}

///|
/// Result of Welch's unequal-variance t-test comparing baseline vs current samples.
#derive(Eq, @debug.Debug)
pub(all) struct WelchResult {
  t_stat : Double
  baseline_mean : Double
  current_mean : Double
  regressed : Bool
}

///|
/// Run a one-sided Welch's t-test checking whether `current` is significantly slower than `baseline`.
pub fn welch_t_test(
  baseline : BenchSample,
  current : BenchSample,
  t_critical~ : Double = 2.0,
) -> WelchResult {
  let m1 = baseline.mean()
  let m2 = current.mean()
  let n1 = baseline.samples.length().to_double()
  let n2 = current.samples.length().to_double()
  if n1 < 2.0 || n2 < 2.0 {
    return {
      t_stat: 0.0,
      baseline_mean: m1,
      current_mean: m2,
      regressed: false,
    }
  }
  let se_sq = baseline.variance() / n1 + current.variance() / n2
  let t_stat = if se_sq <= 0.0 {
    if m2 > m1 {
      999.0
    } else {
      0.0
    }
  } else {
    (m2 - m1) / se_sq.sqrt()
  }
  {
    t_stat,
    baseline_mean: m1,
    current_mean: m2,
    regressed: t_stat > t_critical,
  }
}

///|
/// Non-parametric Mann-Whitney U test comparing `current` against `baseline`.
pub fn mann_whitney_u(baseline : BenchSample, current : BenchSample) -> Double {
  let mut u = 0.0
  for c in current.samples {
    for b in baseline.samples {
      if c > b {
        u = u + 1.0
      } else if c == b {
        u = u + 0.5
      }
    }
  }
  u
}

///|
/// Category of source-level mutation operator audited by `MutationPlan`.
#derive(Eq, @debug.Debug)
pub(all) enum MutationKind {
  ArithSwap
  RelBoundary
  BoolNegate
  EarlyReturn
}

///|
/// One concrete mutation site discovered in source text.
#derive(Eq, @debug.Debug)
pub(all) struct MutationSite {
  id : String
  file : String
  line : Int32
  kind : MutationKind
  original : String
  mutated : String
  killed_by : String?
}

///|
/// Tracks source mutation sites, test kills, survivors, and SARIF reporting.
struct MutationPlan {
  sites : Array[MutationSite]
}

///|
/// Create an empty mutation plan.
pub fn MutationPlan::new() -> MutationPlan {
  { sites: [], }
}

///|
/// Scan source lines and enumerate arithmetic, relational, and boolean mutation sites.
pub fn MutationPlan::enumerate_source(
  self : MutationPlan,
  file : String,
  source : String,
) -> Int32 {
  let mut added = 0
  let mut line_no = 0
  for line_view in source.split("\n") {
    line_no = line_no + 1
    let line = line_view.to_owned()
    let trimmed = line.trim().to_owned()
    if trimmed.has_prefix("//") {
      continue
    }
    if line.contains(" <= ") {
      self.sites.push({
        id: "\{file}:\{line_no}:rel",
        file,
        line: line_no,
        kind: RelBoundary,
        original: "<=",
        mutated: "<",
        killed_by: None,
      })
      added = added + 1
    } else if line.contains(" >= ") {
      self.sites.push({
        id: "\{file}:\{line_no}:rel",
        file,
        line: line_no,
        kind: RelBoundary,
        original: ">=",
        mutated: ">",
        killed_by: None,
      })
      added = added + 1
    }
    if line.contains(" + ") {
      self.sites.push({
        id: "\{file}:\{line_no}:arith",
        file,
        line: line_no,
        kind: ArithSwap,
        original: "+",
        mutated: "-",
        killed_by: None,
      })
      added = added + 1
    }
    if line.contains(" == ") {
      self.sites.push({
        id: "\{file}:\{line_no}:bool",
        file,
        line: line_no,
        kind: BoolNegate,
        original: "==",
        mutated: "!=",
        killed_by: None,
      })
      added = added + 1
    }
  }
  added
}

///|
/// Record which test name killed the mutation with `site_id`.
pub fn MutationPlan::mark_killed(
  self : MutationPlan,
  site_id : String,
  test_name : String,
) -> Unit {
  for i = 0; i < self.sites.length(); i = i + 1 {
    if self.sites[i].id == site_id {
      self.sites[i] = { ..self.sites[i], killed_by: Some(test_name), }
      return
    }
  }
}

///|
/// Return all surviving (unkilled) mutation sites.
pub fn MutationPlan::survivors(self : MutationPlan) -> Array[MutationSite] {
  self.sites.filter(s => s.killed_by is None)
}

///|
/// Fraction of mutations killed; returns `1.0` when there are zero sites.
pub fn MutationPlan::kill_ratio(self : MutationPlan) -> Double {
  let total = self.sites.length()
  if total == 0 {
    return 1.0
  }
  let killed = total - self.survivors().length()
  killed.to_double() / total.to_double()
}

///|
/// Return a copy of all mutation sites.
pub fn MutationPlan::sites(self : MutationPlan) -> Array[MutationSite] {
  self.sites.copy()
}

///|
/// Render surviving mutations as a SARIF 2.1.0 JSON report.
pub fn MutationPlan::to_sarif_json(self : MutationPlan) -> String {
  let results : Array[Json] = []
  for s in self.survivors() {
    let item : Map[String, Json] = Map([])
    let msg : Map[String, Json] = Map([])
    msg["text"] = Json::string(
      "surviving mutation in \{s.file}:\{s.line} ('\{s.original}' -> '\{s.mutated}')",
    )
    item["ruleId"] = Json::string(s.id)
    item["level"] = Json::string("error")
    item["message"] = Json::object(msg)
    results.push(Json::object(item))
  }
  let run : Map[String, Json] = Map([])
  run["results"] = Json::array(results)
  let root : Map[String, Json] = Map([])
  root["version"] = Json::string("2.1.0")
  root["runs"] = Json::array([Json::object(run)])
  @moonjson.dumps(Json::object(root), indent=2)
}
