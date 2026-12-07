-- SILVER: valid, typed order lines with computed amounts
with ranked as (
    select
        *,
        row_number() over (partition by trim(order_item_id) order by _ingested_at_ts desc) as _rn
    from {{ ref('brz_order_items') }}
),

typed as (
    select
        trim(order_item_id)                      as order_item_id,
        trim(order_id)                           as order_id,
        trim(product_id)                         as product_id,
        try_to_number(trim(quantity))            as quantity,
        {{ parse_money('unit_price') }}          as unit_price,
        {{ parse_pct('discount') }}              as discount_pct
    from ranked
    where _rn = 1
)

select
    t.*,
    round(t.quantity * t.unit_price, 2)                          as gross_amount,
    round(t.quantity * t.unit_price * t.discount_pct, 2)         as discount_amount,
    round(t.quantity * t.unit_price * (1 - t.discount_pct), 2)   as net_amount,
    round(t.quantity * p.unit_cost, 2)                           as cost_amount
from typed t
inner join {{ ref('slv_orders') }}   o on t.order_id = o.order_id      -- drop lines of quarantined orders
inner join {{ ref('slv_products') }} p on t.product_id = p.product_id
where t.quantity > 0                                                   -- drop invalid quantities
