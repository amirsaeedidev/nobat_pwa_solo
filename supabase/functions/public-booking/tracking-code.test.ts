import { createTrackingCode, formatTrackingCode } from "./tracking-code.ts";

Deno.test("tracking code is a six-character numeric string", () => {
  for (let index = 0; index < 500; index += 1) {
    const code = createTrackingCode();
    if (!/^\d{6}$/.test(code)) throw new Error(`invalid code: ${code}`);
  }
});

Deno.test("tracking code formatter preserves leading zeroes", () => {
  if (formatTrackingCode(42) !== "000042") {
    throw new Error("leading zeroes were not preserved");
  }
});

Deno.test("tracking code formatter rejects out-of-range values", () => {
  for (const value of [-1, 1_000_000, 1.5]) {
    let threw = false;
    try {
      formatTrackingCode(value);
    } catch {
      threw = true;
    }
    if (!threw) throw new Error(`expected out-of-range value ${value} to throw`);
  }
});
