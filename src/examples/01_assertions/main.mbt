///|
fn main {
  try {
    @moontest.expect(2 + 2).to_eq(4)
    @moontest.expect(true).to_be_true()
    println("moontest 01_assertions: ok")
  } catch {
    e => {
      ignore(e)
      println("moontest 01_assertions failed")
    }
  }
}
