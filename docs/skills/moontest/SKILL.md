---
name: moontest
description: "Unified MoonBit testing, fixture DI with moondi, Conjecture property shrinking, 4D differential testing, moonsmt formal proving, and bare-metal QEMU harness."
---

# moontest

```bash
moon add moonbitstack/moontest
```

Use `moonbitstack/moontest` in `for "test"` imports to keep production binaries free of test overhead. Integrates `@moondi` fixture scopes (`Case` / `Suite` / `Module` / `Session`), `FakeClock`, `Spy`, `Step` `.trace.json` / LTP events, `chain_normalizers` (`scrub_dynamic`, `float_tol`, `unordered_bag`), `prop` shrinking & DST, 4D `diff` (`OracleVsCandidates`, `QuorumVoting`, `PairwiseMatrix`, `Metamorphic`, `DeviationRegistry`, `RefModel`/`Scoreboard`/`CovGroup`), `prove` (`moonsmt` / `MutationGate`), `bare` (no-OS QEMU), and formal laws (`moon prove src/laws`).

## Fluent assertions & fixtures

```moonbit
test "moontest smoke" {
  @moontest.expect(1 + 1).to_eq(2)
  let clock = @moontest.FakeClock::new(start_ms=100L)
  clock.advance_ms(50L)
  @moontest.expect(clock.now_ms()).to_eq(150L)
}
```

## 4D Differential Testing & Fault Classification

```moonbit
test "moontest diff smoke" {
  let reg = @diff.DeviationRegistry::from_toml("")
  let runner = @diff.DiffRunner::new(@diff.QuorumVoting(min_quorum=2), deviations=reg)
  ignore(runner)
  assert_eq(
    @diff.classify_subject_error(@moontest.AssertionFailed(msg="x", loc="t")),
    @moonward.Refused,
  )
}
```

## Numeric Normalizers

`dd128_tol` and `exact_fraction_eq` compare high-precision `moonnum` decimals and rational strings:

```moonbit
test "moontest numeric normalizers" {
  let norm = @moontest.dd128_tol(abs_tol=1.0e-12)
  assert_true(norm.equivalent(Json::number(1.0000000000001), Json::number(1.0)))
  assert_true(@moontest.exact_fraction_eq("2/4", "1/2"))
}
```

## Formal testing invariants

`moonbitstack/moontest/laws` verifies `quorum_threshold`, `has_quorum`, and `shrink_step` monotonicity with `moon prove src/laws`.
