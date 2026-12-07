-- GOLD: row counts per medallion layer, so the app can show pipeline health
-- while only ever reading the GOLD schema.
{% set layers = [
    ('raw',    'raw_customers'),   ('raw',    'raw_products'),   ('raw',    'raw_orders'),   ('raw',    'raw_order_items'),
    ('bronze', 'brz_customers'),   ('bronze', 'brz_products'),   ('bronze', 'brz_orders'),   ('bronze', 'brz_order_items'),
    ('silver', 'slv_customers'),   ('silver', 'slv_products'),   ('silver', 'slv_orders'),   ('silver', 'slv_order_items'),
    ('gold',   'dim_customers'),   ('gold',   'dim_products'),   ('gold',   'fct_orders'),   ('gold',   'fct_order_lines'),
    ('gold',   'agg_daily_sales'),
] %}

{% for layer, model in layers %}
select
    '{{ layer }}'                       as layer,
    '{{ model }}'                       as model_name,
    count(*)                            as row_count,
    current_timestamp()::timestamp_ntz  as measured_at
from {{ ref(model) }}
{% if not loop.last %}union all{% endif %}
{% endfor %}
