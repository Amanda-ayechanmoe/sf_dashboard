-- SILVER: one row per order carrying its *latest* status from the CDC feed
with ranked as (
    select
        *,
        row_number() over (partition by trim(order_id) order by _ingested_at_ts desc) as _rn
    from {{ ref('brz_orders') }}
)

select
    trim(o.order_id)                                         as order_id,
    trim(o.customer_id)                                      as customer_id,
    coalesce(
        try_to_timestamp_ntz(o.order_ts, 'YYYY-MM-DD HH24:MI:SS'),
        try_to_timestamp_ntz(o.order_ts, 'YYYY-MM-DD"T"HH24:MI:SS"Z"')
    )                                                        as order_ts,
    lower(trim(o.status))                                    as status,
    lower(trim(o.channel))                                   as channel,
    lower(trim(o.payment_method))                            as payment_method,
    coalesce({{ parse_money('o.shipping_amount') }}, 0)      as shipping_amount,
    o._ingested_at_ts                                        as status_updated_at
from ranked o
-- quarantine rule: orders without a valid customer never reach silver
inner join {{ ref('slv_customers') }} c
    on trim(o.customer_id) = c.customer_id
where o._rn = 1
