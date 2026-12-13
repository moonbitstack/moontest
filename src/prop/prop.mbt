///|
pub struct ChoiceStream {
  priv rng : @chacha.ChaCha12
  priv choices : Array[Int32]
  priv mut cursor : Int32
  priv replay : Array[Int32]?
}

///|
pub fn ChoiceStream::from_seed(seed : UInt64) -> ChoiceStream {
  let b = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    b[i] = ((seed >> (i * 8)) & 0xFFUL).to_byte()
  }
  let rng = @chacha.ChaCha12::from_seed(Bytes::from_array(b))
  { rng, choices: [], cursor: 0, replay: None, }
}

///|
fn ChoiceStream::from_replay(seq : Array[Int32]) -> ChoiceStream {
  let b = FixedArray::make(32, b'\x00')
  let rng = @chacha.ChaCha12::from_seed(Bytes::from_array(b))
  { rng, choices: [], cursor: 0, replay: Some(seq), }
}

///|
pub fn ChoiceStream::draw_range(
  self : ChoiceStream,
  lo : Int32,
  hi : Int32,
) -> Int32 {
  let span = if hi >= lo { hi - lo + 1 } else { 1 }
  let raw = match self.replay {
    Some(seq) =>
      if self.cursor < seq.length() {
        let v = seq[self.cursor]
        self.cursor = self.cursor + 1
        if v >= lo && v <= hi {
          v
        } else {
          lo + v.abs() % span
        }
      } else {
        lo
      }
    None => {
      let u = self.rng.next_u32()
      lo + (u % span.reinterpret_as_uint()).reinterpret_as_int()
    }
  }
  self.choices.push(raw)
  raw
}

///|
pub fn ChoiceStream::recorded(self : ChoiceStream) -> Array[Int32] {
  self.choices.copy()
}

///|
pub struct Gen[T] {
  draw : (ChoiceStream) -> T
}

///|
pub fn[T] Gen::new(draw : (ChoiceStream) -> T) -> Gen[T] {
  { draw, }
}

///|
pub fn Gen::int_range(lo : Int32, hi : Int32) -> Gen[Int32] {
  { draw: cs => cs.draw_range(lo, hi), }
}

///|
pub fn Gen::bool() -> Gen[Bool] {
  { draw: cs => cs.draw_range(0, 1) == 1, }
}

///|
pub fn[T] Gen::array(elem : Gen[T], max_len~ : Int32 = 16) -> Gen[Array[T]] {
  {
    draw: cs => {
      let n = cs.draw_range(0, max_len)
      let out : Array[T] = []
      for _i = 0; _i < n; _i = _i + 1 {
        out.push((elem.draw)(cs))
      }
      out
    },
  }
}

///|
pub fn[T : @quickcheck.Arbitrary] Gen::from_arbitrary(
  size~ : Int32 = 32,
) -> Gen[T] {
  {
    draw: cs => {
      let s = cs.draw_range(0, size)
      let st = @splitmix.RandomState(seed=s.to_uint64())
      T::arbitrary(s, st)
    },
  }
}

///|
pub(all) struct PropReport[T] {
  passed : Bool
  runs : Int32
  seed : UInt64
  counterexample : T?
  failure_msg : String?
  best_target : Double?
}

///|
/// Conjecture choice-stream property runner with integrated shrinking.
pub fn[T : @debug.Debug] check_prop(
  gen : Gen[T],
  prop : (T) -> Bool raise,
  runs~ : Int32 = 100,
  seed~ : UInt64 = 0x5EED_2026UL,
  target? : (T) -> Double,
) -> PropReport[T] {
  let mut best_t : Double? = None
  for i = 0; i < runs; i = i + 1 {
    let cs = ChoiceStream::from_seed(seed + i.to_uint64())
    let sample = (gen.draw)(cs)
    if target is Some(tfn) {
      let score = tfn(sample)
      match best_t {
        None => best_t = Some(score)
        Some(prev) => if score > prev { best_t = Some(score) }
      }
    }
    let ok = prop(sample) catch { _ => false }
    if !ok {
      let mut best_seq = cs.recorded()
      let mut best_val = sample
      // Choice-stream integrated shrinking: binary search toward 0.
      let mut improved = true
      while improved {
        improved = false
        for idx = 0; idx < best_seq.length(); idx = idx + 1 {
          if best_seq[idx] > 0 {
            let mut lo = 0
            let mut hi = best_seq[idx]
            while lo < hi {
              let mid = lo + (hi - lo) / 2
              let cand_seq = best_seq.copy()
              cand_seq[idx] = mid
              let rcs = ChoiceStream::from_replay(cand_seq)
              let cand_val = (gen.draw)(rcs)
              let cok = prop(cand_val) catch { _ => false }
              if !cok {
                best_seq = rcs.recorded()
                best_val = cand_val
                hi = mid
                improved = true
              } else {
                lo = mid + 1
              }
            }
            if improved {
              break
            }
          }
        }
      }
      return {
        passed: false,
        runs: i + 1,
        seed,
        counterexample: Some(best_val),
        failure_msg: Some(
          "Property falsified on run \{i + 1}: \{@debug.to_string(best_val)}",
        ),
        best_target: best_t,
      }
    }
  }
  {
    passed: true,
    runs,
    seed,
    counterexample: None,
    failure_msg: None,
    best_target: best_t,
  }
}

///|
pub fn[T : Eq] law_commutative(op : (T, T) -> T, a : T, b : T) -> Bool {
  op(a, b) == op(b, a)
}

///|
pub fn[T : Eq] law_associative(op : (T, T) -> T, a : T, b : T, c : T) -> Bool {
  op(op(a, b), c) == op(a, op(b, c))
}

///|
pub fn[T : Eq] law_idempotent(f : (T) -> T, a : T) -> Bool {
  f(f(a)) == f(a)
}

///|
pub fn[A : Eq, B] law_roundtrip(enc : (A) -> B, dec : (B) -> A, a : A) -> Bool {
  dec(enc(a)) == a
}

///|
pub(open) trait StateMachineSpec {
  fn step(Self, Int32) -> Unit raise
  fn invariant(Self) -> Bool
}

///|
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
pub struct SimClock {
  priv mut tick : Int64
  priv mut pending_tasks : Int32
  priv seen_sometimes : Map[String, Bool]
}

///|
pub fn SimClock::new() -> SimClock {
  { tick: 0L, pending_tasks: 0, seen_sometimes: Map([]), }
}

///|
pub fn SimClock::advance(self : SimClock, ticks : Int64) -> Unit {
  if ticks > 0L {
    self.tick = self.tick + ticks
  }
}

///|
pub fn SimClock::now(self : SimClock) -> Int64 {
  self.tick
}

///|
pub fn SimClock::set_pending(self : SimClock, count : Int32) -> Unit {
  self.pending_tasks = count
}

///|
pub fn SimClock::wait_idle(self : SimClock, max_steps~ : Int32 = 64) -> Bool {
  let mut steps = 0
  while self.pending_tasks > 0 && steps < max_steps {
    self.tick = self.tick + 1L
    self.pending_tasks = self.pending_tasks - 1
    steps = steps + 1
  }
  self.pending_tasks == 0
}

///|
pub fn SimClock::sometimes(self : SimClock, tag : String, cond : Bool) -> Unit {
  if cond {
    self.seen_sometimes[tag] = true
  }
}

///|
pub fn SimClock::was_reached(self : SimClock, tag : String) -> Bool {
  self.seen_sometimes.get(tag).unwrap_or(false)
}
