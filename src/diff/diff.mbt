///|
/// Four differential comparison topologies over candidate subjects.
#derive(Eq, @debug.Debug)
pub(all) enum CompareTopology {
  OracleVsCandidates(oracle~ : String)
  QuorumVoting(min_quorum~ : Int32)
  PairwiseMatrix(capability_tags~ : Map[String, Array[String]])
  Metamorphic(relations~ : Array[String])
}

///|
/// A named implementation under differential test.
#must_implement_one(invoke, invoke_async)
pub(open) trait Subject {
  /// Stable name used in outcomes and deviation entries.
  fn name(Self) -> String
  /// Capability tags used by `PairwiseMatrix`.
  fn capabilities(Self) -> Array[String] = _
  /// Reset any per-run state before a fresh comparison.
  fn reset(Self) -> Unit = _
  /// Run the subject synchronously on one JSON input.
  fn invoke(Self, Json) -> Json raise = _
  /// Run the subject asynchronously on one JSON input.
  fn invoke_async(Self, Json) -> Json raise = _
}

///|
impl Subject with fn capabilities(_self) {
  []
}

///|
impl Subject with fn reset(_self) {

}

///|
impl Subject with fn invoke(self, input) {
  self.invoke_async(input)
}

///|
impl Subject with fn invoke_async(self, input) {
  self.invoke(input)
}

///|
/// Stateful authoritative reference model stepped per stimulus.
pub(open) trait RefModel: Subject {
  /// Advance the reference model by one stimulus and return its expected output.
  fn step_model(Self, Json) -> Json raise
}

///|
/// Recording or replay policy for a cassette.
#derive(Eq, @debug.Debug)
pub(all) enum CassetteMode {
  Record
  Replay
  Auto
  Verify
}

///|
/// Recorded input-output table usable as a replayable `Subject`.
pub struct Cassette {
  name : String
  mode : CassetteMode
  priv entries : Map[String, Json]
}

///|
/// Create an empty cassette with a name and mode.
pub fn Cassette::new(name : String, mode~ : CassetteMode = Auto) -> Cassette {
  { name, mode, entries: Map([]), }
}

///|
/// Store `val` under the serialised `key`.
pub fn Cassette::record(self : Cassette, key : String, val : Json) -> Unit {
  self.entries[key] = val
}

///|
/// Look up a previously recorded value by key.
pub fn Cassette::lookup(self : Cassette, key : String) -> Json? {
  self.entries.get(key)
}

///|
pub impl Subject for Cassette with fn name(self) {
  self.name
}

///|
pub impl Subject for Cassette with fn invoke(self, input) {
  let key = @moonjson.dumps(input)
  match self.entries.get(key) {
    Some(v) => v
    None => raise @moontest.AssertionFailed(msg="Cassette miss", loc=self.name)
  }
}

///|
/// Known deviation entry loaded from `deviations.toml`.
pub(all) struct DeviationEntry {
  id : String
  subject : String
  reason : String
  resolved : Bool
}

///|
/// Ledger of known subject deviations used to waive expected mismatches.
pub struct DeviationRegistry {
  priv entries : Array[DeviationEntry]
}

///|
/// Parse a `deviations.toml` document into a registry.
pub fn DeviationRegistry::from_toml(
  src : StringView,
) -> DeviationRegistry raise {
  let doc = @moontoml.loads(src)
  let entries : Array[DeviationEntry] = []
  if doc is Object(root) && root.get("deviations") is Some(Array(items)) {
    for item in items {
      if item is Object(m) {
        let id = match m.get("id") {
          Some(String(s)) => s
          _ => ""
        }
        let subject = match m.get("subject") {
          Some(String(s)) => s
          _ => ""
        }
        let reason = match m.get("reason") {
          Some(String(s)) => s
          _ => ""
        }
        let resolved = match m.get("resolved") {
          Some(True) => true
          _ => false
        }
        entries.push({ id, subject, reason, resolved, })
      }
    }
  }
  { entries, }
}

///|
/// Return whether `subject` has an unresolved known deviation entry.
pub fn DeviationRegistry::is_known(
  self : DeviationRegistry,
  subject : String,
) -> Bool {
  for e in self.entries {
    if e.subject == subject && !e.resolved {
      return true
    }
  }
  false
}

///|
/// Return a copy of all registered deviation entries.
pub fn DeviationRegistry::entries(
  self : DeviationRegistry,
) -> Array[DeviationEntry] {
  self.entries.copy()
}

///|
/// Result of a differential run including consensus, mismatches, and waivers.
pub(all) struct DiffOutcome {
  passed : Bool
  consensus : Json?
  mismatches : Array[String]
  waived : Array[String]
}

///|
/// Runs subjects under a topology with optional normalizer and deviation registry.
pub struct DiffRunner {
  topology : CompareTopology
  normalizer : &@moontest.Normalizer?
  deviations : DeviationRegistry?
}

///|
/// Build a differential runner for `topology`.
pub fn DiffRunner::new(
  topology : CompareTopology,
  normalizer? : &@moontest.Normalizer,
  deviations? : DeviationRegistry,
) -> DiffRunner {
  { topology, normalizer, deviations, }
}

///|
fn norm_val(norm : &@moontest.Normalizer?, j : Json) -> Json {
  match norm {
    Some(n) => n.normalize_json(j)
    None => j
  }
}

///|
fn same_val(norm : &@moontest.Normalizer?, a : Json, b : Json) -> Bool {
  match norm {
    Some(n) => n.equivalent(a, b)
    None => @moonjson.dumps(a) == @moonjson.dumps(b)
  }
}

///|
/// Invoke every subject on `input` and arbitrate according to the topology.
pub fn DiffRunner::run(
  self : DiffRunner,
  subjects : Array[&Subject],
  input : Json,
) -> DiffOutcome raise {
  let outputs : Array[(String, Json)] = []
  for s in subjects {
    let raw = s.invoke(input)
    outputs.push((s.name(), norm_val(self.normalizer, raw)))
  }
  let mismatches : Array[String] = []
  let waived : Array[String] = []
  let is_waived = (name : String) => {
    match self.deviations {
      Some(reg) => reg.is_known(name)
      None => false
    }
  }
  match self.topology {
    OracleVsCandidates(oracle~) => {
      let mut oracle_val : Json? = None
      for pair in outputs {
        if pair.0 == oracle {
          oracle_val = Some(pair.1)
          break
        }
      }
      guard oracle_val is Some(ov) else {
        return {
          passed: false,
          consensus: None,
          mismatches: ["missing oracle \{oracle}"],
          waived,
        }
      }
      for pair in outputs {
        if pair.0 != oracle && !same_val(self.normalizer, ov, pair.1) {
          if is_waived(pair.0) {
            waived.push(pair.0)
          } else {
            mismatches.push("\{pair.0} != oracle(\{oracle})")
          }
        }
      }
      {
        passed: mismatches.length() == 0,
        consensus: Some(ov),
        mismatches,
        waived,
      }
    }
    QuorumVoting(min_quorum~) => {
      let counts : Array[(Json, Int32)] = []
      for pair in outputs {
        let mut found = false
        for i = 0; i < counts.length(); i = i + 1 {
          if same_val(self.normalizer, counts[i].0, pair.1) {
            counts[i] = (counts[i].0, counts[i].1 + 1)
            found = true
            break
          }
        }
        if !found {
          counts.push((pair.1, 1))
        }
      }
      let mut winner : Json? = None
      let mut best_c = 0
      for item in counts {
        if item.1 > best_c {
          best_c = item.1
          winner = Some(item.0)
        }
      }
      if best_c < min_quorum || winner is None {
        return {
          passed: false,
          consensus: None,
          mismatches: ["no quorum reached (best=\{best_c} < \{min_quorum})"],
          waived,
        }
      }
      let win = winner.unwrap()
      for pair in outputs {
        if !same_val(self.normalizer, win, pair.1) {
          if is_waived(pair.0) {
            waived.push(pair.0)
          } else {
            mismatches.push("\{pair.0} dissented from quorum")
          }
        }
      }
      {
        passed: mismatches.length() == 0,
        consensus: Some(win),
        mismatches,
        waived,
      }
    }
    PairwiseMatrix(capability_tags~) => {
      for i = 0; i < outputs.length(); i = i + 1 {
        for j = i + 1; j < outputs.length(); j = j + 1 {
          let (na, va) = outputs[i]
          let (nb, vb) = outputs[j]
          let tags_a = capability_tags.get(na).unwrap_or([])
          let tags_b = capability_tags.get(nb).unwrap_or([])
          if tags_a == tags_b && !same_val(self.normalizer, va, vb) {
            mismatches.push("\{na} != \{nb}")
          }
        }
      }
      let first = if outputs.length() > 0 { Some(outputs[0].1) } else { None }
      {
        passed: mismatches.length() == 0,
        consensus: first,
        mismatches,
        waived,
      }
    }
    Metamorphic(relations~) => {
      let _ = relations
      if outputs.length() == 0 {
        return { passed: true, consensus: None, mismatches, waived, }
      }
      let base = outputs[0].1
      for i = 1; i < outputs.length(); i = i + 1 {
        if !same_val(self.normalizer, base, outputs[i].1) {
          mismatches.push("\{outputs[i].0} broke metamorphic invariance")
        }
      }
      {
        passed: mismatches.length() == 0,
        consensus: Some(base),
        mismatches,
        waived,
      }
    }
  }
}

///|
/// pytoffee/UVM transaction-level scoreboard & functional coverage primitives.

///|
/// Transaction scoreboard comparing device output against a `RefModel`.
pub struct Scoreboard {
  priv ref_model : &RefModel
  priv mut checked : Int32
  priv mismatches : Array[String]
}

///|
/// Create a scoreboard bound to `ref_model`.
pub fn Scoreboard::new(ref_model : &RefModel) -> Scoreboard {
  { ref_model, checked: 0, mismatches: [], }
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
/// Return a copy of recorded mismatch descriptions.
pub fn Scoreboard::mismatches(self : Scoreboard) -> Array[String] {
  self.mismatches.copy()
}

///|
/// Functional coverage group counting samples per named bin.
pub struct CovGroup {
  name : String
  priv bins : Map[String, Int32]
}

///|
/// Create an empty coverage group.
pub fn CovGroup::new(name : String) -> CovGroup {
  { name, bins: Map([]), }
}

///|
/// Record one hit for `bin_name`.
pub fn CovGroup::sample(self : CovGroup, bin_name : String) -> Unit {
  let prev = self.bins.get(bin_name).unwrap_or(0)
  self.bins[bin_name] = prev + 1
}

///|
/// Fraction of `expected_bins` that have at least one sample.
pub fn CovGroup::hit_ratio(
  self : CovGroup,
  expected_bins : Array[String],
) -> Double {
  if expected_bins.length() == 0 {
    return 1.0
  }
  let mut hit = 0
  for b in expected_bins {
    if self.bins.get(b).unwrap_or(0) > 0 {
      hit = hit + 1
    }
  }
  hit.to_double() / expected_bins.length().to_double()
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
/// Map a subject execution error onto `moonward`'s tri-state `ErrorClass`.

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
/// Run differential comparison while classifying per-subject execution errors via `@moonward.ErrorClass`.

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
  let outcome : DiffOutcome = {
    passed: mismatches.length() == 0 && base_res.passed,
    consensus: base_res.consensus,
    mismatches,
    waived,
  }
  (outcome, faults)
}
