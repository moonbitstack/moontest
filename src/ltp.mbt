///|
/// Machine-readable score entry for rubric and evaluator pipelines.
#derive(Eq, @debug.Debug, ToJson, FromJson)
pub(all) struct Score {
  name : String
  value : Double
  passed : Bool
  reason : String?
}

///|
/// Named threshold rule for passing a score.
pub(all) struct Rubric {
  name : String
  min_score : Double
}

///|
/// Streaming lifecycle and diagnostic events in the LTP wire format.
#non_exhaustive
#derive(@debug.Debug, ToJson)
pub(all) enum LtpEvent {
  CaseStarted(id~ : String, file~ : String, line~ : Int32)
  StepEntered(id~ : String, step_path~ : Array[String], tick~ : Int64)
  StepExited(
    id~ : String,
    step_path~ : Array[String],
    ok~ : Bool,
    elapsed_us~ : Double,
  )
  DiffFailed(
    id~ : String,
    summary~ : String,
    repro_cmd~ : String,
    trace_path~ : String?,
  )
  CaseFinished(id~ : String, status~ : String, elapsed_us~ : Double)
}

///|
/// Outcome record for a single test case.
#derive(Eq, @debug.Debug, ToJson)
pub(all) struct CaseReport {
  id : String
  passed : Bool
  duration_ms : Double
  message : String
  repro_cmd : String
}

///|
/// Formats case reports in an output protocol such as TAP, JUnit, CTRF, JSONL, or SARIF.
pub(open) trait Reporter {
  /// Render case reports in this reporter's protocol.
  fn format_report(Self, Array[CaseReport]) -> String
}

///|
/// TAP version 14 reporter.
pub struct Tap14Reporter {}

///|
/// Create a TAP 14 reporter.
pub fn Tap14Reporter::new() -> Tap14Reporter {
  Tap14Reporter::{ }
}

///|
pub impl Reporter for Tap14Reporter with fn format_report(_self, cases) {
  let sb = StringBuilder()
  sb.write_string("TAP version 14\n1..\{cases.length()}\n")
  for i = 0; i < cases.length(); i = i + 1 {
    let c = cases[i]
    let status = if c.passed { "ok" } else { "not ok" }
    sb.write_string("\{status} \{i + 1} - \{c.id}\n")
    if !c.passed {
      sb.write_string(
        "  ---\n  message: \{c.message}\n  repro: \{c.repro_cmd}\n  ...\n",
      )
    }
  }
  sb.to_string()
}

///|
/// JUnit XML reporter.
pub struct JunitXmlReporter {}

///|
/// Create a JUnit XML reporter.
pub fn JunitXmlReporter::new() -> JunitXmlReporter {
  JunitXmlReporter::{ }
}

///|
pub impl Reporter for JunitXmlReporter with fn format_report(_self, cases) {
  let failures = cases.filter(c => !c.passed).length()
  let sb = StringBuilder()
  sb.write_string(
    "<testsuite name=\"moontest\" tests=\"\{cases.length()}\" failures=\"\{failures}\">\n",
  )
  for c in cases {
    sb.write_string(
      "  <testcase name=\"\{c.id}\" time=\"\{c.duration_ms / 1000.0}\"",
    )
    if c.passed {
      sb.write_string("/>\n")
    } else {
      sb.write_string(
        ">\n    <failure message=\"\{c.message}\"/>\n  </testcase>\n",
      )
    }
  }
  sb.write_string("</testsuite>\n")
  sb.to_string()
}

///|
/// Common Test Report Format JSON reporter.
pub struct CtrfReporter {}

///|
/// Create a CTRF reporter.
pub fn CtrfReporter::new() -> CtrfReporter {
  CtrfReporter::{ }
}

///|
pub impl Reporter for CtrfReporter with fn format_report(_self, cases) {
  let passed = cases.filter(c => c.passed).length()
  let failed = cases.length() - passed
  let root : Map[String, Json] = Map([])
  let results : Map[String, Json] = Map([])
  let summary : Map[String, Json] = Map([])
  summary["tests"] = Json::number(cases.length().to_double())
  summary["passed"] = Json::number(passed.to_double())
  summary["failed"] = Json::number(failed.to_double())
  results["summary"] = Json::object(summary)
  results["tests"] = Json::array(cases.map(c => @json.ToJson::to_json(c)))
  root["results"] = Json::object(results)
  @moonjson.dumps(Json::object(root), indent=2)
}

///|
/// One JSON object per line reporter for human and machine readers.
pub struct JsonlDiagReporter {}

///|
/// Create a JSONL diagnostic reporter.
pub fn JsonlDiagReporter::new() -> JsonlDiagReporter {
  JsonlDiagReporter::{ }
}

///|
pub impl Reporter for JsonlDiagReporter with fn format_report(_self, cases) {
  let lines = cases.map(c => @moonjson.dumps(@json.ToJson::to_json(c)))
  lines.join("\n")
}

///|
/// SARIF 2.1.0 reporter for failed cases.
pub struct SarifReporter {}

///|
/// Create a SARIF reporter.
pub fn SarifReporter::new() -> SarifReporter {
  SarifReporter::{ }
}

///|
pub impl Reporter for SarifReporter with fn format_report(_self, cases) {
  let results : Array[Json] = []
  for c in cases {
    if !c.passed {
      let item : Map[String, Json] = Map([])
      let msg : Map[String, Json] = Map([])
      msg["text"] = Json::string("\{c.message} (repro: \{c.repro_cmd})")
      item["ruleId"] = Json::string(c.id)
      item["level"] = Json::string("error")
      item["message"] = Json::object(msg)
      results.push(Json::object(item))
    }
  }
  let run : Map[String, Json] = Map([])
  run["results"] = Json::array(results)
  let root : Map[String, Json] = Map([])
  root["version"] = Json::string("2.1.0")
  root["runs"] = Json::array([Json::object(run)])
  @moonjson.dumps(Json::object(root), indent=2)
}

///|
/// Stability classification derived from initial and retry outcomes.
#derive(Eq, @debug.Debug, ToJson, FromJson)
pub(all) enum FlakyStatus {
  Stable
  Flaky
  Quarantined
}

///|
/// Classify whether a case is stable or flaky based on retry behavior.
pub fn classify_flaky(passed_first : Bool, passed_retry : Bool) -> FlakyStatus {
  if !passed_first && passed_retry {
    Flaky
  } else {
    Stable
  }
}

///|
/// Partitioned test plan produced by Longest-Processing-Time-first balancing.
pub(all) struct LptShardPlan {
  shards : Array[Array[String]]
  loads : Array[Double]
}

///|
/// Balance `(case_id, duration_ms)` items across `shard_total` shards via greedy LPT.
pub fn shard_lpt(
  cases : Array[(String, Double)],
  shard_total : Int32,
) -> LptShardPlan {
  let n = if shard_total <= 0 { 1 } else { shard_total }
  let sorted = cases.copy()
  sorted.sort_by((a, b) => {
    if a.1 > b.1 {
      -1
    } else if a.1 < b.1 {
      1
    } else {
      a.0.compare(b.0)
    }
  })
  let shards : Array[Array[String]] = Array::makei(n, _ => [])
  let loads : Array[Double] = Array::make(n, 0.0)
  for item in sorted {
    let mut best = 0
    for i = 1; i < n; i = i + 1 {
      if loads[i] < loads[best] {
        best = i
      }
    }
    shards[best].push(item.0)
    loads[best] = loads[best] + (if item.1 < 0.0 { 0.0 } else { item.1 })
  }
  { shards, loads, }
}

///|
/// Return the difference between the heaviest and lightest shard loads.
pub fn LptShardPlan::spread(self : LptShardPlan) -> Double {
  if self.loads.length() == 0 {
    return 0.0
  }
  let mut hi = self.loads[0]
  let mut lo = self.loads[0]
  for x in self.loads {
    if x > hi {
      hi = x
    }
    if x < lo {
      lo = x
    }
  }
  hi - lo
}
