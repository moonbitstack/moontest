<p align="center">
  <img src="docs/assets/logo.svg" alt="moontest assay vessel verification seal" width="92" height="92">
</p>

<h1 align="center">moontest</h1>

<p align="center">
  <a href="https://moonbitstack.github.io/moontest/">Homepage</a> |
  <a href="https://moonbitstack.github.io/moontest/guide.html">Guide</a> |
  <a href="https://moonbitstack.github.io/moontest/api.html">API reference</a> |
  <a href="https://moonbitstack.github.io/moontest/showcase.html">Verification bench</a> |
  <a href="https://mooncakes.io/docs/#/moonbitstack/moontest/">mooncakes</a>
</p>

Unified MoonBit testing on one native layer: test contexts, typed fixture injection through `moondi`, soft and fatal assertions, algebraic normalizers, deterministic clocks and streams, property shrinking, four-dimensional differential arbitration, formal proof bridges, and a bare-metal harness. Use it from `moon.pkg` under `for "test"` so production builds stay free of test code.

## Quickstart

```mbt
let k_db : @moondi.Key[String] = @moondi.key("db")
let m = @moondi.di_module().provide(k_db, _s => "mem://ok")
let c = @moondi.Container::of([m])
let ctx = @moontest.TestCtx::new(name="quickstart", container=c)
let got = ctx.step("resolve", sub => sub[k_db])
@moontest.expect(got).to_eq("mem://ok")
ctx.close()
```

## Packages

| Package | Role |
|:--|:--|
| `moontest` | `TestCtx`, four-scope fixtures through `@moondi.Container`, `expect`/`require`/`expect_all`/`expect_poll`, `Normalizer`, `FakeClock`/`Spy`/`LeakGuard`/`StreamProbe`, `StepHook` and `.trace.json`, `Score`/`LtpEvent`, and TAP 14, JUnit, CTRF, JSONL, SARIF reporters |
| `moontest/prop` | `Gen` with `ChoiceStream` shrinking, `target` guided search, `StateMachineSpec`, algebraic laws, `for_each_fault_point`, and deterministic `SimClock` checks |
| `moontest/diff` | Four-dimensional `CompareTopology` (`OracleVsCandidates`, `QuorumVoting`, `PairwiseMatrix`, `Metamorphic`), `Subject`, `Cassette`, `RefModel`, `Scoreboard`, `DeviationRegistry`, and `CovGroup` |
| `moontest/prove` | Isolates `moonsmt`: `check_unsat`, `find_counterexample`, `parse_prove_json`, `check_compile_fail`, `check_mutation_gate`, and `bench_regression_ok` |
| `moontest/bare` | Zero-OS `BareCase` runner, `ConsoleSink`, and `RingConsoleSink` |
| `moontest/cmd/test` | Build-time `#test.*` annotation expansion through `moonast` |
| `moontest/laws` | `quorum_threshold`, `has_quorum`, and `shrink_step` laws accepted by `moon prove` |

## Examples

| Example | Topic |
|:--|:--|
| `src/examples/01_assertions` | Fluent `expect` and `require` assertions |
| `src/examples/02_fake_clock` | Deterministic `FakeClock` time control |
| `src/examples/03_fixtures` | Fixture scopes and teardown |
| `src/examples/04_normalizers` | `scrub_dynamic`, `float_tol`, `unordered_bag` |
| `src/examples/05_step_spy_di` | `TestCtx`, `Spy`, `@moondi.Container`, `Step`, LTP and JSONL reporters |
| `src/examples/06_prop_dst` | `Gen` shrinking, `StateMachineSpec`, `SimClock`, fault injection |
| `src/examples/07_diff_4d` | Four-dimensional `CompareTopology`, `DeviationRegistry`, `Cassette`, `RefModel`/`Scoreboard`/`CovGroup` |
| `src/examples/08_prove_and_bare` | `moonsmt` proof checks, `MutationGate`, and the `bare` console runner |
| `src/examples/09_numeric_and_faults` | `dd128_tol`, `exact_fraction_eq`, and `run_classified` with `@moonward.ErrorClass` |

The verification bench compiles the library to JavaScript for the browser demonstration; its glue lives in `src/examples/browser/`.

## Numeric normalizers and fault classification

`dd128_tol` compares JSON numbers with `moonnum` DD128 compensated arithmetic, `exact_fraction_eq` compares rational strings by exact value, and `@diff.DiffRunner::run_classified` attributes subject failures through `moonward` error classes:

```mbt
let norm = @moontest.dd128_tol(abs_tol=1.0e-12)
assert_true(norm.equivalent(Json::number(1.0000000000001), Json::number(1.0)))
assert_true(@moontest.exact_fraction_eq("2/4", "1/2"))
assert_eq(
  @diff.classify_subject_error(@moontest.AssertionFailed(msg="x", loc="t")),
  @moonward.Refused,
)
```

## Targets

`wasm`, `wasm-gc`, `js`, and `native` are all supported; the root package and the `prop`, `diff`, `bare`, and `cmd/test` packages do not link `moonsmt`.

## Conformance

CI verifies all targets on `ubuntu-26.04`, `macos-26`, and `windows-2025`, and runs a parallel `conformance` job covering `moon prove src/laws` formal invariants, four-target `moon test --target all`.
