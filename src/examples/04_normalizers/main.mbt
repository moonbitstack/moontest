///|
fn main {
  let norm = @moontest.chain_normalizers([
    @moontest.scrub_dynamic(uuids=true, timestamps=true),
    @moontest.float_tol(abs_tol=1.0e-6),
  ])
  ignore(norm)
  println("moontest 04_normalizers: chain ready")
}
