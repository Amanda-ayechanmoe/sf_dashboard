-- GOLD: one row per order line, enriched with product + order context
select
    i.order_item_id,
    i.order_id,
    o.customer_id,
    o.order_date,
    o.channel,
    o.status,
    o.country_code,
    o.is_revenue_order,
    i.product_id,
    p.product_name,
    p.category,
    p.brand,
    i.quantity,
    i.unit_price,
    i.discount_pct,
    i.gross_amount,
    i.discount_amount,
    i.net_amount,
    i.cost_amount,
    iff(o.is_revenue_order, i.net_amount, 0)                    as net_revenue,
    iff(o.is_revenue_order, i.net_amount - i.cost_amount, 0)    as gross_margin
from {{ ref('slv_order_items') }} i
join {{ ref('fct_orders') }}  o using (order_id)
join {{ ref('slv_products') }} p using (product_id)
