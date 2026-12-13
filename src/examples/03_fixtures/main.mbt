///|
fn main {
  let db = @moontest.fixture("db", scope=Suite, () => "sqlite://:memory:")
  try {
    let url = (db.setup)()
    (db.teardown)(url, None)
    println("moontest 03_fixtures: \{url}")
  } catch {
    e => {
      ignore(e)
      println("moontest 03_fixtures failed")
    }
  }
}
