///|
test "bare suite reports failures with a non-zero exit code" {
  let sink = @bare.RingConsoleSink::new()
  let cases : Array[@bare.BareCase] = [
    { name: "boot", run: () => true, },
    { name: "uart_loopback", run: () => false, },
  ]
  let code = @bare.run_bare_suite(cases, sink)
  assert_eq(code, 1)
  let lines = sink.snapshot()
  assert_eq(lines.length(), 1)
  assert_true(lines[0].contains("not ok 2 - uart_loopback"))
  assert_true(lines[0].contains("bare assertion failed"))
}

///|
test "bare suite succeeds when every case passes" {
  let sink = @bare.RingConsoleSink::new()
  let timer : Array[@bare.BareCase] = [{ name: "timer", run: () => true, }]
  let code = @bare.run_bare_suite(timer, sink)
  assert_eq(code, 0)
  assert_true(sink.snapshot()[0].contains("ok 1 - timer"))
}
