import { useApi } from "./api.js";
import { label, longDate, dateTime, money, num, pct } from "./format.js";
import Card, { Status } from "./components/Card.jsx";
import KpiCards from "./components/KpiCards.jsx";
import RevenueTrend from "./components/RevenueTrend.jsx";
import BarList from "./components/BarList.jsx";
import TierBar from "./components/TierBar.jsx";
import PipelinePanel from "./components/PipelinePanel.jsx";
import RecentOrders from "./components/RecentOrders.jsx";
import { useState } from "react";

const PERIODS = [30, 90, 180, 365];

// SPCS public endpoints sign users in through Snowflake; /sfc-endpoint/logout ends that session.
// The path only exists behind the Snowflake ingress, so hide the link in local dev.
const ON_SPCS = window.location.hostname.endsWith(".snowflakecomputing.app");

export default function App() {
  const [days, setDays] = useState(90);
  const q = `?days=${days}`;

  const me = useApi("/api/me");
  const meta = useApi("/api/meta");
  const kpis = useApi(`/api/kpis${q}`);
  const trend = useApi(`/api/sales/trend${q}`);
  const channels = useApi(`/api/sales/channels${q}`);
  const countries = useApi(`/api/sales/countries${q}`);
  const categories = useApi(`/api/sales/categories${q}`);
  const products = useApi(`/api/products/top${q}&limit=8`);
  const statuses = useApi(`/api/orders/status${q}`);
  const tiers = useApi("/api/customers/tiers");
  const orders = useApi("/api/orders/recent?limit=10");
  const pipeline = useApi("/api/pipeline");

  const through = meta.data?.last_order_date ? `through ${longDate(meta.data.last_order_date)}` : "";

  return (
    <div className="page">
      <header className="top">
        <div>
          <h1>Sales dashboard</h1>
          <p className="sub">
            Served from the <b>GOLD</b> layer · {through}
            {meta.data?.last_refreshed_at && <> · dbt refreshed {dateTime(meta.data.last_refreshed_at)}</>}
          </p>
        </div>
        <div className="top-right">
          <div className="segmented" role="radiogroup" aria-label="Period">
            {PERIODS.map((p) => (
              <button key={p} role="radio" aria-checked={days === p} className={days === p ? "on" : ""} onClick={() => setDays(p)}>
                {p}d
              </button>
            ))}
          </div>
          <span className="user" title="Signed in via Snowflake">{me.data?.user || "…"}</span>
          {ON_SPCS && <a className="logout" href="/sfc-endpoint/logout">Log out</a>}
        </div>
      </header>

      <Status {...kpis}><KpiCards data={kpis.data} days={days} /></Status>

      <div className="grid">
        <Card className="span-2" title="Net revenue" subtitle={`Last ${days} days, ${trend.data?.grain === "week" ? "weekly" : "daily"} · excludes cancelled & returned orders`}>
          <Status {...trend}><RevenueTrend data={trend.data} /></Status>
        </Card>

        <Card title="Revenue by channel" subtitle={`Last ${days} days`}>
          <Status {...channels}>
            <BarList format={money} rows={(channels.data || []).map((r) => ({
              key: r.channel, label: label(r.channel), value: r.revenue,
              details: [["Orders", num(r.orders)], ["AOV", money(r.revenue / (r.orders || 1))]],
            }))} />
          </Status>
        </Card>

        <Card title="Top products" subtitle={`By net revenue, last ${days} days`}>
          <Status {...products}>
            <BarList format={money} rows={(products.data || []).map((r) => ({
              key: r.product_id, label: r.product_name, sublabel: r.category, value: r.revenue,
              details: [["Units", num(r.units)], ["Margin", pct(r.margin_pct)], ["Brand", r.brand]],
            }))} />
          </Status>
        </Card>

        <Card title="Revenue by country" subtitle={`Last ${days} days`}>
          <Status {...countries}>
            <BarList format={money} rows={(countries.data || []).map((r) => ({
              key: r.country_code, label: r.country_name || r.country_code, sublabel: r.region, value: r.revenue,
              details: [["Orders", num(r.orders)]],
            }))} />
          </Status>
        </Card>

        <Card title="Revenue by category" subtitle={`Last ${days} days`}>
          <Status {...categories}>
            <BarList format={money} rows={(categories.data || []).map((r) => ({
              key: r.category, label: r.category, value: r.revenue, details: [["Margin", pct(r.margin_pct)]],
            }))} />
          </Status>
        </Card>

        <Card className="span-2" title="Customers by value tier" subtitle="All time, from dim_customers">
          <Status {...tiers}><TierBar rows={tiers.data || []} /></Status>
        </Card>

        <Card title="Orders by status" subtitle={`Last ${days} days · all orders`}>
          <Status {...statuses}>
            <BarList format={num} rows={(statuses.data || []).map((r) => ({
              key: r.status, label: label(r.status), value: r.orders,
              details: [["Share", pct(r.orders / (statuses.data.reduce((s, x) => s + x.orders, 0) || 1))], ["Order value", money(r.order_value)]],
            }))} />
          </Status>
        </Card>

        <Card className="span-3" title="Medallion pipeline" subtitle="Row counts per model, captured at the last dbt run">
          <Status {...pipeline}><PipelinePanel rows={pipeline.data || []} /></Status>
        </Card>

        <Card className="span-3" title="Latest orders" subtitle="Most recent 10 orders, all statuses">
          <Status {...orders}><RecentOrders rows={orders.data || []} /></Status>
        </Card>
      </div>

      <footer className="foot">dbt on Snowflake → GOLD → FastAPI + React on Snowpark Container Services</footer>
    </div>
  );
}
