/** "919999999999" / "9999999999" / "+91 99999 99999" -> "+919999999999" ("" if unknown). */
export function toIndianE164(phone?: string | null): string {
  const d = (phone ?? "").replace(/\D/g, "");
  if (d.length === 10) return `+91${d}`;
  if (d.length === 12 && d.startsWith("91")) return `+${d}`;
  return "";
}
