"""
Medallion dashboard API - FastAPI app that reads ONLY the GOLD layer and also
serves the built React frontend (single container, single port).
"""
import logging
import os
from pathlib import Path

from fastapi import FastAPI, HTTPException, Query, Request
from fastapi.responses import FileResponse, JSONResponse
from fastapi.staticfiles import StaticFiles

from . import db

logging.basicConfig(level=os.getenv("LOG_LEVEL", "INFO"), format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("dashboard")

app = FastAPI(title="Medallion Dashboard API", version="1.0.0")

STATIC_DIR = Path(os.getenv("STATIC_DIR", Path(__file__).resolve().parent.parent / "static"))


def T(name: str) -> str:
    """Fully-qualified GOLD table name."""
    return f"{db.DATABASE}.{db.GOLD_SCHEMA}.{name}"


# Every period query is anchored to the latest order date in the data (not today),
# so the demo data never goes "stale".
ANCHOR = f"(select max(order_date) from {T('fct_orders')})"

Days = Query(90, ge=7, le=730, description="Look-back window in days")


@app.exception_handler(Exception)
async def unhandled(_: Request, exc: Exception):
    log.exception("Unhandled error")
    return JSONResponse(status_code=500, content={"detail": str(exc)})


# ── health / identity ────────────────────────────────────────────────────────
@app.get("/api/health")
def health():
    # Must not touch Snowflake: SPCS readiness probe hits this.
    return {"status": "ok", "in_spcs": db.running_in_spcs()}


@app.get("/api/me")
def me(request: Request):
    # SPCS ingress authenticates the user and forwards their name in this header.
    return {"user": request.headers.get("sf-context-current-user", "local-dev")}


@app.get("/api/meta")
def meta():
    rows = db.query(f"""
        select
            (select min(order_date) from {T('fct_orders')})   as first_order_date,
            {ANCHOR}                                          as last_order_date,
            (select max(measured_at) from {T('pipeline_layer_stats')}) as last_refreshed_at
    """)
    return rows[0]


# ── KPIs ─────────────────────────────────────────────────────────────────────
@app.get("/api/kpis")
def kpis(days: int = Days):
    sql = f"""
        with b as (
            select {ANCHOR} as anchor
        ),
        w as (
            select
                o.*,
                iff(o.order_date > dateadd(day, -%(days)s, b.anchor), 'current', 'previous') as period
            from {T('fct_orders')} o, b
            where o.order_date > dateadd(day, -2 * %(days)s, b.anchor)
        )
        select
            period,
            sum(net_revenue)                                          as revenue,
            count_if(is_revenue_order)                                as orders,
            count(distinct iff(is_revenue_order, customer_id, null))  as customers,
            sum(net_revenue) / nullif(count_if(is_revenue_order), 0)  as aov,
            sum(gross_margin) / nullif(sum(net_revenue), 0)           as margin_pct,
            count_if(status in ('cancelled', 'returned')) / nullif(count(*), 0) as cancel_return_rate
        from w
        group by period
    """
    rows = {r["period"]: r for r in db.query(sql, {"days": days})}
    cur, prev = rows.get("current", {}), rows.get("previous", {})
    metrics = ["revenue", "orders", "customers", "aov", "margin_pct", "cancel_return_rate"]
    return {m: {"value": cur.get(m), "previous": prev.get(m)} for m in metrics}


# ── time series & breakdowns ─────────────────────────────────────────────────
@app.get("/api/sales/trend")
def sales_trend(days: int = Days):
    grain = "day" if days <= 120 else "week"
    sql = f"""
        select
            date_trunc('{grain}', order_date)::date as period_start,
            sum(net_revenue)                        as revenue,
            sum(revenue_orders)                     as orders
        from {T('agg_daily_sales')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by 1
        order by 1
    """
    return {"grain": grain, "points": db.query(sql, {"days": days})}


@app.get("/api/sales/channels")
def sales_by_channel(days: int = Days):
    return db.query(f"""
        select channel, sum(net_revenue) as revenue, sum(revenue_orders) as orders
        from {T('agg_daily_sales')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by channel
        order by revenue desc
    """, {"days": days})


@app.get("/api/sales/countries")
def sales_by_country(days: int = Days):
    return db.query(f"""
        select country_code, country_name, region,
               sum(net_revenue) as revenue,
               count_if(is_revenue_order) as orders
        from {T('fct_orders')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by 1, 2, 3
        order by revenue desc
    """, {"days": days})


@app.get("/api/sales/categories")
def sales_by_category(days: int = Days):
    return db.query(f"""
        select category,
               sum(net_revenue)  as revenue,
               sum(gross_margin) / nullif(sum(net_revenue), 0) as margin_pct
        from {T('fct_order_lines')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by category
        order by revenue desc
    """, {"days": days})


@app.get("/api/products/top")
def top_products(days: int = Days, limit: int = Query(10, ge=1, le=50)):
    return db.query(f"""
        select product_id, product_name, category, brand,
               sum(iff(is_revenue_order, quantity, 0)) as units,
               sum(net_revenue)                         as revenue,
               sum(gross_margin) / nullif(sum(net_revenue), 0) as margin_pct
        from {T('fct_order_lines')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by 1, 2, 3, 4
        order by revenue desc
        limit %(limit)s
    """, {"days": days, "limit": limit})


@app.get("/api/orders/status")
def orders_by_status(days: int = Days):
    return db.query(f"""
        select status, count(*) as orders, sum(order_total) as order_value
        from {T('fct_orders')}
        where order_date > dateadd(day, -%(days)s, {ANCHOR})
        group by status
        order by orders desc
    """, {"days": days})


@app.get("/api/customers/tiers")
def customer_tiers():
    return db.query(f"""
        select value_tier,
               count(*)            as customers,
               sum(lifetime_value) as lifetime_value
        from {T('dim_customers')}
        group by value_tier
        order by case value_tier when 'VIP' then 1 when 'Loyal' then 2 when 'Active' then 3 else 4 end
    """)


@app.get("/api/orders/recent")
def recent_orders(limit: int = Query(12, ge=1, le=100)):
    return db.query(f"""
        select o.order_id, o.order_ts, o.status, o.channel, o.country_code,
               c.full_name as customer_name, o.units, o.order_total
        from {T('fct_orders')} o
        join {T('dim_customers')} c using (customer_id)
        order by o.order_ts desc
        limit %(limit)s
    """, {"limit": limit})


@app.get("/api/pipeline")
def pipeline():
    return db.query(f"""
        select layer, model_name, row_count, measured_at
        from {T('pipeline_layer_stats')}
        order by case layer when 'raw' then 1 when 'bronze' then 2 when 'silver' then 3 else 4 end, model_name
    """)


@app.post("/api/cache/clear")
def cache_clear():
    db.clear_cache()
    return {"cleared": True}


# ── React SPA ────────────────────────────────────────────────────────────────
if (STATIC_DIR / "assets").is_dir():
    app.mount("/assets", StaticFiles(directory=STATIC_DIR / "assets"), name="assets")


@app.get("/{full_path:path}", include_in_schema=False)
def spa(full_path: str):
    if full_path.startswith("api/"):
        raise HTTPException(status_code=404)
    candidate = (STATIC_DIR / full_path).resolve()
    if full_path and candidate.is_file() and STATIC_DIR.resolve() in candidate.parents:
        return FileResponse(candidate)
    index = STATIC_DIR / "index.html"
    if index.is_file():
        return FileResponse(index)
    return JSONResponse({"detail": "Frontend not built. Run `npm run build` in app/frontend."}, status_code=404)
