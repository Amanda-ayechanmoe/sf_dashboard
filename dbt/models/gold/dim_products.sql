-- GOLD: product dimension with margin % and lifetime sales
with sales as (
    select
        product_id,
        sum(iff(is_revenue_order, quantity, 0))  as lifetime_units,
        sum(net_revenue)                         as lifetime_revenue
    from {{ ref('fct_order_lines') }}
    group by product_id
)

select
    p.product_id,
    p.product_name,
    p.category,
    p.brand,
    p.list_price,
    p.unit_cost,
    round(1 - p.unit_cost / nullif(p.list_price, 0), 4)    as list_margin_pct,
    p.is_active,
    coalesce(s.lifetime_units, 0)                          as lifetime_units,
    coalesce(s.lifetime_revenue, 0)                        as lifetime_revenue
from {{ ref('slv_products') }} p
left join sales s using (product_id)
