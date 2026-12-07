import { useState } from "react";
import { Area, AreaChart, CartesianGrid, ResponsiveContainer, Tooltip, XAxis, YAxis } from "recharts";
import { useThemeColors } from "../theme.js";
import { longDate, money, moneyExact, num, shortDate } from "../format.js";

function TrendTooltip({ active, payload, grain }) {
  if (!active || !payload?.length) return null;
  const p = payload[0].payload;
  return (
    <div className="tooltip">
      <div className="tt-title">{grain === "week" ? `Week of ${longDate(p.period_start)}` : longDate(p.period_start)}</div>
      <div className="tt-row"><span className="swatch" style={{ background: "var(--series-1)" }} />Net revenue <b>{moneyExact(p.revenue)}</b></div>
      <div className="tt-row"><span className="swatch blank" />Orders <b>{num(p.orders)}</b></div>
    </div>
  );
}

export default function RevenueTrend({ data }) {
  const c = useThemeColors();
  const [asTable, setAsTable] = useState(false);
  const points = data?.points || [];

  return (
    <>
      <div className="toggle-row">
        <button className="link" onClick={() => setAsTable((v) => !v)}>{asTable ? "Show chart" : "Show table"}</button>
      </div>
      {asTable ? (
        <div className="table-wrap tall">
          <table>
            <thead><tr><th>{data.grain === "week" ? "Week of" : "Date"}</th><th className="r">Net revenue</th><th className="r">Orders</th></tr></thead>
            <tbody>
              {[...points].reverse().map((p) => (
                <tr key={p.period_start}><td>{longDate(p.period_start)}</td><td className="r">{moneyExact(p.revenue)}</td><td className="r">{num(p.orders)}</td></tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <ResponsiveContainer width="100%" height={280}>
          <AreaChart data={points} margin={{ top: 8, right: 12, bottom: 0, left: 0 }}>
            <CartesianGrid vertical={false} stroke={c.grid} strokeWidth={1} />
            <XAxis dataKey="period_start" tickFormatter={shortDate} stroke={c.axis} tick={{ fill: c["text-muted"], fontSize: 12 }}
                   tickLine={false} minTickGap={40} />
            <YAxis tickFormatter={money} stroke="none" tick={{ fill: c["text-muted"], fontSize: 12 }} width={56} />
            <Tooltip content={<TrendTooltip grain={data?.grain} />}
                     cursor={{ stroke: c.axis, strokeWidth: 1 }} />
            <Area type="monotone" dataKey="revenue" stroke={c["series-1"]} strokeWidth={2} fill={c["series-1"]} fillOpacity={0.1}
                  strokeLinecap="round" strokeLinejoin="round" isAnimationActive={false}
                  activeDot={{ r: 5, fill: c["series-1"], stroke: c["surface-1"], strokeWidth: 2 }} dot={false} />
          </AreaChart>
        </ResponsiveContainer>
      )}
    </>
  );
}
