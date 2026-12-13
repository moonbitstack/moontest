---
name: moontest
description: "Unified MoonBit testing, fixture DI with moondi, Conjecture property shrinking, 4D differential testing, moonsmt formal proving, and bare-metal QEMU harness."
---

# moontest

```bash
moon add moonbitstack/moontest
```

Use `moonbitstack/moontest` in `for "test"` imports to keep production binaries free of test overhead.

```mbt
let ctx = @moontest.TestCtx::new(name="smoke")
@moontest.expect(1 + 1).to_eq(2)
ctx.close()
```
