///|
test "TestCtx subscript resolves @moondi.Key[T], step/defer/clue, and trace" {
  let k_db : @moondi.Key[String] = @moondi.key("db")
  let m = @moondi.di_module().provide(k_db, _s => "mem://sqlite")
  let c = @moondi.Container::of([m])
  let ctx = @moontest.TestCtx::new(name="db-case", container=c)
  let log : Array[String] = []
  ctx.defer_(_err => log.push("closed"))
  let got = ctx.step("read-db", sub => {
    sub.clue("using in-memory sqlite")
    sub[k_db]
  })
  @moontest.expect(got).to_eq("mem://sqlite")
  ctx.close()
  assert_eq(log, ["closed"])
  assert_true(ctx.trace_json().contains("read-db"))
}

///|
test "expect_all, normalizers, FakeClock, Spy, LeakGuard, and Reporters" {
  @moontest.expect_all([
    () => @moontest.expect(1 + 1).to_eq(2),
    () => @moontest.require(true).to_be_true(),
  ])
  let norm = @moontest.scrub_dynamic()
  let j1 = Json::object({
    "id": Json::string("123e4567-e89b-12d3-a456-426614174000"),
  })
  let j2 = Json::object({
    "id": Json::string("99999999-e89b-12d3-a456-426614174000"),
  })
  assert_true(norm.equivalent(j1, j2))
  let ft = @moontest.float_tol(abs_tol=0.01)
  assert_true(ft.equivalent(Json::number(1.0), Json::number(1.005)))
  let spy : @moontest.Spy[String, Int32] = @moontest.Spy::new(s => s.length())
  assert_eq(spy.invoke("abc"), 3)
  assert_eq(spy.call_count(), 1)
  let guard_ = @moontest.LeakGuard::new()
  guard_.acquire("sock")
  guard_.release("sock")
  guard_.assert_clean()
  let clk = @moontest.FakeClock::new(start_ms=100L)
  clk.advance_ms(50L)
  assert_eq(clk.now_ms(), 150L)
  let tap = @moontest.Reporter::format_report(@moontest.Tap14Reporter::new(), [
    { id: "c1", passed: true, duration_ms: 1.0, message: "", repro_cmd: "", },
  ])
  assert_true(tap.contains("TAP version 14"))
}

///|
async test "expect_poll and FakeClock" {
  let clk = @moontest.FakeClock::new(start_ms=0L)
  let mut ticks = 0
  @moontest.expect_poll(
    () => {
      ticks = ticks + 1
      ticks
    },
    3,
    timeout_ms=100,
    interval_ms=10,
    clock=clk,
  )
  assert_eq(clk.now_ms(), 20L)
}

///|
test "moonnum DD128 tolerance normalizer and exact_fraction_eq" {
  let norm = @moontest.dd128_tol(abs_tol=1.0e-12)
  assert_true(
    norm.equivalent(
      Json::array([Json::number(1.0000000000001)]),
      Json::array([Json::number(1.0)]),
    ),
  )
  assert_false(norm.equivalent(Json::number(1.0), Json::number(1.001)))
  assert_true(@moontest.exact_fraction_eq("2/4", "1/2"))
  assert_false(@moontest.exact_fraction_eq("1/3", "1/2"))
  assert_false(@moontest.exact_fraction_eq("bad", "1/2"))
}
