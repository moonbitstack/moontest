///|
/// Stateful authoritative reference model stepped per stimulus.
pub(open) trait RefModel: Subject {
  /// Advance the reference model by one stimulus and return its expected output.
  fn step_model(Self, Json) -> Json raise
}

///|
/// Transaction scoreboard comparing DUT output against a `RefModel` (ordered or tagged OOO).
struct Scoreboard {
  ref_model : &RefModel
  mut checked : Int32
  mismatches : Array[String]
  pending : Map[String, Json]
}

///|
/// Create a scoreboard bound to `ref_model`.
pub fn Scoreboard::new(ref_model : &RefModel) -> Scoreboard {
  { ref_model, checked: 0, mismatches: [], pending: Map([]), }
}

///|
/// Step the reference model on `stimulus` and compare its output with `dut_out`.
pub fn Scoreboard::check_tx(
  self : Scoreboard,
  stimulus : Json,
  dut_out : Json,
) -> Bool raise {
  let expected = self.ref_model.step_model(stimulus)
  self.checked = self.checked + 1
  if @moonjson.dumps(expected) != @moonjson.dumps(dut_out) {
    self.mismatches.push(
      "tx #\{self.checked}: expected \{@moonjson.dumps(expected)}, got \{@moonjson.dumps(dut_out)}",
    )
    return false
  }
  true
}

///|
/// Enqueue an expected out-of-order response keyed by transaction `tag`.
pub fn Scoreboard::expect_tagged(
  self : Scoreboard,
  tag : String,
  stimulus : Json,
) -> Unit raise {
  self.pending[tag] = self.ref_model.step_model(stimulus)
}

///|
/// Match an observed out-of-order response against the expected transaction `tag`.
pub fn Scoreboard::observe_tagged(
  self : Scoreboard,
  tag : String,
  dut_out : Json,
) -> Bool {
  self.checked = self.checked + 1
  match self.pending.get(tag) {
    None => {
      self.mismatches.push("unexpected tagged tx '\{tag}'")
      false
    }
    Some(expected) => {
      self.pending.remove(tag)
      if @moonjson.dumps(expected) != @moonjson.dumps(dut_out) {
        self.mismatches.push(
          "tx '\{tag}': expected \{@moonjson.dumps(expected)}, got \{@moonjson.dumps(dut_out)}",
        )
        false
      } else {
        true
      }
    }
  }
}

///|
/// Return a copy of recorded mismatch descriptions.
pub fn Scoreboard::mismatches(self : Scoreboard) -> Array[String] {
  self.mismatches.copy()
}

///|
/// Named signal bundle abstraction modeled after UVM / `pytoffee` interfaces.
pub struct Bundle {
  name : String
  priv signals : Map[String, Json]
}

///|
/// Create an empty signal bundle.
pub fn Bundle::new(name : String) -> Bundle {
  { name, signals: Map([]), }
}

///|
/// Drive a signal value on the bundle.
pub fn Bundle::set(self : Bundle, sig : String, val : Json) -> Unit {
  self.signals[sig] = val
}

///|
/// Sample a signal value from the bundle.
pub fn Bundle::get(self : Bundle, sig : String) -> Json? {
  self.signals.get(sig)
}

///|
/// Snapshot the bundle as a JSON object.
pub fn Bundle::snapshot(self : Bundle) -> Json {
  Json::object(self.signals.copy())
}

///|
/// UVM-style driver interface converting stimulus transactions into bus/bundle activity.
pub(open) trait UvmDriver {
  /// Drive one stimulus transaction onto the target interface.
  fn drive(Self, Json) -> Unit raise
}

///|
/// UVM-style monitor interface observing completed transactions.
pub(open) trait UvmMonitor {
  /// Sample one observed transaction if available.
  fn sample(Self) -> Json? raise
}

///|
/// Operating mode for a `UvmAgent`.
#derive(Eq, @debug.Debug)
pub(all) enum AgentMode {
  Active
  Passive
}

///|
/// Composite UVM verification agent pairing an optional driver with a monitor.
pub struct UvmAgent {
  name : String
  mode : AgentMode
  driver : &UvmDriver?
  monitor : &UvmMonitor
}

///|
/// Construct an active agent containing both driver and monitor.
pub fn UvmAgent::active(
  name : String,
  driver : &UvmDriver,
  monitor : &UvmMonitor,
) -> UvmAgent {
  { name, mode: Active, driver: Some(driver), monitor, }
}

///|
/// Construct a passive observe-only agent.
pub fn UvmAgent::passive(name : String, monitor : &UvmMonitor) -> UvmAgent {
  { name, mode: Passive, driver: None, monitor, }
}

///|
/// Drive `stim` when the agent is active.
pub fn UvmAgent::drive(self : UvmAgent, stim : Json) -> Bool raise {
  match self.driver {
    Some(d) => {
      d.drive(stim)
      true
    }
    None => false
  }
}

///|
/// Sample one observation from the agent monitor.
pub fn UvmAgent::observe(self : UvmAgent) -> Json? raise {
  self.monitor.sample()
}

///|
/// UVM verification lifecycle phase.
#derive(Eq, @debug.Debug)
pub(all) enum Phase {
  Build
  Connect
  Run
  Check
  Report
}

///|
/// Priority-ordered phase callback executor for UVM testbenches.
struct PhaseExecutor {
  hooks : Array[(Phase, Int32, String, () -> Unit raise)]
}

///|
/// Create an empty phase executor.
pub fn PhaseExecutor::new() -> PhaseExecutor {
  { hooks: [], }
}

///|
/// Register a callback in `phase` with higher `priority` running first.
pub fn PhaseExecutor::register(
  self : PhaseExecutor,
  phase : Phase,
  priority : Int32,
  label : String,
  cb : () -> Unit raise,
) -> Unit {
  self.hooks.push((phase, priority, label, cb))
}

///|
/// Execute all callbacks belonging to `phase` in descending priority order.
pub fn PhaseExecutor::run_phase(
  self : PhaseExecutor,
  phase : Phase,
) -> Array[String] raise {
  let matching : Array[(Int32, String, () -> Unit raise)] = []
  for h in self.hooks {
    if h.0 == phase {
      matching.push((h.1, h.2, h.3))
    }
  }
  matching.sort_by((a, b) => b.0.compare(a.0))
  let executed : Array[String] = []
  for m in matching {
    (m.2)()
    executed.push(m.1)
  }
  executed
}

///|
/// Typed execution fault attributed to one subject.
#derive(Eq, @debug.Debug)
pub(all) struct SubjectFault {
  subject : String
  kind : @moonward.ErrorClass
  detail : String
}

///|
/// Map a subject execution error onto `moonward` error classes.
pub fn classify_subject_error(err : Error) -> @moonward.ErrorClass {
  match err {
    @moontest.AssertionFailed(_) => @moonward.Refused
    @moonward.Unavailable => @moonward.Broken
    _ => @moonward.Broken
  }
}

///|
/// Run subjects while classifying and waiving per-subject faults.
pub fn DiffRunner::run_classified(
  self : DiffRunner,
  subjects : Array[&Subject],
  input : Json,
  classify~ : (Error) -> @moonward.ErrorClass = classify_subject_error,
) -> (DiffOutcome, Array[SubjectFault]) raise {
  let ok_subjects : Array[&Subject] = []
  let faults : Array[SubjectFault] = []
  let mismatches : Array[String] = []
  let waived : Array[String] = []
  let is_waived = (name : String) => {
    match self.deviations {
      Some(reg) => reg.is_known(name)
      None => false
    }
  }
  for s in subjects {
    try {
      let _ = s.invoke(input)
      ok_subjects.push(s)
    } catch {
      err => {
        let kind = classify(err)
        faults.push({ subject: s.name(), kind, detail: "\{err}", })
        if is_waived(s.name()) {
          waived.push(s.name())
        } else {
          mismatches.push("\{s.name()} fault(\{kind})")
        }
      }
    }
  }
  if ok_subjects.length() == 0 {
    return ({ passed: false, consensus: None, mismatches, waived, }, faults)
  }
  let base_res = self.run(ok_subjects, input)
  for m in base_res.mismatches {
    mismatches.push(m)
  }
  for w in base_res.waived {
    waived.push(w)
  }
  (
    {
      passed: mismatches.length() == 0 && base_res.passed,
      consensus: base_res.consensus,
      mismatches,
      waived,
    },
    faults,
  )
}
