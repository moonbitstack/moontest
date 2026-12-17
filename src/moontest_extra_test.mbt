///|
test "matchers, assertions, and expect_all collect failures" {
  let even = @moontest.matcher("even", x => x % 2 == 0)
  let small = @moontest.matcher("small", x => x < 10)
  assert_true(even.matches(4))
  assert_true(even.and_(small).matches(4))
  assert_false(even.and_(small).matches(12))
  assert_true(even.not_().matches(3))
  @moontest.expect(6).to_match(even.and_(small))
  @moontest.expect(4).to_satisfy(x => x * x == 16, desc="square")
  @moontest.expect(1).to_ne(2)
  @moontest.expect(false).to_be_false()
  let mut combined = false
  @moontest.expect_all([
    () => @moontest.expect(1).to_eq(2, clue="first"),
    () => @moontest.expect(true).to_be_true(),
    () => @moontest.expect(3).to_eq(4, clue="third"),
  ]) catch {
    e =>
      match e {
        @moontest.AssertionFailed(msg~, ..) =>
          combined = msg.contains("2 failure")
        _ => ()
      }
  }
  assert_true(combined)
  let mut fatal = false
  @moontest.require(1).to_eq(2) catch {
    e =>
      match e {
        @moontest.PreconditionFailed(..) => fatal = true
        _ => ()
      }
  }
  assert_true(fatal)
  let mut direct = false
  @moontest.expect_eq(1, 1) catch {
    _ => direct = true
  }
  assert_false(direct)
}

///|
test "TestSpec marks, tags, glob patterns, and shards" {
  let spec = @moontest.test_spec("db/reads")
    .with_tag("db")
    .with_timeout(500)
    .with_retry(2)
    .quarantine("flaky network")
    .xfail("known bug")
  assert_eq(spec.tags, ["db"])
  assert_eq(spec.timeout_ms, 500)
  assert_eq(spec.retries, 2)
  assert_true(spec.marks.contains(@moontest.Mark::Tag("db")))
  assert_true(
    spec.marks.contains(@moontest.Mark::Quarantine(reason="flaky network")),
  )
  assert_true(spec.marks.contains(@moontest.Mark::XFail(reason="known bug")))
  assert_true(spec.matches(pattern="db/*"))
  assert_false(spec.matches(pattern="net/*"))
  let mut hits = 0
  for idx = 0; idx < 4; idx = idx + 1 {
    if spec.matches(pattern="db/*", shard_idx=idx, shard_total=4) {
      hits = hits + 1
    }
  }
  assert_eq(hits, 1)
  let plain = @moontest.test_spec("plain")
  assert_true(plain.matches())
}

///|
test "normalizers compose, sort bags, and honour numeric tolerances" {
  let bag = @moontest.unordered_bag()
  let arranged = bag.normalize_json(
    Json::array([Json::number(3), Json::number(1), Json::number(2)]),
  )
  assert_eq(@moonjson.dumps(arranged), "[1,2,3]")
  let chain = @moontest.chain_normalizers([bag, @moontest.scrub_dynamic()])
  let a = Json::array([
    Json::string("C:\\tmp\\run"),
    Json::string("123e4567-e89b-12d3-a456-426614174000"),
  ])
  let b = Json::array([
    Json::string("00000000-e89b-12d3-a456-426614174000"),
    Json::string("C:/tmp/run"),
  ])
  assert_true(chain.equivalent(a, b))
  let rel = @moontest.float_tol(rel_tol=0.01)
  assert_true(rel.equivalent(Json::number(100.0), Json::number(100.5)))
  assert_false(rel.equivalent(Json::number(100.0), Json::number(102.5)))
  let ulp = @moontest.float_tol(ulp=2L)
  assert_true(ulp.equivalent(Json::number(1.0), Json::number(1.0)))
  assert_false(ulp.equivalent(Json::number(0.0), Json::number(1.0)))
  let nan = 0x7FF8000000000001L.reinterpret_as_double()
  let nan_default = @moontest.float_tol(abs_tol=0.0)
  let nan_strict = @moontest.float_tol(abs_tol=0.0, nan_eq=false)
  assert_true(nan_default.equivalent(Json::number(nan), Json::number(nan)))
  assert_false(nan_strict.equivalent(Json::number(nan), Json::number(nan)))
  let dd = @moontest.dd128_tol(abs_tol=0.0, rel_tol=0.001)
  assert_true(
    dd.equivalent(
      Json::object({ "v": Json::number(10.0) }),
      Json::object({ "v": Json::number(10.005) }),
    ),
  )
  assert_false(dd.equivalent(Json::number(10.0), Json::number(11.0)))
  assert_true(@moontest.exact_fraction_eq("3/9", "1/3"))
  assert_false(@moontest.exact_fraction_eq("1/3", "1/4"))
}

///|
test "reporters render JUnit, CTRF, JSONL, and SARIF payloads" {
  let cases : Array[@moontest.CaseReport] = [
    {
      id: "ok_case",
      passed: true,
      duration_ms: 2.0,
      message: "",
      repro_cmd: "moon test ok",
    },
    {
      id: "bad_case",
      passed: false,
      duration_ms: 5.0,
      message: "boom",
      repro_cmd: "moon test bad",
    },
  ]
  let junit = @moontest.Reporter::format_report(
    @moontest.JunitXmlReporter::new(),
    cases,
  )
  assert_true(junit.contains("tests=\"2\""))
  assert_true(junit.contains("failures=\"1\""))
  assert_true(junit.contains("bad_case"))
  let ctrf = @moontest.Reporter::format_report(
    @moontest.CtrfReporter::new(),
    cases,
  )
  assert_true(ctrf.contains("\"passed\""))
  assert_true(ctrf.contains("bad_case"))
  let jsonl = @moontest.Reporter::format_report(
    @moontest.JsonlDiagReporter::new(),
    cases,
  )
  assert_eq(jsonl.split("\n").count(), 2)
  let sarif = @moontest.Reporter::format_report(
    @moontest.SarifReporter::new(),
    cases,
  )
  assert_true(sarif.contains("2.1.0"))
  assert_true(sarif.contains("bad_case"))
  assert_false(sarif.contains("ok_case"))
}

///|
test "streams, spies, leak guards, and clocks keep their invariants" {
  let probe : @moontest.StreamProbe[Int32] = @moontest.StreamProbe::new()
  probe.push(1)
  probe.push(2)
  probe.complete()
  assert_eq(probe.await_item(), 1)
  assert_eq(probe.await_item(), 2)
  probe.expect_complete()
  let mut exhausted = false
  ignore(probe.await_item()) catch {
    e =>
      match e {
        @moontest.AssertionFailed(..) => exhausted = true
        _ => ()
      }
  }
  assert_true(exhausted)
  let spy : @moontest.Spy[String, Int32] = @moontest.Spy::new(s => s.length())
  assert_eq(spy.invoke("ab"), 2)
  assert_eq(spy.invoke("abcd"), 4)
  assert_eq(spy.calls(), ["ab", "abcd"])
  spy.reset()
  assert_eq(spy.call_count(), 0)
  let guard_ = @moontest.LeakGuard::new()
  guard_.acquire("fd")
  guard_.acquire("fd")
  guard_.release("fd")
  let mut leaked = false
  guard_.assert_clean() catch {
    e =>
      match e {
        @moontest.AssertionFailed(..) => leaked = true
        _ => ()
      }
  }
  assert_true(leaked)
  guard_.release("fd")
  guard_.assert_clean()
  let clock = @moontest.FakeClock::new(start_ms=10L)
  clock.advance_ms(-5L)
  assert_eq(clock.now_ms(), 10L)
  clock.advance_ms(5L)
  assert_eq(clock.now_ms(), 15L)
}

///|
test "TestCtx cleanups, clues, logs, child contexts, and trace spans" {
  let ctx = @moontest.TestCtx::new(name="parent")
  let order : Array[String] = []
  ctx.defer_(_ => order.push("first"))
  ctx.defer_(_ => order.push("second"))
  ctx.clue("outer clue")
  ctx.capture_log("line-1")
  ctx.sub_test("child", child => {
    child.clue("child clue")
    let value = child.step("inner", sub => {
      sub.capture_log("line-2")
      7
    })
    assert_eq(value, 7)
    assert_eq(child.clues(), ["child clue"])
    assert_eq(child.logs(), ["line-2"])
    assert_true(child.trace_json().contains("inner"))
  })
  let outer_value = ctx.step("outer", _sub => 9)
  assert_eq(outer_value, 9)
  ctx.close()
  assert_eq(order, ["second", "first"])
  assert_eq(ctx.clues(), ["outer clue"])
  assert_eq(ctx.logs(), ["line-1"])
  let trace = ctx.trace_json()
  assert_true(trace.contains("outer"))
}

///|
test "trace recorder serialises spans with clues" {
  let rec = @moontest.TraceRecorder::new()
  rec.record("cargo", ["root", "load"], 0L, 3L, false, "checksum mismatch")
  assert_eq(rec.spans().length(), 1)
  let json = rec.to_json_string()
  assert_true(json.contains("\"name\""))
  assert_true(json.contains("checksum mismatch"))
}
