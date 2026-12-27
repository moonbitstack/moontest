///|
test "Gen combinators, shortlex shrink, and SeedCorpus" {
  assert_true(@prop.is_shortlex_smaller([1, 2], [1, 2, 3]))
  assert_true(@prop.is_shortlex_smaller([1, 1], [1, 2]))
  assert_false(@prop.is_shortlex_smaller([1, 2, 3], [1, 2]))
  let g = @prop.Gen::int_range(0, 100).map(x => x * 2).filter(x => x % 4 == 0)
  let corpus = @prop.SeedCorpus::new()
  let rep = @prop.check_prop(g, x => x < 40, runs=200, seed=42UL, corpus~)
  assert_false(rep.passed)
  assert_true(corpus.entries().length() == 1)
  let s_rep = @prop.check_prop(@prop.Gen::string(max_len=8), s => {
    s.length() <= 8
  })
  assert_true(s_rep.passed)
}

///|
test "RuleSuite typed state machine shrinks failing command sequence" {
  let suite = @prop.RuleSuite::new([
    {
      name: "inc",
      precondition: _ => true,
      apply_model: (m : Ref[Int32], _) => m.val = m.val + 1,
      apply_sut: (s : Ref[Int32], _) => s.val = s.val + 1,
      check_post: (m, s) => m.val == s.val,
    },
    {
      name: "bug_at_3",
      precondition: m => m.val >= 2,
      apply_model: (m, _) => m.val = m.val + 1,
      apply_sut: (s, _) => s.val = s.val + 2,
      check_post: (m, s) => m.val == s.val,
    },
  ])
  let rep = suite.run(
    () => Ref(0),
    () => Ref(0),
    runs=100,
    max_steps=16,
    seed=7UL,
  )
  assert_false(rep.passed)
  assert_true(rep.failing_steps.length() > 0)
}

///|
test "DST SimScheduler, SimNet partitions, and SimFs crash/tear" {
  let s1 = @prop.SimScheduler::new(seed=99UL)
  let s2 = @prop.SimScheduler::new(seed=99UL)
  s1.schedule("b", 5L, () => ())
  s1.schedule("a", 2L, () => ())
  s2.schedule("b", 5L, () => ())
  s2.schedule("a", 2L, () => ())
  assert_true(s1.run_until_idle())
  assert_true(s2.run_until_idle())
  assert_eq(s1.event_trace(), s2.event_trace())

  let net = @prop.SimNet::new(seed=11UL, drop_pct=0, max_jitter=0L)
  net.partition("n1", "n2")
  assert_false(net.send("n1", "n2", "ping", 0L))
  net.heal("n1", "n2")
  assert_true(net.send("n1", "n2", "ping", 0L))
  assert_eq(net.deliver_ready(0L).length(), 1)

  let fs = @prop.SimFs::new()
  assert_true(fs.write("a.txt", "hello") is Ok(_))
  fs.fsync("a.txt")
  assert_true(fs.write("b.txt", "dirty") is Ok(_))
  fs.crash_power_loss()
  assert_eq(fs.read("a.txt"), Some("hello"))
  assert_eq(fs.read("b.txt"), None)
  assert_true(fs.write("c.txt", "abcdef") is Ok(_))
  fs.tear_write("c.txt", 3)
  assert_eq(fs.read("c.txt"), Some("abc"))
}

///|
test "Porcupine check_linearizable accepts valid and rejects stale read" {
  let spec : @prop.SequentialSpec[Int32, (String, Int32), Int32] = {
    init: () => 0,
    step: (st, inp, out) => {
      match inp.0 {
        "write" => (out == 0, inp.1)
        _ => (out == st, st)
      }
    },
    state_key: st => st.to_string(),
  }
  let valid_ops : Array[@prop.HistoryOp[(String, Int32), Int32]] = [
    {
      call_tick: 0L,
      return_tick: 5L,
      client: 1,
      input: ("write", 42),
      output: 0,
    },
    {
      call_tick: 6L,
      return_tick: 10L,
      client: 2,
      input: ("read", 0),
      output: 42,
    },
  ]
  assert_eq(@prop.check_linearizable(spec, valid_ops), @prop.Linearizable)

  let stale_ops : Array[@prop.HistoryOp[(String, Int32), Int32]] = [
    {
      call_tick: 0L,
      return_tick: 2L,
      client: 1,
      input: ("write", 42),
      output: 0,
    },
    {
      call_tick: 3L,
      return_tick: 6L,
      client: 2,
      input: ("read", 0),
      output: 0,
    },
  ]
  assert_true(@prop.check_linearizable(spec, stale_ops) is @prop.Violation(..))
}
