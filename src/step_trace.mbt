///|
pub(open) trait StepHook {
  fn on_step_ris(Self, String, Int64) -> Unit
  fn on_step_fail(Self, String, Int64) -> Unit
}

///|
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
pub struct TraceRecorder {
  priv spans : Array[TraceSpan]
}

///|
pub fn TraceRecorder::new() -> TraceRecorder {
  { spans: [], }
}

///|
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
pub fn TraceRecorder::spans(self : TraceRecorder) -> Array[TraceSpan] {
  self.spans.copy()
}

///|
pub fn TraceRecorder::to_json_string(self : TraceRecorder) -> String {
  let items = self.spans.map(s => @json.ToJson::to_json(s))
  @moonjson.dumps(Json::array(items), indent=2)
}
