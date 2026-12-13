///|
pub(all) suberror TestError {
  AssertionFailed(msg~ : String, loc~ : String)
  PreconditionFailed(msg~ : String, loc~ : String)
  TimeoutExceeded(msg~ : String)
  FixtureError(msg~ : String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum FixtureScope {
  Case
  Suite
  Module
  Session
}

///|
pub(all) struct Fixture[T] {
  name : String
  scope : FixtureScope
  setup : () -> T raise
  teardown : (T, Error?) -> Unit
}

///|
pub fn[T] fixture(
  name : String,
  scope~ : FixtureScope = Case,
  setup : () -> T raise,
  teardown~ : (T, Error?) -> Unit = (_, _) => (),
) -> Fixture[T] {
  { name, scope, setup, teardown, }
}

///|
pub(open) trait FixtureResolver {
  fn resolve_scoped(Self, Int32, SourceLoc) -> Bool raise
  fn close_scoped(Self, Error?) -> Unit
}

///|
pub impl FixtureResolver for @moondi.Container with fn resolve_scoped(
  self,
  _key_id,
  _loc,
) {
  let _ = self
  true
}

///|
pub impl FixtureResolver for @moondi.Container with fn close_scoped(self, _err) {
  let _ = self
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum Mark {
  Slow
  Live
  Flaky
  XFail(reason~ : String)
  Quarantine(reason~ : String)
  Tag(String)
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct TestSpec {
  name : String
  tags : Array[String]
  marks : Array[Mark]
  timeout_ms : Int32
  retries : Int32
}

///|
pub fn test_spec(name : String) -> TestSpec {
  { name, tags: [], marks: [], timeout_ms: 30_000, retries: 0, }
}

///|
pub fn TestSpec::with_tag(self : TestSpec, tag : String) -> TestSpec {
  let tags = self.tags.copy()
  tags.push(tag)
  let marks = self.marks.copy()
  marks.push(Tag(tag))
  { ..self, tags, marks, }
}

///|
pub fn TestSpec::with_timeout(self : TestSpec, timeout_ms : Int32) -> TestSpec {
  { ..self, timeout_ms, }
}

///|
pub fn TestSpec::with_retry(self : TestSpec, retries : Int32) -> TestSpec {
  { ..self, retries, }
}

///|
pub fn TestSpec::quarantine(self : TestSpec, reason : String) -> TestSpec {
  let marks = self.marks.copy()
  marks.push(Quarantine(reason~))
  { ..self, marks, }
}

///|
pub fn TestSpec::xfail(self : TestSpec, reason : String) -> TestSpec {
  let marks = self.marks.copy()
  marks.push(XFail(reason~))
  { ..self, marks, }
}

///|
pub fn TestSpec::matches(
  self : TestSpec,
  pattern~ : String = "*",
  shard_idx~ : Int32 = 0,
  shard_total~ : Int32 = 1,
) -> Bool {
  let glob_ok = @moonglob.glob_match(pattern, self.name) catch { _ => false }
  if !glob_ok {
    return false
  }
  if shard_total <= 1 {
    return true
  }
  let mut h = 0
  for ch in self.name {
    h = (h * 31 + ch.to_int()) & 0x7FFF_FFFF
  }
  h % shard_total == shard_idx
}

///|
pub struct TestCtx {
  name : String
  priv scope_opt : @moondi.Scope?
  priv cleanups : Array[(Error?) -> Unit]
  priv clues : Array[String]
  priv logs : Array[String]
  priv step_stack : Array[String]
  priv events : Array[LtpEvent]
  priv recorder : TraceRecorder
  priv hooks : Array[&StepHook]
  priv mut tick : Int64
}

///|
pub fn TestCtx::new(
  name~ : String = "root",
  container? : @moondi.Container,
) -> TestCtx {
  let scope_opt = match container {
    Some(c) => Some(c.open_scope())
    None => None
  }
  {
    name,
    scope_opt,
    cleanups: [],
    clues: [],
    logs: [],
    step_stack: [],
    events: [],
    recorder: TraceRecorder::new(),
    hooks: [],
    tick: 0L,
  }
}

///|
pub fn TestCtx::di_scope(self : TestCtx) -> @moondi.Scope? {
  self.scope_opt
}

///|
#alias("_[_]")
pub fn[T] TestCtx::at(self : TestCtx, key : @moondi.Key[T]) -> T raise {
  match self.scope_opt {
    Some(s) => s.at(key)
    None => raise FixtureError(msg="TestCtx has no @moondi.Container bound")
  }
}

///|
#callsite(autofill(loc))
pub fn[T] TestCtx::get(
  self : TestCtx,
  key : @moondi.Key[T],
  loc~ : SourceLoc,
) -> T raise {
  match self.scope_opt {
    Some(s) => s.get(key, loc~)
    None =>
      raise FixtureError(msg="TestCtx has no @moondi.Container bound at \{loc}")
  }
}

///|
pub fn TestCtx::defer_(self : TestCtx, cleanup : (Error?) -> Unit) -> Unit {
  self.cleanups.push(cleanup)
}

///|
pub fn TestCtx::clue(self : TestCtx, msg : String) -> Unit {
  self.clues.push(msg)
}

///|
pub fn TestCtx::capture_log(self : TestCtx, line : String) -> Unit {
  self.logs.push(line)
}

///|
pub fn TestCtx::add_step_hook(self : TestCtx, hook : &StepHook) -> Unit {
  self.hooks.push(hook)
}

///|
pub fn TestCtx::logs(self : TestCtx) -> Array[String] {
  self.logs.copy()
}

///|
pub fn TestCtx::clues(self : TestCtx) -> Array[String] {
  self.clues.copy()
}

///|
pub fn TestCtx::ltp_events(self : TestCtx) -> Array[LtpEvent] {
  self.events.copy()
}

///|
pub fn TestCtx::trace_json(self : TestCtx) -> String {
  self.recorder.to_json_string()
}

///|
pub fn TestCtx::close(self : TestCtx, failure~ : Error? = None) -> Unit {
  while self.cleanups.length() > 0 {
    let f = self.cleanups.pop().unwrap()
    f(failure)
  }
  if self.scope_opt is Some(s) {
    match failure {
      Some(e) => s.close(failure=e)
      None => s.close()
    }
  }
}

///|
#callsite(autofill(loc))
pub fn[R] TestCtx::step(
  self : TestCtx,
  name : String,
  body : (TestCtx) -> R raise,
  loc~ : SourceLoc,
) -> R raise {
  let _ = loc
  self.step_stack.push(name)
  self.tick = self.tick + 1L
  let t0 = self.tick
  let path = self.step_stack.copy()
  self.events.push(StepEntered(id=self.name, step_path=path, tick=t0))
  for h in self.hooks {
    h.on_step_ris(name, t0)
  }
  let res : Result[R, Error] = try body(self) catch {
    e => Err(e)
  } noraise {
    v => Ok(v)
  }
  self.tick = self.tick + 1L
  let t1 = self.tick
  let ok = res is Ok(_)
  self.events.push(
    StepExited(
      id=self.name,
      step_path=path,
      ok~,
      elapsed_us=(t1 - t0).to_double(),
    ),
  )
  self.recorder.record(name, path, t0, t1, ok, self.clues.join("; "))
  if !ok {
    for h in self.hooks {
      h.on_step_fail(name, t1)
    }
  }
  let _ = self.step_stack.pop()
  match res {
    Ok(v) => v
    Err(e) => raise e
  }
}

///|
#callsite(autofill(loc))
pub async fn[R] TestCtx::step_async(
  self : TestCtx,
  name : String,
  body : async (TestCtx) -> R,
  loc~ : SourceLoc,
) -> R {
  let _ = loc
  self.step_stack.push(name)
  self.tick = self.tick + 1L
  let t0 = self.tick
  let path = self.step_stack.copy()
  self.events.push(StepEntered(id=self.name, step_path=path, tick=t0))
  for h in self.hooks {
    h.on_step_ris(name, t0)
  }
  let res : Result[R, Error] = try body(self) catch {
    e => Err(e)
  } noraise {
    v => Ok(v)
  }
  self.tick = self.tick + 1L
  let t1 = self.tick
  let ok = res is Ok(_)
  self.events.push(
    StepExited(
      id=self.name,
      step_path=path,
      ok~,
      elapsed_us=(t1 - t0).to_double(),
    ),
  )
  self.recorder.record(name, path, t0, t1, ok, self.clues.join("; "))
  if !ok {
    for h in self.hooks {
      h.on_step_fail(name, t1)
    }
  }
  let _ = self.step_stack.pop()
  match res {
    Ok(v) => v
    Err(e) => raise e
  }
}

///|
pub fn TestCtx::sub_test(
  self : TestCtx,
  name : String,
  body : (TestCtx) -> Unit raise,
) -> Unit raise {
  let child = TestCtx::new(name="\{self.name}/\{name}")
  let res : Result[Unit, Error] = try body(child) catch {
    e => Err(e)
  } noraise {
    v => Ok(v)
  }
  match res {
    Ok(_) => child.close()
    Err(e) => {
      child.close(failure=Some(e))
      raise e
    }
  }
}
