///|
test "bare suite runs with RingConsoleSink" {
  let sink = @bare.RingConsoleSink::new()
  let rc = @bare.run_bare_suite([{ name: "uart_boot", run: () => true, }], sink)
  assert_eq(rc, 0)
  assert_true(sink.snapshot()[0].contains("ok 1 - uart_boot"))
}
