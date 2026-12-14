///|
fn main {
  let db_key : @moondi.Key[String] = @moondi.key("db")
  let mod_ = @moondi.di_module().provide(
    db_key,
    _ => "sqlite://:memory:",
    lifetime=Singleton,
  )
  try {
    let container = @moondi.Container::of([mod_])
    let ctx = @moontest.TestCtx::new(name="step_spy_di", container~)
    let spy : @moontest.Spy[Int32, Int32] = @moontest.Spy::new(n => n * 2)
    let url = ctx.step("resolve-db", sub => sub[db_key])
    let doubled = ctx.step("invoke-spy", _ => spy.invoke(21))
    @moontest.expect(url).to_eq("sqlite://:memory:")
    @moontest.expect(doubled).to_eq(42)
    @moontest.expect(spy.call_count()).to_eq(1)
    let events = ctx.ltp_events()
    let trace = ctx.trace_json()
    let rep = @moontest.JsonlDiagReporter::new()
    let report = @moontest.Reporter::format_report(rep, [
      {
        id: "step_spy_di",
        passed: true,
        duration_ms: 1.2,
        message: "ok",
        repro_cmd: "moon test",
      },
    ])
    ctx.close()
    let has_id = report.contains("step_spy_di")
    println(
      "moontest 05_step_spy_di: ltp_events=\{events.length()} trace_len=\{trace.length()} report_ok=\{has_id}",
    )
  } catch {
    e => println("moontest 05_step_spy_di failed: \{e}")
  }
}
