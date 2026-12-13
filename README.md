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

## Conformance

All non-`prove` packages (`moontest`, `prop`, `diff`, `bare`, `cmd/test`) have zero `moonsmt` dependency. Cross-target checks (`wasm`, `wasm-gc`, `js`, `native`) and doc snippets are verified in CI.
