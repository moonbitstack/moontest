///|
pub struct FakeClock {
  priv mut now : Int64
}

///|
pub fn FakeClock::new(start_ms~ : Int64 = 0L) -> FakeClock {
  { now: start_ms, }
}

///|
pub fn FakeClock::now_ms(self : FakeClock) -> Int64 {
  self.now
}

///|
pub fn FakeClock::advance_ms(self : FakeClock, delta_ms : Int64) -> Unit {
  if delta_ms > 0L {
    self.now = self.now + delta_ms
  }
}

///|
pub struct StreamProbe[T] {
  priv items_buf : Array[T]
  priv mut cursor : Int32
  priv mut completed : Bool
}

///|
pub fn[T] StreamProbe::new() -> StreamProbe[T] {
  { items_buf: [], cursor: 0, completed: false, }
}

///|
pub fn[T] StreamProbe::push(self : StreamProbe[T], item : T) -> Unit {
  self.items_buf.push(item)
}

///|
pub fn[T] StreamProbe::complete(self : StreamProbe[T]) -> Unit {
  self.completed = true
}

///|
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
pub struct Spy[Call, Ret] {
  priv recorded : Array[Call]
  priv handler : (Call) -> Ret
}

///|
pub fn[Call, Ret] Spy::new(handler : (Call) -> Ret) -> Spy[Call, Ret] {
  { recorded: [], handler, }
}

///|
pub fn[Call, Ret] Spy::invoke(self : Spy[Call, Ret], call : Call) -> Ret {
  self.recorded.push(call)
  (self.handler)(call)
}

///|
pub fn[Call, Ret] Spy::call_count(self : Spy[Call, Ret]) -> Int32 {
  self.recorded.length()
}

///|
pub fn[Call, Ret] Spy::calls(self : Spy[Call, Ret]) -> Array[Call] {
  self.recorded.copy()
}

///|
pub fn[Call, Ret] Spy::reset(self : Spy[Call, Ret]) -> Unit {
  self.recorded.clear()
}

///|
pub struct LeakGuard {
  priv open_handles : Map[String, Int32]
}

///|
pub fn LeakGuard::new() -> LeakGuard {
  { open_handles: Map([]), }
}

///|
pub fn LeakGuard::acquire(self : LeakGuard, name : String) -> Unit {
  let prev = self.open_handles.get(name).unwrap_or(0)
  self.open_handles[name] = prev + 1
}

///|
pub fn LeakGuard::release(self : LeakGuard, name : String) -> Unit {
  let prev = self.open_handles.get(name).unwrap_or(0)
  if prev <= 1 {
    self.open_handles.remove(name)
  } else {
    self.open_handles[name] = prev - 1
  }
}

///|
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
