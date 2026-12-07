import { useState } from "react";

/**
 * Horizontal ranked bars (HTML). One series => one color; value at the bar tip;
 * hover shows extra detail. Rows double as the table view.
 *   rows: [{ key, label, sublabel?, value, details?: [[k, v], ...] }]
 */
export default function BarList({ rows, format }) {
  const [hover, setHover] = useState(null);
  const max = Math.max(...rows.map((r) => r.value || 0), 1);
  return (
    <ul className="barlist">
      {rows.map((r) => (
        <li key={r.key} onMouseEnter={() => setHover(r.key)} onMouseLeave={() => setHover(null)}
            onFocus={() => setHover(r.key)} onBlur={() => setHover(null)} tabIndex={0}>
          <div className="bl-label">
            <span className="bl-name">{r.label}</span>
            {r.sublabel && <span className="bl-sub">{r.sublabel}</span>}
          </div>
          <div className="bl-track">
            <div className={`bl-bar ${hover && hover !== r.key ? "dim" : ""}`} style={{ width: `${(r.value / max) * 100}%` }} />
            <span className="bl-value">{format(r.value)}</span>
          </div>
          {hover === r.key && r.details && (
            <div className="tooltip bl-tip" role="tooltip">
              <div className="tt-title">{r.label}</div>
              {r.details.map(([k, v]) => <div className="tt-row" key={k}>{k} <b>{v}</b></div>)}
            </div>
          )}
        </li>
      ))}
    </ul>
  );
}
