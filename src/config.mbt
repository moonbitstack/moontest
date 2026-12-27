///|
/// Snapshot comparison and update policy.
#derive(Eq, @debug.Debug, ToJson, FromJson)
pub(all) enum SnapshotMode {
  Check
  Update
  Review
}

///|
/// Three-layer test runtime configuration merged via `@moonknob.Merge`.
#derive(Eq, @debug.Debug)
pub(all) struct TestConfig {
  seed : UInt64
  prop_runs : Int32
  max_shrink_steps : Int32
  timeout_ms : Int32
  snapshot_mode : SnapshotMode
  fail_fast : Bool
  shard_idx : Int32
  shard_total : Int32
  min_mutation_ratio : Double
}

///|
/// Baseline preset defaults for `TestConfig`.
pub fn TestConfig::preset() -> TestConfig {
  {
    seed: 0x5EED_2026UL,
    prop_runs: 100,
    max_shrink_steps: 200,
    timeout_ms: 30_000,
    snapshot_mode: Check,
    fail_fast: false,
    shard_idx: 0,
    shard_total: 1,
    min_mutation_ratio: 0.8,
  }
}

///|
/// Construct a `TestConfig` overriding individual fields from the preset.
pub fn TestConfig::new(
  seed~ : UInt64 = 0x5EED_2026UL,
  prop_runs~ : Int32 = 100,
  max_shrink_steps~ : Int32 = 200,
  timeout_ms~ : Int32 = 30_000,
  snapshot_mode~ : SnapshotMode = Check,
  fail_fast~ : Bool = false,
  shard_idx~ : Int32 = 0,
  shard_total~ : Int32 = 1,
  min_mutation_ratio~ : Double = 0.8,
) -> TestConfig {
  {
    seed,
    prop_runs,
    max_shrink_steps,
    timeout_ms,
    snapshot_mode,
    fail_fast,
    shard_idx,
    shard_total,
    min_mutation_ratio,
  }
}

///|
/// Resolve `Preset < TestConfig < Flat` layers using `@moonknob.Merge`.
#callsite(autofill(loc))
pub fn TestConfig::resolve(
  base? : TestConfig,
  seed? : UInt64,
  prop_runs? : Int32,
  max_shrink_steps? : Int32,
  timeout_ms? : Int32,
  snapshot_mode? : SnapshotMode,
  fail_fast? : Bool,
  shard_idx? : Int32,
  shard_total? : Int32,
  min_mutation_ratio? : Double,
  wins? : @moonknob.Wins,
  clash? : @moonknob.OnClash[TestConfig],
  loc~ : SourceLoc,
) -> TestConfig {
  let preset = TestConfig::preset()
  let policy = wins.unwrap_or(@moonknob.Extra)
  let merge = @moonknob.Merge::new(policy)
  let cfg = base.unwrap_or(preset)
  let layered : TestConfig = {
    seed: merge.pick("seed", preset.seed, Some(cfg.seed)),
    prop_runs: merge.pick("prop_runs", preset.prop_runs, Some(cfg.prop_runs)),
    max_shrink_steps: merge.pick(
      "max_shrink_steps",
      preset.max_shrink_steps,
      Some(cfg.max_shrink_steps),
    ),
    timeout_ms: merge.pick(
      "timeout_ms",
      preset.timeout_ms,
      Some(cfg.timeout_ms),
    ),
    snapshot_mode: merge.pick(
      "snapshot_mode",
      preset.snapshot_mode,
      Some(cfg.snapshot_mode),
    ),
    fail_fast: merge.pick("fail_fast", preset.fail_fast, Some(cfg.fail_fast)),
    shard_idx: merge.pick("shard_idx", preset.shard_idx, Some(cfg.shard_idx)),
    shard_total: merge.pick(
      "shard_total",
      preset.shard_total,
      Some(cfg.shard_total),
    ),
    min_mutation_ratio: merge.pick(
      "min_mutation_ratio",
      preset.min_mutation_ratio,
      Some(cfg.min_mutation_ratio),
    ),
  }
  let merged : TestConfig = {
    seed: merge.pick("seed", layered.seed, seed),
    prop_runs: merge.pick("prop_runs", layered.prop_runs, prop_runs),
    max_shrink_steps: merge.pick(
      "max_shrink_steps",
      layered.max_shrink_steps,
      max_shrink_steps,
    ),
    timeout_ms: merge.pick("timeout_ms", layered.timeout_ms, timeout_ms),
    snapshot_mode: merge.pick(
      "snapshot_mode",
      layered.snapshot_mode,
      snapshot_mode,
    ),
    fail_fast: merge.pick("fail_fast", layered.fail_fast, fail_fast),
    shard_idx: merge.pick("shard_idx", layered.shard_idx, shard_idx),
    shard_total: merge.pick("shard_total", layered.shard_total, shard_total),
    min_mutation_ratio: merge.pick(
      "min_mutation_ratio",
      layered.min_mutation_ratio,
      min_mutation_ratio,
    ),
  }
  match clash {
    Some(handler) => merge.settle(handler, cfg, merged, "TestConfig", loc~)
    None => merged
  }
}

///|
/// Build a traced provenance table explaining which layer supplied each field.
#callsite(autofill(loc))
pub fn TestConfig::resolve_with_provenance(
  base? : TestConfig,
  seed? : UInt64,
  prop_runs? : Int32,
  timeout_ms? : Int32,
  wins? : @moonknob.Wins,
  loc~ : SourceLoc,
) -> (TestConfig, @moonknob.Provenance) {
  let preset = TestConfig::preset()
  let policy = wins.unwrap_or(@moonknob.Extra)
  let merge = @moonknob.Merge::new(policy)
  let prov = @moonknob.Provenance::new()
  let cfg = base.unwrap_or(preset)
  let rec_orig = @moonknob.Origin::Record("TestConfig")
  let l_seed = merge.pick_traced(
    prov,
    "seed",
    preset.seed,
    @moonknob.Preset,
    Some(cfg.seed),
    rec_orig,
  )
  let l_runs = merge.pick_traced(
    prov,
    "prop_runs",
    preset.prop_runs,
    @moonknob.Preset,
    Some(cfg.prop_runs),
    rec_orig,
  )
  let l_timeout = merge.pick_traced(
    prov,
    "timeout_ms",
    preset.timeout_ms,
    @moonknob.Preset,
    Some(cfg.timeout_ms),
    rec_orig,
  )
  let final_seed = merge.pick_traced(
    prov,
    "seed",
    l_seed,
    rec_orig,
    seed,
    @moonknob.Origin::here_flat("seed", loc~),
  )
  let final_runs = merge.pick_traced(
    prov,
    "prop_runs",
    l_runs,
    rec_orig,
    prop_runs,
    @moonknob.Origin::here_flat("prop_runs", loc~),
  )
  let final_timeout = merge.pick_traced(
    prov,
    "timeout_ms",
    l_timeout,
    rec_orig,
    timeout_ms,
    @moonknob.Origin::here_flat("timeout_ms", loc~),
  )
  (
    {
      ..cfg,
      seed: final_seed,
      prop_runs: final_runs,
      timeout_ms: final_timeout,
    },
    prov,
  )
}
