///|
/// Recorded invocation and response interval for linearizability checking.
#derive(Eq, @debug.Debug)
pub(all) struct HistoryOp[In, Out] {
  call_tick : Int64
  return_tick : Int64
  client : Int32
  input : In
  output : Out
}

///|
/// Sequential reference specification consumed by the Porcupine linearizability checker.
pub(all) struct SequentialSpec[State, In, Out] {
  init : () -> State
  step : (State, In, Out) -> (Bool, State)
  state_key : (State) -> String
}

///|
/// Outcome of checking whether a concurrent history is linearizable.
#derive(Eq, @debug.Debug)
pub(all) enum LinearResult {
  Linearizable
  Violation(timeline~ : String)
}

///|
/// Render an ASCII concurrent call/return interval timeline for diagnostics.
pub fn[In : @debug.Debug, Out : @debug.Debug] render_timeline(
  ops : Array[HistoryOp[In, Out]],
) -> String {
  let sb = StringBuilder()
  for i = 0; i < ops.length(); i = i + 1 {
    let op = ops[i]
    sb.write_string(
      "c\{op.client} [\{op.call_tick}..\{op.return_tick}] \{@debug.to_string(op.input)} -> \{@debug.to_string(op.output)}\n",
    )
  }
  sb.to_string()
}

///|
/// Wing & Gong linearizability search with bitset state memoization.
pub fn[State, In : @debug.Debug, Out : @debug.Debug] check_linearizable(
  spec : SequentialSpec[State, In, Out],
  ops : Array[HistoryOp[In, Out]],
) -> LinearResult {
  let n = ops.length()
  if n == 0 {
    return Linearizable
  }
  if n > 30 {
    return Violation(
      timeline="history too large for exact bitmask search (n=\{n} > 30)",
    )
  }
  let full_mask = (1 << n) - 1
  let seen : Map[String, Bool] = Map([])
  fn search(mask : Int32, state : State) -> Bool {
    if mask == full_mask {
      return true
    }
    let memo_key = "\{mask}:\{(spec.state_key)(state)}"
    if seen.get(memo_key).unwrap_or(false) {
      return false
    }
    // Earliest return tick among remaining unlinearized operations.
    let mut min_ret = 0x7FFF_FFFF_FFFF_FFFFL
    for i = 0; i < n; i = i + 1 {
      if (mask & (1 << i)) == 0 && ops[i].return_tick < min_ret {
        min_ret = ops[i].return_tick
      }
    }
    for i = 0; i < n; i = i + 1 {
      if (mask & (1 << i)) == 0 && ops[i].call_tick <= min_ret {
        let (ok, next_state) = (spec.step)(state, ops[i].input, ops[i].output)
        if ok && search(mask | (1 << i), next_state) {
          return true
        }
      }
    }
    seen[memo_key] = true
    false
  }

  if search(0, (spec.init)()) {
    Linearizable
  } else {
    Violation(timeline=render_timeline(ops))
  }
}
