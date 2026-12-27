///|
/// Deterministic Conjecture-style choice tree stream for generation, replay, and shrinking.
struct ChoiceStream {
  rng : @chacha.ChaCha12
  choices : Array[Int32]
  mut cursor : Int32
  replay : Array[Int32]?
}

///|
/// Create a stream from a 64-bit seed.
pub fn ChoiceStream::from_seed(seed : UInt64) -> ChoiceStream {
  let b = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    b[i] = ((seed >> (i * 8)) & 0xFFUL).to_byte()
  }
  {
    rng: @chacha.ChaCha12::from_seed(Bytes::from_array(b)),
    choices: [],
    cursor: 0,
    replay: None,
  }
}

///|
/// Create a replay stream over a recorded choice buffer.
pub fn ChoiceStream::from_replay(seq : Array[Int32]) -> ChoiceStream {
  let b = FixedArray::make(32, b'\x00')
  {
    rng: @chacha.ChaCha12::from_seed(Bytes::from_array(b)),
    choices: [],
    cursor: 0,
    replay: Some(seq),
  }
}

///|
/// Draw an integer in `[lo, hi]` and record the choice.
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
/// Return a copy of choices drawn so far.
pub fn ChoiceStream::recorded(self : ChoiceStream) -> Array[Int32] {
  self.choices.copy()
}

///|
/// Generator of values driven by a `ChoiceStream`.
pub struct Gen[T] {
  draw : (ChoiceStream) -> T
}

///|
/// Build a generator from a draw function.
pub fn[T] Gen::new(draw : (ChoiceStream) -> T) -> Gen[T] {
  { draw, }
}

///|
/// Generate integers uniformly in `[lo, hi]`.
pub fn Gen::int_range(lo : Int32, hi : Int32) -> Gen[Int32] {
  { draw: cs => cs.draw_range(lo, hi), }
}

///|
/// Generate booleans.
pub fn Gen::bool() -> Gen[Bool] {
  { draw: cs => cs.draw_range(0, 1) == 1, }
}

///|
/// Generate arrays of at most `max_len` elements.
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
/// Transform generated values with a pure function.
pub fn[A, B] Gen::map(self : Gen[A], f : (A) -> B) -> Gen[B] {
  { draw: cs => f((self.draw)(cs)), }
}

///|
/// Monadic bind chaining dependent generators over the same choice stream.
pub fn[A, B] Gen::bind(self : Gen[A], f : (A) -> Gen[B]) -> Gen[B] {
  { draw: cs => (f((self.draw)(cs)).draw)(cs), }
}

///|
/// Filter generated samples using a predicate, retrying up to `max_tries`.
pub fn[T] Gen::filter(
  self : Gen[T],
  pred : (T) -> Bool,
  max_tries~ : Int32 = 64,
) -> Gen[T] {
  {
    draw: cs => {
      let mut last = (self.draw)(cs)
      for _i = 0; _i < max_tries; _i = _i + 1 {
        if pred(last) {
          return last
        }
        last = (self.draw)(cs)
      }
      last
    },
  }
}

///|
/// Choose uniformly among non-empty candidate generators.
pub fn[T] Gen::one_of(gens : Array[Gen[T]]) -> Gen[T] {
  {
    draw: cs => {
      let idx = cs.draw_range(0, gens.length() - 1)
      (gens[idx].draw)(cs)
    },
  }
}

///|
/// Choose among weighted `(weight, gen)` generators.
pub fn[T] Gen::frequency(items : Array[(Int32, Gen[T])]) -> Gen[T] {
  {
    draw: cs => {
      let mut total = 0
      for pair in items {
        if pair.0 > 0 {
          total = total + pair.0
        }
      }
      let target = cs.draw_range(0, if total > 0 { total - 1 } else { 0 })
      let mut acc = 0
      for pair in items {
        if pair.0 > 0 {
          acc = acc + pair.0
          if target < acc {
            return (pair.1.draw)(cs)
          }
        }
      }
      (items[0].1.draw)(cs)
    },
  }
}

///|
/// Generate ASCII strings of length up to `max_len`.
pub fn Gen::string(max_len~ : Int32 = 16) -> Gen[String] {
  {
    draw: cs => {
      let n = cs.draw_range(0, max_len)
      let sb = StringBuilder()
      for _i = 0; _i < n; _i = _i + 1 {
        let code = cs.draw_range(32, 126)
        sb.write_char(code.unsafe_to_char())
      }
      sb.to_string()
    },
  }
}

///|
/// Generate byte buffers of length up to `max_len`.
pub fn Gen::bytes(max_len~ : Int32 = 16) -> Gen[Bytes] {
  {
    draw: cs => {
      let n = cs.draw_range(0, max_len)
      let arr : Array[Byte] = []
      for _i = 0; _i < n; _i = _i + 1 {
        arr.push(cs.draw_range(0, 255).to_byte())
      }
      Bytes::from_array(arr)
    },
  }
}

///|
/// Bridge `quickcheck` arbitrary instances into a generator.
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
/// Report from a property run, including any shrunk counterexample.
pub(all) struct PropReport[T] {
  passed : Bool
  runs : Int32
  seed : UInt64
  counterexample : T?
  failure_msg : String?
  best_target : Double?
}

///|
/// Conjecture-style integrated shrinking: chunk delete, zeroing, swap, redistribute, bisect.
fn[T] shrink_choices(
  gen : Gen[T],
  prop : (T) -> Bool raise,
  init_seq : Array[Int32],
  init_val : T,
  max_steps : Int32,
) -> (Array[Int32], T) {
  let mut best_seq = init_seq
  let mut best_val = init_val
  let mut steps = 0
  let try_cand = (cand : Array[Int32]) => {
    if steps >= max_steps {
      return false
    }
    steps = steps + 1
    let rcs = ChoiceStream::from_replay(cand)
    let val = (gen.draw)(rcs)
    let rec = rcs.recorded()
    if !is_shortlex_smaller(rec, best_seq) {
      return false
    }
    let ok = prop(val) catch { _ => false }
    if !ok {
      best_seq = rec
      best_val = val
      true
    } else {
      false
    }
  }
  let mut improved = true
  while improved && steps < max_steps {
    improved = false
    // 1. Delete contiguous chunks (powers of 2 down to 1).
    let mut width = best_seq.length() / 2
    while width >= 1 && !improved && steps < max_steps {
      let mut i = 0
      while i + width <= best_seq.length() && steps < max_steps {
        if try_cand(delete_chunk(best_seq, i, width)) {
          improved = true
          break
        }
        i = i + 1
      }
      width = width / 2
    }
    if improved {
      continue
    }
    // 2. Binary-search individual choices toward 0.
    for idx = 0; idx < best_seq.length() && steps < max_steps; idx = idx + 1 {
      if best_seq[idx] > 0 {
        let mut lo = 0
        let mut hi = best_seq[idx]
        while lo < hi && steps < max_steps {
          let mid = lo + (hi - lo) / 2
          let cand = best_seq.copy()
          cand[idx] = mid
          if try_cand(cand) {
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
    if improved {
      continue
    }
    // 3. Swap adjacent inversions (a > b -> b, a) or redistribute (a, b -> a-d, b+d).
    for idx = 0; idx + 1 < best_seq.length() && steps < max_steps; idx = idx + 1 {
      if best_seq[idx] > best_seq[idx + 1] {
        let cand = best_seq.copy()
        let tmp = cand[idx]
        cand[idx] = cand[idx + 1]
        cand[idx + 1] = tmp
        if try_cand(cand) {
          improved = true
          break
        }
      }
    }
  }
  (best_seq, best_val)
}

///|
/// Run a property over generated samples and shrink the first falsifying choice tree.
pub fn[T : @debug.Debug] check_prop(
  gen : Gen[T],
  prop : (T) -> Bool raise,
  runs~ : Int32 = 100,
  seed~ : UInt64 = 0x5EED_2026UL,
  max_shrink_steps~ : Int32 = 200,
  target? : (T) -> Double,
  corpus? : SeedCorpus,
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
      let (best_seq, best_val) = shrink_choices(
        gen,
        prop,
        cs.recorded(),
        sample,
        max_shrink_steps,
      )
      if corpus is Some(c) {
        c.save("run-\{i + 1}", best_seq)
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
