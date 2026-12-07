const compact = new Intl.NumberFormat("en-US", { notation: "compact", maximumFractionDigits: 1 });
const full = new Intl.NumberFormat("en-US", { maximumFractionDigits: 0 });

export const money = (v) => (v == null ? "–" : Math.abs(v) >= 10000 ? `$${compact.format(v)}` : `$${full.format(v)}`);
export const moneyExact = (v) =>
  v == null ? "–" : `$${new Intl.NumberFormat("en-US", { minimumFractionDigits: 2, maximumFractionDigits: 2 }).format(v)}`;
export const num = (v) => (v == null ? "–" : Math.abs(v) >= 10000 ? compact.format(v) : full.format(v));
export const pct = (v, digits = 1) => (v == null ? "–" : `${(v * 100).toFixed(digits)}%`);

export const shortDate = (iso) =>
  new Date(`${iso.slice(0, 10)}T00:00:00`).toLocaleDateString("en-US", { month: "short", day: "numeric" });
export const longDate = (iso) =>
  new Date(`${iso.slice(0, 10)}T00:00:00`).toLocaleDateString("en-US", { month: "short", day: "numeric", year: "numeric" });
export const dateTime = (iso) =>
  new Date(iso).toLocaleString("en-US", { month: "short", day: "numeric", hour: "2-digit", minute: "2-digit" });

export const CHANNEL_LABELS = { web: "Web", mobile_app: "Mobile app", marketplace: "Marketplace", retail_store: "Retail store" };
export const label = (s) => CHANNEL_LABELS[s] || s.replace(/_/g, " ").replace(/^\w/, (c) => c.toUpperCase());
