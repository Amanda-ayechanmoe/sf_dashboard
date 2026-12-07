-- GOLD: customer dimension with lifetime metrics and a value tier
with stats as (
    select
        customer_id,
        count_if(is_revenue_order)   as lifetime_orders,
        sum(net_revenue)             as lifetime_value,
        min(order_date)              as first_order_date,
        max(order_date)              as last_order_date
    from {{ ref('fct_orders') }}
    group by customer_id
)

select
    c.customer_id,
    c.full_name,
    c.email,
    c.country_code,
    c.country_name,
    c.region,
    c.city,
    c.segment,
    c.signup_date,
    s.first_order_date,
    s.last_order_date,
    coalesce(s.lifetime_orders, 0)                              as lifetime_orders,
    coalesce(s.lifetime_value, 0)                               as lifetime_value,
    case
        when coalesce(s.lifetime_value, 0) >= 5000 then 'VIP'
        when coalesce(s.lifetime_value, 0) >= 1500 then 'Loyal'
        when coalesce(s.lifetime_orders, 0) >= 1   then 'Active'
        else 'Prospect'
    end                                                         as value_tier
from {{ ref('slv_customers') }} c
left join stats s using (customer_id)
