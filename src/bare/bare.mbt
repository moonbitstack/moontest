///|
/// Line-oriented console sink for bare-metal test output.
pub(open) trait ConsoleSink: @moontest.Reporter {
  /// Write one line to the console sink.
  fn write_line(Self, String) -> Unit
}

///|
/// In-memory console sink retaining written lines for inspection.
pub struct RingConsoleSink {
  priv lines : Array[String]
}

///|
/// Create an empty ring console sink.
pub fn RingConsoleSink::new() -> RingConsoleSink {
  { lines: [], }
}

///|
pub impl @moontest.Reporter for RingConsoleSink with fn format_report(
  _self,
  cases,
) {
  let tap = @moontest.Tap14Reporter::new()
  @moontest.Reporter::format_report(tap, cases)
}

///|
pub impl ConsoleSink for RingConsoleSink with fn write_line(self, line) {
  self.lines.push(line)
}

///|
/// Return a copy of all lines written to the sink.
pub fn RingConsoleSink::snapshot(self : RingConsoleSink) -> Array[String] {
  self.lines.copy()
}

///|
/// Single bare-metal test case returning success as a boolean.
pub(all) struct BareCase {
  name : String
  run : () -> Bool
}

///|
/// Run bare cases, write a TAP report to `sink`, and return a process exit code.
pub fn run_bare_suite(cases : Array[BareCase], sink : &ConsoleSink) -> Int32 {
  let reports : Array[@moontest.CaseReport] = []
  let mut any_fail = false
  for c in cases {
    let ok = (c.run)()
    if !ok {
      any_fail = true
    }
    reports.push({
      id: c.name,
      passed: ok,
      duration_ms: 0.0,
      message: if ok {
        ""
      } else {
        "bare assertion failed"
      },
      repro_cmd: "qemu-system-riscv64 -kernel test.elf",
    })
  }
  sink.write_line(@moontest.Reporter::format_report(sink, reports))
  if any_fail {
    1
  } else {
    0
  }
}
