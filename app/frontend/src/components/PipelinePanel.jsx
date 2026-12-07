import { num } from "../format.js";

const LAYERS = [
  { id: "raw", name: "Raw", desc: "Landing (dbt seeds)" },
  { id: "bronze", name: "Bronze", desc: "As-received + audit cols" },
  { id: "silver", name: "Silver", desc: "Cleaned, typed, de-duped" },
  { id: "gold", name: "Gold", desc: "Business-ready marts" },
];

export default function PipelinePanel({ rows }) {
  return (
    <div className="pipeline">
      {LAYERS.map((l, i) => {
        const models = rows.filter((r) => r.layer === l.id);
        return (
          <div className="layer-wrap" key={l.id}>
            <div className={`layer layer-${l.id}`}>
              <div className="layer-head">
                <span className="layer-name">{l.name}</span>
                <span className="layer-desc">{l.desc}</span>
              </div>
              <ul>
                {models.map((m) => (
                  <li key={m.model_name}><code>{m.model_name}</code><span>{num(m.row_count)}</span></li>
                ))}
              </ul>
            </div>
            {i < LAYERS.length - 1 && <div className="arrow" aria-hidden="true">→</div>}
          </div>
        );
      })}
    </div>
  );
}
