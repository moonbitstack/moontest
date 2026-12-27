///|
test "MmioUartSink and SifiveFinisher on SimBus" {
  let bus = @moonreg.SimBus::new(0x0UL, 0x2000_0000UL)
  let uart = MmioUartSink::new(bus, kind=Ns16550a)
  let fin = SifiveFinisher::new(bus)
  let code = run_bare_qemu([{ name: "boot_ok", run: () => true, }], uart, fin)
  assert_eq(code, 0)
  assert_true(uart.bytes_written() > 0)
  assert_eq(fin.exit(0), 0x5555U)
  assert_eq(fin.exit(1), 0x13333U)
  assert_eq(SemihostCall::SysWrite0.opcode(), 0x04U)
  assert_eq(SemihostCall::SysExitExtended.opcode(), 0x20U)
}
