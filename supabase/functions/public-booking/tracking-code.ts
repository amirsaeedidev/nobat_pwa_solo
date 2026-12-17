/** Server-side six digit numeric appointment references. */
export function formatTrackingCode(value: number): string {
  if (!Number.isInteger(value) || value < 0 || value > 999_999) {
    throw new RangeError("tracking code value must be between 0 and 999999");
  }
  return String(value).padStart(6, "0");
}

export function createTrackingCode(): string {
  const bytes = new Uint8Array(4);
  crypto.getRandomValues(bytes);
  const value = new DataView(bytes.buffer).getUint32(0, false) % 1_000_000;
  return formatTrackingCode(value);
}
