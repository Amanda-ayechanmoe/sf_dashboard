import { money, moneyExact, num, pct } from "../format.js";

const TILES = [
  { key: "revenue", label: "Net revenue", fmt: money, upIsGood: true },
  { key: "orders", label: "Orders", fmt: num, upIsGood: true },
  { key: "aov", label: "Average order value", fmt: moneyExact, upIsGood: true },
  { key: "customers", label: "Active customers", fmt: num, upIsGood: true },
  { key: "margin_pct", label: "Gross margin", fmt: (v) => pct(v), upIsGood: true, points: true },
  { key: "cancel_return_rate", label: "Cancel + return rate", fmt: (v) => pct(v), upIsGood: false, points: true },
];

function Delta({ value, previous, upIsGood, points, days }) {
  if (value == null || previous == null || previous === 0) return <span className="delta muted">no prior period</span>;
  const change = points ? (value - previous) * 100 : (value - previous) / Math.abs(previous) * 100;
  const up = change >= 0;
  const good = up === upIsGood;
  const text = points ? `${up ? "+" : "−"}${Math.abs(change).toFixed(1)} pts` : `${up ? "+" : "−"}${Math.abs(change).toFixed(1)}%`;
  return (
    <span className={`delta ${Math.abs(change) < 0.05 ? "muted" : good ? "good" : "bad"}`}>
      <span aria-hidden="true">{up ? "▲" : "▼"}</span> {text}
      <span className="muted"> vs prior {days}d</span>
    </span>
  );
}

export default function KpiCards({ data, days }) {
  return (
    <div className="kpis">
      {TILES.map((t) => {
        const m = data?.[t.key] || {};
        return (
          <div className="kpi" key={t.key}>
            <div className="kpi-label">{t.label}</div>
            <div className="kpi-value">{t.fmt(m.value)}</div>
            <Delta {...m} upIsGood={t.upIsGood} points={t.points} days={days} />
          </div>
        );
      })}
    </div>
  );
}
