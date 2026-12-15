# moontest

Unified MoonBit testing, fixture DI (`moondi`), property shrinking (`moontest/prop`), 4D differential testing & reference models (`moontest/diff`), formal proving (`moontest/prove`), and bare-metal/QEMU harness (`moontest/bare`).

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

## Subpackages

| Package | Role |
|:--|:--|
| `moontest` | `TestCtx`, 4-scope fixtures + `@moondi.Container`, `expect`/`require`/`expect_all`/`expect_poll`, `Normalizer`, `FakeClock`/`Spy`/`LeakGuard`, `StepHook`/`.trace.json`, `Score`/`LtpEvent`/Reporters |
| `moontest/prop` | `ChoiceStream` integrated shrinking, `target` guided search, `StateMachineSpec`, algebraic laws, `for_each_fault_point`, `SimClock` |
| `moontest/diff` | 4D `CompareTopology` (`OracleVsCandidates`/`QuorumVoting`/`PairwiseMatrix`/`Metamorphic`), `Subject`/`Cassette`/`RefModel`, `DeviationRegistry`, `Scoreboard`/`CovGroup` |
| `moontest/prove` | Isolates `moonsmt`: `check_unsat`, `find_counterexample`, `moon prove --output-json` parser, `compile_fail`, `MutationGate`, `bench_regression_ok` |
| `moontest/bare` | Zero-OS / QEMU `BareCase` runner & `ConsoleSink` |
| `moontest/cmd/test` | Native `moonast` `#test.*` annotation codegen |

## Examples

| Example | Topic |
|:--|:--|
| `src/examples/01_assertions` | Fluent `expect` / `require` assertions |
| `src/examples/02_fake_clock` | Deterministic `FakeClock` time control |
| `src/examples/03_fixtures` | Fixture scopes and teardown |
| `src/examples/04_normalizers` | `scrub_dynamic`, `float_tol`, `unordered_bag` |
| `src/examples/05_step_spy_di` | `TestCtx`, `Spy`, `@moondi.Container`, `Step`, LTP & JSONL reporter |
| `src/examples/06_prop_dst` | `Gen` shrinking, `StateMachineSpec`, `SimClock` DST, fault injection |
| `src/examples/07_diff_4d` | 4D `CompareTopology`, `DeviationRegistry`, `Cassette`, `RefModel`/`Scoreboard`/`CovGroup` |
| `src/examples/08_prove_and_bare` | `moonsmt` `prove` checks, `MutationGate`, and `bare` QEMU console runner |
| `src/examples/09_numeric_and_faults` | `dd128_tol`, `exact_fraction_eq`, and `run_classified` with `@moonward.ErrorClass` |

## Conformance

All non-`prove` packages (`moontest`, `prop`, `diff`, `bare`, `cmd/test`) have zero `moonsmt` dependency. Cross-target checks (`wasm`, `wasm-gc`, `js`, `native`), all 9 runnable examples, and doc snippets are verified in CI.

## Numeric normalizers & fault classification

`dd128_tol` compares JSON numbers with `moonnum` DD128 tolerance, `exact_fraction_eq` checks exact rational string equality, and `@diff.DiffRunner::run_classified` classifies subject errors via `@moonward.ErrorClass`:

```mbt
let norm = @moontest.dd128_tol(abs_tol=1.0e-12)
assert_true(norm.equivalent(Json::number(1.0000000000001), Json::number(1.0)))
assert_true(@moontest.exact_fraction_eq("2/4", "1/2"))
assert_eq(
  @diff.classify_subject_error(@moontest.AssertionFailed(msg="x", loc="t")),
  @moonward.Refused,
)
```
