import { useState } from "react";
import { money, num, pct } from "../format.js";

// Ordered tiers => ordinal one-hue ramp (validated light & dark), light→dark = low→high value.
const ORDER = ["Prospect", "Active", "Loyal", "VIP"];

export default function TierBar({ rows }) {
  const [hover, setHover] = useState(null);
  const sorted = ORDER.map((t) => rows.find((r) => r.value_tier === t)).filter(Boolean);
  const total = sorted.reduce((s, r) => s + r.customers, 0) || 1;
  const totalLtv = sorted.reduce((s, r) => s + r.lifetime_value, 0) || 1;

  return (
    <div className="tiers">
      <div className="segbar" role="img" aria-label="Customers by value tier">
        {sorted.map((r) => (
          <div key={r.value_tier} className={`seg tier-${r.value_tier.toLowerCase()} ${hover && hover !== r.value_tier ? "dim" : ""}`}
               style={{ flexGrow: r.customers }} onMouseEnter={() => setHover(r.value_tier)} onMouseLeave={() => setHover(null)} />
        ))}
      </div>
      <table className="legend-table">
        <thead><tr><th>Tier</th><th className="r">Customers</th><th className="r">Share</th><th className="r">Lifetime value</th><th className="r">Share of LTV</th></tr></thead>
        <tbody>
          {[...sorted].reverse().map((r) => (
            <tr key={r.value_tier} className={hover === r.value_tier ? "hl" : ""}
                onMouseEnter={() => setHover(r.value_tier)} onMouseLeave={() => setHover(null)}>
              <td><span className={`swatch tier-${r.value_tier.toLowerCase()}`} />{r.value_tier}</td>
              <td className="r">{num(r.customers)}</td>
              <td className="r">{pct(r.customers / total, 0)}</td>
              <td className="r">{money(r.lifetime_value)}</td>
              <td className="r">{pct(r.lifetime_value / totalLtv, 0)}</td>
            </tr>
          ))}
        </tbody>
      </table>
      <p className="footnote">VIP ≥ $5K lifetime net revenue · Loyal ≥ $1.5K · Active = at least one order</p>
    </div>
  );
}
