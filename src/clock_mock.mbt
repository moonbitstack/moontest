///|
/// Manually advanced clock for deterministic timeout and polling tests.
pub struct FakeClock {
  priv mut now : Int64
}

///|
/// Create a clock starting at `start_ms` milliseconds.
pub fn FakeClock::new(start_ms~ : Int64 = 0L) -> FakeClock {
  { now: start_ms, }
}

///|
/// Read the current virtual time in milliseconds.
pub fn FakeClock::now_ms(self : FakeClock) -> Int64 {
  self.now
}

///|
/// Advance virtual time by `delta_ms`; negative deltas are ignored.
pub fn FakeClock::advance_ms(self : FakeClock, delta_ms : Int64) -> Unit {
  if delta_ms > 0L {
    self.now = self.now + delta_ms
  }
}

///|
/// Collects pushed items and completion state for stream assertions.
pub struct StreamProbe[T] {
  priv items_buf : Array[T]
  priv mut cursor : Int32
  priv mut completed : Bool
}

///|
/// Create an empty, incomplete stream probe.
pub fn[T] StreamProbe::new() -> StreamProbe[T] {
  { items_buf: [], cursor: 0, completed: false, }
}

///|
/// Append one item to the probe buffer.
pub fn[T] StreamProbe::push(self : StreamProbe[T], item : T) -> Unit {
  self.items_buf.push(item)
}

///|
/// Mark the stream as completed.
pub fn[T] StreamProbe::complete(self : StreamProbe[T]) -> Unit {
  self.completed = true
}

///|
/// Pop the next item in arrival order, raising when exhausted.
pub fn[T] StreamProbe::await_item(self : StreamProbe[T]) -> T raise TestError {
  if self.cursor >= self.items_buf.length() {
    raise AssertionFailed(
      msg="StreamProbe exhausted (cursor=\{self.cursor})",
      loc="StreamProbe::await_item",
    )
  }
  let v = self.items_buf[self.cursor]
  self.cursor = self.cursor + 1
  v
}

///|
/// Assert that the stream has been marked complete.
pub fn[T] StreamProbe::expect_complete(
  self : StreamProbe[T],
) -> Unit raise TestError {
  if !self.completed {
    raise AssertionFailed(
      msg="StreamProbe expected completion",
      loc="StreamProbe::expect_complete",
    )
  }
}

///|
/// Records calls and delegates each to a handler for contract testing.
pub struct Spy[Call, Ret] {
  priv recorded : Array[Call]
  priv handler : (Call) -> Ret
}

///|
/// Create a spy wrapping `handler`.
pub fn[Call, Ret] Spy::new(handler : (Call) -> Ret) -> Spy[Call, Ret] {
  { recorded: [], handler, }
}

///|
/// Record `call` and return the handler result.
pub fn[Call, Ret] Spy::invoke(self : Spy[Call, Ret], call : Call) -> Ret {
  self.recorded.push(call)
  (self.handler)(call)
}

///|
/// Number of recorded calls since creation or the last reset.
pub fn[Call, Ret] Spy::call_count(self : Spy[Call, Ret]) -> Int32 {
  self.recorded.length()
}

///|
/// Return a copy of all recorded calls in invocation order.
pub fn[Call, Ret] Spy::calls(self : Spy[Call, Ret]) -> Array[Call] {
  self.recorded.copy()
}

///|
/// Clear recorded calls without changing the handler.
pub fn[Call, Ret] Spy::reset(self : Spy[Call, Ret]) -> Unit {
  self.recorded.clear()
}

///|
/// Tracks named resource handles and reports anything left open.
pub struct LeakGuard {
  priv open_handles : Map[String, Int32]
}

///|
/// Create a guard with no acquired handles.
pub fn LeakGuard::new() -> LeakGuard {
  { open_handles: Map([]), }
}

///|
/// Record one acquisition of the named handle.
pub fn LeakGuard::acquire(self : LeakGuard, name : String) -> Unit {
  let prev = self.open_handles.get(name).unwrap_or(0)
  self.open_handles[name] = prev + 1
}

///|
/// Record one release of the named handle.
pub fn LeakGuard::release(self : LeakGuard, name : String) -> Unit {
  let prev = self.open_handles.get(name).unwrap_or(0)
  if prev <= 1 {
    self.open_handles.remove(name)
  } else {
    self.open_handles[name] = prev - 1
  }
}

///|
/// Fail with `AssertionFailed` if any handle remains acquired.
pub fn LeakGuard::assert_clean(self : LeakGuard) -> Unit raise TestError {
  if self.open_handles.length() > 0 {
    let leaked : Array[String] = []
    for k, v in self.open_handles {
      leaked.push("\{k}x\{v}")
    }
    let joined = leaked.join(", ")
    raise AssertionFailed(
      msg="LeakGuard detected unclosed resources: \{joined}",
      loc="LeakGuard::assert_clean",
    )
  }
}
