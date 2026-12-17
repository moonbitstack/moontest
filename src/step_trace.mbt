///|
/// Receives callbacks when a traced step starts passing or fails.
pub(open) trait StepHook {
  /// Called when a step is entered.
  fn on_step_ris(Self, String, Int64) -> Unit
  /// Called when a step exits with an error.
  fn on_step_fail(Self, String, Int64) -> Unit
}

///|
/// Recorded time span for one step in a trace.
#derive(Eq, @debug.Debug, ToJson)
pub(all) struct TraceSpan {
  name : String
  path : Array[String]
  start_tick : Int64
  end_tick : Int64
  ok : Bool
  clue : String
}

///|
/// Accumulates trace spans and serialises them as JSON.
pub struct TraceRecorder {
  priv spans : Array[TraceSpan]
}

///|
/// Create an empty trace recorder.
pub fn TraceRecorder::new() -> TraceRecorder {
  { spans: [], }
}

///|
/// Append one span with its path, tick range, outcome, and clue.
pub fn TraceRecorder::record(
  self : TraceRecorder,
  name : String,
  path : Array[String],
  start_tick : Int64,
  end_tick : Int64,
  ok : Bool,
  clue : String,
) -> Unit {
  self.spans.push({ name, path, start_tick, end_tick, ok, clue, })
}

///|
/// Return a copy of all recorded spans.
pub fn TraceRecorder::spans(self : TraceRecorder) -> Array[TraceSpan] {
  self.spans.copy()
}

///|
/// Serialise all spans as indented JSON.
pub fn TraceRecorder::to_json_string(self : TraceRecorder) -> String {
  let items = self.spans.map(s => @json.ToJson::to_json(s))
  @moonjson.dumps(Json::array(items), indent=2)
}
