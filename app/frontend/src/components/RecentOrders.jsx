import { dateTime, label, moneyExact } from "../format.js";

const STATUS = {
  delivered: { cls: "good", icon: "✓" },
  shipped: { cls: "info", icon: "➜" },
  placed: { cls: "info", icon: "•" },
  cancelled: { cls: "critical", icon: "✕" },
  returned: { cls: "warning", icon: "↺" },
};

export default function RecentOrders({ rows }) {
  return (
    <div className="table-wrap">
      <table>
        <thead>
          <tr><th>Order</th><th>Placed</th><th>Customer</th><th>Channel</th><th>Country</th><th>Status</th><th className="r">Units</th><th className="r">Total</th></tr>
        </thead>
        <tbody>
          {rows.map((o) => {
            const s = STATUS[o.status] || { cls: "info", icon: "•" };
            return (
              <tr key={o.order_id}>
                <td><code>{o.order_id}</code></td>
                <td>{dateTime(o.order_ts)}</td>
                <td>{o.customer_name}</td>
                <td>{label(o.channel)}</td>
                <td>{o.country_code}</td>
                <td><span className={`pill ${s.cls}`}><span aria-hidden="true">{s.icon}</span> {label(o.status)}</span></td>
                <td className="r">{o.units}</td>
                <td className="r">{moneyExact(o.order_total)}</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </div>
  );
}
