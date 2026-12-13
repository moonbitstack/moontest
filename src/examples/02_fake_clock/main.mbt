///|
fn main {
  let clock = @moontest.FakeClock::new(start_ms=1000L)
  clock.advance_ms(250L)
  println("moontest 02_fake_clock: now=\{clock.now_ms()}")
}
