///|
fn main {
  try {
    let unsat = @prove.check_unsat(
      "(set-logic QF_LIA)(declare-const x Int)(assert (> x 5))(assert (< x 5))(check-sat)",
    )
    let cex = @prove.find_counterexample(
      "(set-logic QF_LIA)(declare-const x Int)(assert (> x 0))(check-sat)",
    )
    let mut_ok = @prove.check_mutation_gate(9, 10, min_ratio=0.8)
    let bench_ok = @prove.bench_regression_ok(
      100.0,
      105.0,
      max_regression_ratio=1.15,
    )
    let sink = @bare.RingConsoleSink::new()
    let fails = @bare.run_bare_suite(
      [
        { name: "mmio-read", run: () => true, },
        { name: "irq-ack", run: () => true, },
      ],
      sink,
    )
    println(
      "moontest 08_prove_and_bare: unsat=\{unsat} cex=\{cex} mut=\{mut_ok} bench=\{bench_ok} bare_fails=\{fails} lines=\{sink.snapshot().length()}",
    )
  } catch {
    e => println("moontest 08_prove_and_bare failed: \{e}")
  }
}
