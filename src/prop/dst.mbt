///|
/// Deterministic virtual clock for concurrent simulation and DST tests.
struct SimClock {
  mut tick : Int64
  mut pending_tasks : Int32
  seen_sometimes : Map[String, Bool]
  seen_always : Map[String, Bool]
}

///|
/// Create a clock at tick 0 with no pending tasks.
pub fn SimClock::new() -> SimClock {
  { tick: 0L, pending_tasks: 0, seen_sometimes: Map([]), seen_always: Map([]), }
}

///|
/// Advance virtual time by `ticks` when positive.
pub fn SimClock::advance(self : SimClock, ticks : Int64) -> Unit {
  if ticks > 0L {
    self.tick = self.tick + ticks
  }
}

///|
/// Read the current tick.
pub fn SimClock::now(self : SimClock) -> Int64 {
  self.tick
}

///|
/// Set the number of pending simulated tasks.
pub fn SimClock::set_pending(self : SimClock, count : Int32) -> Unit {
  self.pending_tasks = count
}

///|
/// Drain pending tasks tick by tick until idle or the step budget expires.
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
/// Record that `tag` was observed when `cond` holds.
pub fn SimClock::sometimes(self : SimClock, tag : String, cond : Bool) -> Unit {
  if cond {
    self.seen_sometimes[tag] = true
  }
}

///|
/// Record an `always` invariant check under `tag`.
pub fn SimClock::always(self : SimClock, tag : String, cond : Bool) -> Unit {
  let prev = self.seen_always.get(tag).unwrap_or(true)
  self.seen_always[tag] = prev && cond
}

///|
/// Return whether `tag` was ever observed by `sometimes`.
pub fn SimClock::was_reached(self : SimClock, tag : String) -> Bool {
  self.seen_sometimes.get(tag).unwrap_or(false)
}

///|
/// Return whether `tag` remained true on every `always` check.
pub fn SimClock::always_held(self : SimClock, tag : String) -> Bool {
  self.seen_always.get(tag).unwrap_or(true)
}

///|
/// Open fault injection hook for DST network and storage simulators.
pub(open) trait FaultInjector {
  /// Return whether a network packet from `src` to `dst` should be dropped.
  fn should_drop(Self, String, String, UInt32) -> Bool
  /// Return the delivery delay in virtual ticks.
  fn delay_ticks(Self, UInt32) -> Int64
  /// Return whether a storage write should suffer an I/O fault.
  fn inject_io_error(Self, String, UInt32) -> String?
}

///|
/// Scheduled discrete event executed by `SimScheduler`.
priv struct SimEvent {
  at_tick : Int64
  seq : Int64
  label : String
  action : () -> Unit
}

///|
/// Deterministic event-priority-queue scheduler for DST simulation.
pub struct SimScheduler {
  clock : SimClock
  priv queue : Array[SimEvent]
  priv rng : @chacha.ChaCha12
  priv mut next_seq : Int64
  priv trace : Array[String]
}

///|
/// Create a seeded deterministic scheduler.
pub fn SimScheduler::new(seed~ : UInt64 = 0xD570_2026UL) -> SimScheduler {
  let b = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    b[i] = ((seed >> (i * 8)) & 0xFFUL).to_byte()
  }
  {
    clock: SimClock::new(),
    queue: [],
    rng: @chacha.ChaCha12::from_seed(Bytes::from_array(b)),
    next_seq: 0L,
    trace: [],
  }
}

///|
/// Schedule a callback after `delay_ticks` virtual ticks.
pub fn SimScheduler::schedule(
  self : SimScheduler,
  label : String,
  delay_ticks : Int64,
  action : () -> Unit,
) -> Unit {
  let safe_delay = if delay_ticks < 0L { 0L } else { delay_ticks }
  let at_tick = self.clock.now() + safe_delay
  let seq = self.next_seq
  self.next_seq = self.next_seq + 1L
  self.queue.push({ at_tick, seq, label, action, })
}

///|
/// Run scheduled events in deterministic `(at_tick, seeded_tie)` order until idle or step limit.
pub fn SimScheduler::run_until_idle(
  self : SimScheduler,
  max_events~ : Int32 = 1000,
) -> Bool {
  let mut executed = 0
  while self.queue.length() > 0 && executed < max_events {
    let mut best_i = 0
    for i = 1; i < self.queue.length(); i = i + 1 {
      let a = self.queue[i]
      let b = self.queue[best_i]
      if a.at_tick < b.at_tick || (a.at_tick == b.at_tick && a.seq < b.seq) {
        best_i = i
      }
    }
    let ev = self.queue.remove(best_i)
    if ev.at_tick > self.clock.now() {
      self.clock.advance(ev.at_tick - self.clock.now())
    }
    self.trace.push("@\{self.clock.now()}:\{ev.label}")
    (ev.action)()
    executed = executed + 1
  }
  self.queue.length() == 0
}

///|
/// Draw a deterministic 32-bit random word from the scheduler RNG.
pub fn SimScheduler::next_u32(self : SimScheduler) -> UInt32 {
  self.rng.next_u32()
}

///|
/// Return a copy of executed event labels in deterministic order.
pub fn SimScheduler::event_trace(self : SimScheduler) -> Array[String] {
  self.trace.copy()
}

///|
/// Packet waiting in flight inside `SimNet`.
pub(all) struct NetPacket {
  from : String
  to : String
  payload : String
  deliver_tick : Int64
}

///|
/// Deterministic simulated network with drop, jitter, reorder, and asymmetric partitions.
struct SimNet {
  partitions : Map[String, Bool]
  inflight : Array[NetPacket]
  rng : @chacha.ChaCha12
  drop_pct : Int32
  max_jitter : Int64
}

///|
/// Create a simulated network with optional packet drop percentage and max jitter ticks.
pub fn SimNet::new(
  seed~ : UInt64 = 0x1E70_2026UL,
  drop_pct~ : Int32 = 0,
  max_jitter~ : Int64 = 5L,
) -> SimNet {
  let b = FixedArray::make(32, b'\x00')
  for i = 0; i < 8; i = i + 1 {
    b[i] = ((seed >> (i * 8)) & 0xFFUL).to_byte()
  }
  {
    partitions: Map([]),
    inflight: [],
    rng: @chacha.ChaCha12::from_seed(Bytes::from_array(b)),
    drop_pct,
    max_jitter,
  }
}

///|
/// Add a directed network partition blocking packets from `src` to `dst`.
pub fn SimNet::partition(self : SimNet, src : String, dst : String) -> Unit {
  self.partitions["\{src}->\{dst}"] = true
}

///|
/// Heal a directed network partition between `src` and `dst`.
pub fn SimNet::heal(self : SimNet, src : String, dst : String) -> Unit {
  self.partitions.remove("\{src}->\{dst}")
}

///|
/// Send a packet into the simulated network; returns false if dropped or partitioned.
pub fn SimNet::send(
  self : SimNet,
  from : String,
  to : String,
  payload : String,
  now_tick : Int64,
) -> Bool {
  if self.partitions.get("\{from}->\{to}").unwrap_or(false) {
    return false
  }
  let r = (self.rng.next_u32() % 100U).reinterpret_as_int()
  if r < self.drop_pct {
    return false
  }
  let jitter = if self.max_jitter > 0L {
    (self.rng.next_u32() % (self.max_jitter + 1L).to_uint()).to_int64()
  } else {
    0L
  }
  self.inflight.push({ from, to, payload, deliver_tick: now_tick + jitter, })
  true
}

///|
/// Drain all packets whose delivery tick is at or before `now_tick`.
pub fn SimNet::deliver_ready(
  self : SimNet,
  now_tick : Int64,
) -> Array[NetPacket] {
  let ready : Array[NetPacket] = []
  let keep : Array[NetPacket] = []
  for pkt in self.inflight {
    if pkt.deliver_tick <= now_tick {
      ready.push(pkt)
    } else {
      keep.push(pkt)
    }
  }
  self.inflight.clear()
  for k in keep {
    self.inflight.push(k)
  }
  ready
}

///|
/// Deterministic virtual filesystem modelling dirty pages, `fsync`, torn writes, and crashes.
struct SimFs {
  durable : Map[String, String]
  dirty : Map[String, String]
  mut inject_err : String?
}

///|
/// Create an empty virtual filesystem.
pub fn SimFs::new() -> SimFs {
  { durable: Map([]), dirty: Map([]), inject_err: None, }
}

///|
/// Inject a sticky I/O fault (e.g. `ENOSPC` or `EIO`) on subsequent writes.
pub fn SimFs::set_error(self : SimFs, err : String?) -> Unit {
  self.inject_err = err
}

///|
/// Write `content` to the dirty buffer of `path`.
pub fn SimFs::write(
  self : SimFs,
  path : String,
  content : String,
) -> Result[Unit, String] {
  match self.inject_err {
    Some(e) => Err(e)
    None => {
      self.dirty[path] = content
      Ok(())
    }
  }
}

///|
/// Persist the dirty buffer of `path` to durable storage.
pub fn SimFs::fsync(self : SimFs, path : String) -> Unit {
  if self.dirty.get(path) is Some(content) {
    self.durable[path] = content
  }
}

///|
/// Read the latest visible content of `path` (dirty overrides durable).
pub fn SimFs::read(self : SimFs, path : String) -> String? {
  match self.dirty.get(path) {
    Some(v) => Some(v)
    None => self.durable.get(path)
  }
}

///|
/// Simulate power loss discarding all unsynced dirty buffers.
pub fn SimFs::crash_power_loss(self : SimFs) -> Unit {
  self.dirty.clear()
}

///|
/// Simulate a half-sector torn write by truncating `path`'s dirty write to `keep_bytes`.
pub fn SimFs::tear_write(
  self : SimFs,
  path : String,
  keep_bytes : Int32,
) -> Unit {
  if self.dirty.get(path) is Some(content) {
    let chars = content.to_array()
    let end = if keep_bytes < 0 {
      0
    } else if keep_bytes > chars.length() {
      chars.length()
    } else {
      keep_bytes
    }
    let sb = StringBuilder()
    for i = 0; i < end; i = i + 1 {
      sb.write_char(chars[i])
    }
    self.durable[path] = sb.to_string()
    self.dirty.remove(path)
  }
}
