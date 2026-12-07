-- GOLD: one row per order with amounts, margin and conformed customer attributes
with lines as (
    select
        order_id,
        count(*)               as line_count,
        sum(quantity)          as units,
        sum(gross_amount)      as gross_amount,
        sum(discount_amount)   as discount_amount,
        sum(net_amount)        as net_item_amount,
        sum(cost_amount)       as cost_amount
    from {{ ref('slv_order_items') }}
    group by order_id
)

select
    o.order_id,
    o.customer_id,
    o.order_ts,
    o.order_ts::date                                         as order_date,
    date_trunc('month', o.order_ts)::date                    as order_month,
    o.status,
    o.channel,
    o.payment_method,
    c.country_code,
    c.country_name,
    c.region,
    c.segment,
    coalesce(l.line_count, 0)                                as line_count,
    coalesce(l.units, 0)                                     as units,
    coalesce(l.gross_amount, 0)                              as gross_amount,
    coalesce(l.discount_amount, 0)                           as discount_amount,
    coalesce(l.net_item_amount, 0)                           as net_item_amount,
    o.shipping_amount,
    coalesce(l.net_item_amount, 0) + o.shipping_amount       as order_total,
    coalesce(l.cost_amount, 0)                               as cost_amount,
    o.status not in ('cancelled', 'returned')                as is_revenue_order,
    iff(o.status not in ('cancelled', 'returned'), coalesce(l.net_item_amount, 0), 0)  as net_revenue,
    iff(o.status not in ('cancelled', 'returned'),
        coalesce(l.net_item_amount, 0) - coalesce(l.cost_amount, 0), 0)                as gross_margin
from {{ ref('slv_orders') }} o
join {{ ref('slv_customers') }} c using (customer_id)
left join lines l using (order_id)
