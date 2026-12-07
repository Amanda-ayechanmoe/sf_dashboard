-- SILVER: one clean, typed row per product
with ranked as (
    select
        *,
        row_number() over (partition by trim(product_id) order by _ingested_at_ts desc) as _rn
    from {{ ref('brz_products') }}
)

select
    trim(product_id)                         as product_id,
    trim(product_name)                       as product_name,
    case lower(trim(category))
        when 'electronics'       then 'Electronics'
        when 'home & kitchen'    then 'Home & Kitchen'
        when 'apparel'           then 'Apparel'
        when 'beauty'            then 'Beauty'
        when 'sports & outdoors' then 'Sports & Outdoors'
        when 'books'             then 'Books'
        else initcap(trim(category))
    end                                      as category,
    trim(brand)                              as brand,
    {{ parse_money('unit_price') }}          as list_price,
    {{ parse_money('unit_cost') }}           as unit_cost,
    {{ parse_bool('is_active') }}            as is_active,
    _ingested_at_ts                          as source_ingested_at
from ranked
where _rn = 1
