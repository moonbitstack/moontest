///|
/// Hardware UART register map supported by `MmioUartSink`.
#derive(Eq, @debug.Debug)
pub(all) enum UartKind {
  Ns16550a
  ArmPl011
}

///|
/// Default MMIO base address for the given QEMU `virt` UART peripheral.
pub fn UartKind::default_base(self : UartKind) -> UInt64 {
  match self {
    Ns16550a => 0x1000_0000UL
    ArmPl011 => 0x0900_0000UL
  }
}

///|
/// Bare-metal console sink writing UTF-8 bytes to an `@moonreg.MmioBus` UART register.
pub struct MmioUartSink {
  bus : &@moonreg.MmioBus
  base : UInt64
  kind : UartKind
  priv mut bytes_written : Int32
}

///|
/// Create a UART console sink bound to `bus` at `base` (defaults to QEMU `virt` address).
pub fn MmioUartSink::new(
  bus : &@moonreg.MmioBus,
  kind~ : UartKind = Ns16550a,
  base? : UInt64,
) -> MmioUartSink {
  { bus, base: base.unwrap_or(kind.default_base()), kind, bytes_written: 0, }
}

///|
/// Number of bytes written through the UART THR/DR register.
pub fn MmioUartSink::bytes_written(self : MmioUartSink) -> Int32 {
  self.bytes_written
}

///|
pub impl @moontest.Reporter for MmioUartSink with fn format_report(_self, cases) {
  let tap = @moontest.Tap14Reporter::new()
  @moontest.Reporter::format_report(tap, cases)
}

///|
pub impl ConsoleSink for MmioUartSink with fn write_line(self, line) {
  for ch in line {
    let code = ch.to_int().reinterpret_as_uint()
    self.bus.write_u32(self.base, code) catch {
      _ => ()
    }
    self.bytes_written = self.bytes_written + 1
  }
  self.bus.write_u32(self.base, 10U) catch {
    _ => ()
  }
  self.bytes_written = self.bytes_written + 1
}

///|
/// SiFive `test` finisher MMIO device used by QEMU `virt` to report pass/fail exit codes.
pub struct SifiveFinisher {
  bus : &@moonreg.MmioBus
  addr : UInt64
}

///|
/// Bind a SiFive finisher at `addr` (QEMU RISC-V `virt` default: `0x10_0000`).
pub fn SifiveFinisher::new(
  bus : &@moonreg.MmioBus,
  addr~ : UInt64 = 0x10_0000UL,
) -> SifiveFinisher {
  { bus, addr, }
}

///|
/// Emit `0x5555` for exit code `0`, or `(code << 16) | 0x3333` for failure.
pub fn SifiveFinisher::exit(self : SifiveFinisher, code : Int32) -> UInt32 {
  let word = if code == 0 {
    0x5555U
  } else {
    ((code.reinterpret_as_uint() & 0xFFFFU) << 16) | 0x3333U
  }
  self.bus.write_u32(self.addr, word) catch {
    _ => ()
  }
  word
}

///|
/// Semihosting trap call identifier for RISC-V (`ebreak`) and ARM64 (`HLT #0xF000`).
#derive(Eq, @debug.Debug)
pub(all) enum SemihostCall {
  SysWrite0
  SysExitExtended
}

///|
/// Numeric ABI opcode for a semihosting call.
pub fn SemihostCall::opcode(self : SemihostCall) -> UInt32 {
  match self {
    SysWrite0 => 0x04U
    SysExitExtended => 0x20U
  }
}

///|
/// Run bare cases over `MmioUartSink`, signal `SifiveFinisher`, and return exit code.
pub fn run_bare_qemu(
  cases : Array[BareCase],
  uart : MmioUartSink,
  finisher : SifiveFinisher,
) -> Int32 {
  let code = run_bare_suite(cases, uart)
  let _ = finisher.exit(code)
  code
}
