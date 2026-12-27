///|
/// Deferred assertion value produced by `expect` or `require`.
pub struct Assertion[T] {
  actual : T
  fatal : Bool
  loc : String
}

///|
/// Wrap a value as a non-fatal assertion.
#callsite(autofill(args_loc, loc))
pub fn[T] expect(
  actual : T,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> Assertion[T] {
  let _ = args_loc
  { actual, fatal: false, loc: loc.to_string(), }
}

///|
/// Wrap a value as a fatal precondition assertion.
#callsite(autofill(args_loc, loc))
pub fn[T] require(
  actual : T,
  loc~ : SourceLoc,
  args_loc~ : ArgsLoc,
) -> Assertion[T] {
  let _ = args_loc
  { actual, fatal: true, loc: loc.to_string(), }
}

///|
fn raise_assertion(
  fatal : Bool,
  msg : String,
  loc : String,
) -> Unit raise TestError {
  if fatal {
    raise PreconditionFailed(msg~, loc~)
  } else {
    raise AssertionFailed(msg~, loc~)
  }
}

///|
/// Assert equality with `expected`, raising `AssertionFailed` or `PreconditionFailed`.
pub fn[T : Eq + @debug.Debug] Assertion::to_eq(
  self : Assertion[T],
  expected : T,
  clue~ : String = "",
) -> Unit raise TestError {
  if self.actual != expected {
    let act_s = @debug.to_string(self.actual)
    let exp_s = @debug.to_string(expected)
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(
      self.fatal,
      "expected \{exp_s}, got \{act_s}\{extra}",
      self.loc,
    )
  }
}

///|
/// Assert inequality with `unexpected`.
pub fn[T : Eq + @debug.Debug] Assertion::to_ne(
  self : Assertion[T],
  unexpected : T,
  clue~ : String = "",
) -> Unit raise TestError {
  if self.actual == unexpected {
    let act_s = @debug.to_string(self.actual)
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(self.fatal, "expected value != \{act_s}\{extra}", self.loc)
  }
}

///|
/// Assert that a boolean assertion is true.
pub fn Assertion::to_be_true(
  self : Assertion[Bool],
  clue~ : String = "",
) -> Unit raise TestError {
  if !self.actual {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(self.fatal, "expected true, got false\{extra}", self.loc)
  }
}

///|
/// Assert that a boolean assertion is false.
pub fn Assertion::to_be_false(
  self : Assertion[Bool],
  clue~ : String = "",
) -> Unit raise TestError {
  if self.actual {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(self.fatal, "expected false, got true\{extra}", self.loc)
  }
}

///|
/// Assert that a predicate holds for the asserted value.
pub fn[T : @debug.Debug] Assertion::to_satisfy(
  self : Assertion[T],
  pred : (T) -> Bool,
  desc~ : String = "predicate",
) -> Unit raise TestError {
  if !pred(self.actual) {
    let act_s = @debug.to_string(self.actual)
    raise_assertion(self.fatal, "value \{act_s} failed \{desc}", self.loc)
  }
}

///|
/// Assert that a matcher accepts the asserted value.
pub fn[T : @debug.Debug] Assertion::to_match(
  self : Assertion[T],
  m : Matcher[T],
) -> Unit raise TestError {
  if !(m.pred)(self.actual) {
    let act_s = @debug.to_string(self.actual)
    raise_assertion(
      self.fatal,
      "matcher failed: \{m.desc}, got \{act_s}",
      self.loc,
    )
  }
}

///|
/// Assert equality directly without building an `Assertion`.
#callsite(autofill(loc))
pub fn[T : Eq + @debug.Debug] expect_eq(
  actual : T,
  expected : T,
  clue~ : String = "",
  loc~ : SourceLoc,
) -> Unit raise TestError {
  if actual != expected {
    let act_s = @debug.to_string(actual)
    let exp_s = @debug.to_string(expected)
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise AssertionFailed(
      msg="expected \{exp_s}, got \{act_s}\{extra}",
      loc=loc.to_string(),
    )
  }
}

///|
/// Run all checks, collect their failures, and raise one combined `AssertionFailed`.
#callsite(autofill(loc))
pub fn expect_all(
  checks : Array[() -> Unit raise],
  loc~ : SourceLoc,
) -> Unit raise TestError {
  let failures : Array[String] = []
  for chk in checks {
    chk() catch {
      e => failures.push("\{e}")
    }
  }
  if failures.length() > 0 {
    let joined = failures.join("; ")
    raise AssertionFailed(
      msg="expect_all collected \{failures.length()} failure(s): \{joined}",
      loc=loc.to_string(),
    )
  }
}

///|
/// Poll an async probe until it equals `expected`, raising `TimeoutExceeded` on expiry.
#callsite(autofill(loc))
pub async fn[T : Eq + @debug.Debug] expect_poll(
  probe : async () -> T,
  expected : T,
  timeout_ms~ : Int32 = 1000,
  interval_ms~ : Int32 = 10,
  clock? : FakeClock,
  loc~ : SourceLoc,
) -> Unit {
  let mut elapsed = 0
  let step_ms = if interval_ms <= 0 { 1 } else { interval_ms }
  for ;; {
    let cur = probe()
    if cur == expected {
      return
    }
    if elapsed >= timeout_ms {
      let act_s = @debug.to_string(cur)
      let exp_s = @debug.to_string(expected)
      raise TimeoutExceeded(
        msg="expect_poll timed out after \{timeout_ms}ms at \{loc}: expected \{exp_s}, got \{act_s}",
      )
    }
    if clock is Some(c) {
      c.advance_ms(step_ms.to_int64())
    }
    elapsed = elapsed + step_ms
  }
}

///|
/// Check an invariant repeatedly for `duration_ms` virtual milliseconds.
#callsite(autofill(loc))
pub async fn continually(
  check : async () -> Bool,
  duration_ms~ : Int32 = 100,
  interval_ms~ : Int32 = 10,
  clock? : FakeClock,
  loc~ : SourceLoc,
) -> Unit {
  let mut elapsed = 0
  let step_ms = if interval_ms <= 0 { 1 } else { interval_ms }
  while elapsed <= duration_ms {
    if !check() {
      raise AssertionFailed(
        msg="continually invariant failed at \{elapsed}ms",
        loc=loc.to_string(),
      )
    }
    if clock is Some(c) {
      c.advance_ms(step_ms.to_int64())
    }
    elapsed = elapsed + step_ms
  }
}

///|
/// Composable predicate with a human-readable description for assertion failures.
struct Matcher[T] {
  pred : (T) -> Bool
  desc : String
}

///|
/// Build a matcher from a description and predicate.
pub fn[T] matcher(desc : String, pred : (T) -> Bool) -> Matcher[T] {
  { pred, desc, }
}

///|
/// Evaluate the matcher on `value`.
pub fn[T] Matcher::matches(self : Matcher[T], value : T) -> Bool {
  (self.pred)(value)
}

///|
/// Return a matcher requiring both this matcher and `other` to accept.
pub fn[T] Matcher::and_(self : Matcher[T], other : Matcher[T]) -> Matcher[T] {
  {
    pred: v => (self.pred)(v) && (other.pred)(v),
    desc: "(\{self.desc} && \{other.desc})",
  }
}

///|
/// Return a matcher that negates this matcher.
pub fn[T] Matcher::not_(self : Matcher[T]) -> Matcher[T] {
  { pred: v => !(self.pred)(v), desc: "not(\{self.desc})", }
}

///|
/// Register a custom named matcher for `expect_extend`.
pub fn[T] expect_extend(
  registry : Map[String, Matcher[T]],
  name : String,
  m : Matcher[T],
) -> Unit {
  registry[name] = m
}

///|
/// Assert that an array contains `item`.
pub fn[T : Eq + @debug.Debug] Assertion::to_contain(
  self : Assertion[Array[T]],
  item : T,
  clue~ : String = "",
) -> Unit raise TestError {
  if !self.actual.contains(item) {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(
      self.fatal,
      "expected array to contain \{@debug.to_string(item)}\{extra}",
      self.loc,
    )
  }
}

///|
/// Assert that an array has exact length `expected`.
pub fn[T] Assertion::to_have_length(
  self : Assertion[Array[T]],
  expected : Int32,
  clue~ : String = "",
) -> Unit raise TestError {
  let len = self.actual.length()
  if len != expected {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(
      self.fatal,
      "expected length \{expected}, got \{len}\{extra}",
      self.loc,
    )
  }
}

///|
/// Assert that a floating-point value is approximately equal to `expected`.
pub fn Assertion::to_approx_eq(
  self : Assertion[Double],
  expected : Double,
  abs_tol~ : Double = 1.0e-9,
  rel_tol~ : Double = 1.0e-9,
  clue~ : String = "",
) -> Unit raise TestError {
  let diff = (self.actual - expected).abs()
  let scale = if self.actual.abs() > expected.abs() {
    self.actual.abs()
  } else {
    expected.abs()
  }
  if diff > abs_tol && diff > rel_tol * scale {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(
      self.fatal,
      "expected \{expected} ± \{abs_tol}, got \{self.actual} (diff=\{diff})\{extra}",
      self.loc,
    )
  }
}

///|
/// Assert that a string matches the regular expression `pattern`.
pub fn Assertion::to_match_regex(
  self : Assertion[String],
  pattern : String,
  clue~ : String = "",
) -> Unit raise TestError {
  if !match_regex(pattern, self.actual) {
    let extra = if clue == "" { "" } else { " (\{clue})" }
    raise_assertion(
      self.fatal,
      "expected '\{self.actual}' to match /\{pattern}/\{extra}",
      self.loc,
    )
  }
}

///|
/// Assert that a throwing thunk raises an error classified as `expected`.
#callsite(autofill(loc))
pub fn[T] to_raise_class(
  body : () -> T raise,
  expected : @moonward.ErrorClass,
  classify~ : (Error) -> @moonward.ErrorClass = err => {
    match err {
      AssertionFailed(_) | PreconditionFailed(_) => @moonward.Refused
      TimeoutExceeded(_) => @moonward.Exceeded
      _ => @moonward.Broken
    }
  },
  loc~ : SourceLoc,
) -> Unit raise TestError {
  try {
    let _ = body()
  } catch {
    err => {
      let actual = classify(err)
      if actual != expected {
        raise AssertionFailed(
          msg="expected error class \{expected}, got \{actual} (\{err})",
          loc=loc.to_string(),
        )
      }
      return
    }
  }
  raise AssertionFailed(
    msg="expected error class \{expected}, but call succeeded",
    loc=loc.to_string(),
  )
}
