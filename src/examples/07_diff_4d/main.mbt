///|
priv struct ConstEngine {
  id : String
  out : Json
  caps : Array[String]
}

///|
impl @diff.Subject for ConstEngine with fn name(self) {
  self.id
}

///|
impl @diff.Subject for ConstEngine with fn capabilities(self) {
  self.caps
}

///|
impl @diff.Subject for ConstEngine with fn invoke(self, _input) {
  self.out
}

///|
priv struct AddRefModel {
  id : String
}

///|
impl @diff.Subject for AddRefModel with fn name(self) {
  self.id
}

///|
impl @diff.Subject for AddRefModel with fn invoke(self, input) {
  @diff.RefModel::step_model(self, input)
}

///|
impl @diff.RefModel for AddRefModel with fn step_model(_self, input) {
  match input {
    Number(n, ..) => Json::number(n + 1.0)
    _ => Json::number(1.0)
  }
}

///|
fn main {
  try {
    let reg = @diff.DeviationRegistry::from_toml(
      (
        #|[[deviations]]
        #|id = "DEV-LEGACY"
        #|subject = "legacy"
        #|reason = "known legacy off-by-one"
        #|resolved = false
      ),
    )
    // 1. N=4 QuorumVoting with known deviation waived
    let q_runner = @diff.DiffRunner::new(
      @diff.QuorumVoting(min_quorum=2),
      deviations=reg,
    )
    let q_res = q_runner.run(
      [
        { id: "v1", out: Json::number(10.0), caps: ["core"], },
        { id: "v2", out: Json::number(10.0), caps: ["core"], },
        { id: "v3", out: Json::number(10.0), caps: ["core"], },
        { id: "legacy", out: Json::number(9.0), caps: ["core"], },
      ],
      Json::null(),
    )
    // 2. PairwiseMatrix + OracleVsCandidates + Metamorphic
    let o_res = @diff.DiffRunner::new(@diff.OracleVsCandidates(oracle="v1")).run(
      [
        { id: "v1", out: Json::number(10.0), caps: ["core"], },
        { id: "v2", out: Json::number(10.0), caps: ["core"], },
      ],
      Json::null(),
    )
    let p_res = @diff.DiffRunner::new(
      @diff.PairwiseMatrix(capability_tags={ "v1": ["core"], "v2": ["core"] }),
    ).run(
      [
        { id: "v1", out: Json::number(10.0), caps: ["core"], },
        { id: "v2", out: Json::number(10.0), caps: ["core"], },
      ],
      Json::null(),
    )
    let m_res = @diff.DiffRunner::new(
      @diff.Metamorphic(relations=["index-vs-scan"]),
    ).run(
      [
        { id: "scan", out: Json::number(10.0), caps: [], },
        { id: "index", out: Json::number(10.0), caps: [], },
      ],
      Json::null(),
    )
    // 3. Cassette record/replay + pytoffee RefModel / Scoreboard / CovGroup
    let cas = @diff.Cassette::new("add_tape", mode=@diff.CassetteMode::Replay)
    cas.record("5", Json::number(6.0))
    let cas_out = @diff.Subject::invoke(cas, Json::number(5.0))
    let sb = @diff.Scoreboard::new({ id: "ref", })
    let tx_ok = sb.check_tx(Json::number(5.0), cas_out)
    let cov = @diff.CovGroup::new("ops")
    cov.sample("add")
    let cov_ratio = cov.hit_ratio(["add", "sub"])
    println(
      "moontest 07_diff_4d: quorum=\{q_res.passed} waived=\{q_res.waived.length()} oracle=\{o_res.passed} pair=\{p_res.passed} meta=\{m_res.passed} sb=\{tx_ok} cov=\{cov_ratio}",
    )
  } catch {
    e => println("moontest 07_diff_4d failed: \{e}")
  }
}
