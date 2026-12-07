-- GOLD: daily sales by channel - the dashboard's main time series
select
    order_date,
    channel,
    count(*)                                   as orders,
    count_if(is_revenue_order)                 as revenue_orders,
    count(distinct customer_id)                as customers,
    sum(iff(is_revenue_order, units, 0))       as units,
    sum(net_revenue)                           as net_revenue,
    sum(gross_margin)                          as gross_margin,
    count_if(status = 'cancelled')             as cancelled_orders,
    count_if(status = 'returned')              as returned_orders
from {{ ref('fct_orders') }}
group by order_date, channel
