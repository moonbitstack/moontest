///|
/// Step-and-invariant contract for stateful model checking.
pub(open) trait StateMachineSpec {
  /// Apply one generated operation to the model state.
  fn step(Self, Int32) -> Unit raise
  /// Return whether the model state currently satisfies its invariant.
  fn invariant(Self) -> Bool
}

///|
/// Run random operation sequences against a state machine and check invariants.
pub fn[S : StateMachineSpec] run_state_machine(
  init : () -> S,
  num_ops : Int32,
  steps_per_run~ : Int32 = 24,
  runs~ : Int32 = 30,
  seed~ : UInt64 = 12345UL,
) -> Bool {
  let gen = Gen::array(Gen::int_range(0, num_ops - 1), max_len=steps_per_run)
  let rep = check_prop(
    gen,
    ops => {
      let st = init()
      for op in ops {
        st.step(op)
        if !st.invariant() {
          return false
        }
      }
      true
    },
    runs~,
    seed~,
  )
  rep.passed
}

///|
/// Symbolic handle referencing a value produced by an earlier state-machine rule.
#derive(Eq, @debug.Debug)
pub(all) struct Var[T] {
  id : Int32
  value : T
}

///|
/// Create a symbolic variable bound to step `id`.
pub fn[T] Var::new(id : Int32, value : T) -> Var[T] {
  { id, value, }
}

///|
/// Typed rule entry for `RuleBasedStateMachine` testing.
pub(all) struct Rule[Model, Sut] {
  name : String
  precondition : (Model) -> Bool
  apply_model : (Model, Int32) -> Unit
  apply_sut : (Sut, Int32) -> Unit raise
  check_post : (Model, Sut) -> Bool
}

///|
/// Collection of typed rules executed together with command-sequence shrinking.
pub struct RuleSuite[Model, Sut] {
  rules : Array[Rule[Model, Sut]]
}

///|
/// Create a new rule suite from a list of rules.
pub fn[Model, Sut] RuleSuite::new(
  rules : Array[Rule[Model, Sut]],
) -> RuleSuite[Model, Sut] {
  { rules, }
}

///|
/// Single executed rule step recorded in a failing trace.
#derive(Eq, @debug.Debug)
pub(all) struct RuleStep {
  rule_idx : Int32
  rule_name : String
  arg : Int32
}

///|
/// Outcome of running a typed `RuleSuite` including the shrunk failing sequence.
pub(all) struct RuleReport {
  passed : Bool
  runs : Int32
  failing_steps : Array[RuleStep]
  failure_msg : String?
}

///|
fn[Model, Sut] exec_rule_seq(
  suite : RuleSuite[Model, Sut],
  init_model : () -> Model,
  init_sut : () -> Sut,
  seq : Array[(Int32, Int32)],
) -> (Bool, Array[RuleStep], String?) {
  let model = init_model()
  let sut = init_sut()
  let trace : Array[RuleStep] = []
  let n = suite.rules.length()
  if n == 0 {
    return (true, trace, None)
  }
  for pair in seq {
    let idx = pair.0.abs() % n
    let arg = pair.1
    let r = suite.rules[idx]
    if !(r.precondition)(model) {
      continue
    }
    (r.apply_model)(model, arg)
    let ok = try {
      (r.apply_sut)(sut, arg)
      true
    } catch {
      e => {
        trace.push({ rule_idx: idx, rule_name: r.name, arg, })
        return (false, trace, Some("rule '\{r.name}' raised: \{e}"))
      }
    }
    trace.push({ rule_idx: idx, rule_name: r.name, arg, })
    if !ok || !(r.check_post)(model, sut) {
      return (false, trace, Some("postcondition failed after '\{r.name}'"))
    }
  }
  (true, trace, None)
}

///|
/// Run a typed rule suite and shrink any failing command sequence to minimal length.
pub fn[Model, Sut] RuleSuite::run(
  self : RuleSuite[Model, Sut],
  init_model : () -> Model,
  init_sut : () -> Sut,
  runs~ : Int32 = 40,
  max_steps~ : Int32 = 24,
  max_arg~ : Int32 = 15,
  seed~ : UInt64 = 0xCAFE_1234UL,
) -> RuleReport {
  let n = self.rules.length()
  if n == 0 {
    return { passed: true, runs: 0, failing_steps: [], failure_msg: None, }
  }
  for i = 0; i < runs; i = i + 1 {
    let cs = ChoiceStream::from_seed(seed + i.to_uint64())
    let len = cs.draw_range(1, max_steps)
    let seq : Array[(Int32, Int32)] = []
    for _s = 0; _s < len; _s = _s + 1 {
      seq.push((cs.draw_range(0, n - 1), cs.draw_range(0, max_arg)))
    }
    let (ok, trace, msg) = exec_rule_seq(self, init_model, init_sut, seq)
    if !ok {
      // Delta-minimize the failing command sequence by deleting unneeded steps.
      let mut best_seq = seq
      let mut best_trace = trace
      let mut best_msg = msg
      let mut changed = true
      while changed {
        changed = false
        for drop_idx = 0; drop_idx < best_seq.length(); drop_idx = drop_idx + 1 {
          let cand : Array[(Int32, Int32)] = []
          for j = 0; j < best_seq.length(); j = j + 1 {
            if j != drop_idx {
              cand.push(best_seq[j])
            }
          }
          let (cok, ctrace, cmsg) = exec_rule_seq(
            self, init_model, init_sut, cand,
          )
          if !cok {
            best_seq = cand
            best_trace = ctrace
            best_msg = cmsg
            changed = true
            break
          }
        }
      }
      return {
        passed: false,
        runs: i + 1,
        failing_steps: best_trace,
        failure_msg: best_msg,
      }
    }
  }
  { passed: true, runs, failing_steps: [], failure_msg: None, }
}

///|
/// Check commutativity of a binary operation on one sample.
pub fn[T : Eq] law_commutative(op : (T, T) -> T, a : T, b : T) -> Bool {
  op(a, b) == op(b, a)
}

///|
/// Check associativity of a binary operation on one sample.
pub fn[T : Eq] law_associative(op : (T, T) -> T, a : T, b : T, c : T) -> Bool {
  op(op(a, b), c) == op(a, op(b, c))
}

///|
/// Check idempotence of a unary function on one sample.
pub fn[T : Eq] law_idempotent(f : (T) -> T, a : T) -> Bool {
  f(f(a)) == f(a)
}

///|
/// Check that decoding an encoded value recovers the original value.
pub fn[A : Eq, B] law_roundtrip(enc : (A) -> B, dec : (B) -> A, a : A) -> Bool {
  dec(enc(a)) == a
}

///|
/// Sweep fault points from 0 to `total_points - 1`, returning the first failure index.
pub fn for_each_fault_point(
  total_points : Int32,
  body : (Int32) -> Bool raise,
) -> Int32? raise {
  for fp = 0; fp < total_points; fp = fp + 1 {
    if !body(fp) {
      return Some(fp)
    }
  }
  None
}

///|
/// Compare two choice sequences under shortlex ordering (length, then lexicographic).
pub fn is_shortlex_smaller(cand : Array[Int32], best : Array[Int32]) -> Bool {
  if cand.length() != best.length() {
    return cand.length() < best.length()
  }
  for i = 0; i < cand.length(); i = i + 1 {
    if cand[i] != best[i] {
      return cand[i] < best[i]
    }
  }
  false
}

///|
/// Delete a contiguous chunk `[start, start + width)` from a choice sequence.
fn delete_chunk(
  seq : Array[Int32],
  start : Int32,
  width : Int32,
) -> Array[Int32] {
  let out : Array[Int32] = []
  let end = start + width
  for i = 0; i < seq.length(); i = i + 1 {
    if i < start || i >= end {
      out.push(seq[i])
    }
  }
  out
}

///|
/// Corpus recording failing choice sequences for deterministic regression replay.
struct SeedCorpus {
  entries : Array[(String, Array[Int32])]
}

///|
/// Create an empty seed corpus.
pub fn SeedCorpus::new() -> SeedCorpus {
  { entries: [], }
}

///|
/// Save a failing choice sequence under `tag`.
pub fn SeedCorpus::save(
  self : SeedCorpus,
  tag : String,
  seq : Array[Int32],
) -> Unit {
  self.entries.push((tag, seq.copy()))
}

///|
/// Return a copy of saved corpus entries.
pub fn SeedCorpus::entries(self : SeedCorpus) -> Array[(String, Array[Int32])] {
  self.entries.copy()
}
