-- SILVER: one clean, typed row per customer (latest ingested version wins)
with ranked as (
    select
        *,
        row_number() over (partition by trim(customer_id) order by _ingested_at_ts desc) as _rn
    from {{ ref('brz_customers') }}
    where nullif(trim(customer_id), '') is not null
),

cleaned as (
    select
        trim(customer_id)                                        as customer_id,
        initcap(trim(first_name))                                as first_name,
        initcap(trim(last_name))                                 as last_name,
        initcap(trim(first_name)) || ' ' || initcap(trim(last_name)) as full_name,
        lower(trim(email))                                       as email,
        nullif(trim(phone), '')                                  as phone,
        case
            when upper(trim(country)) in ('US', 'USA', 'U.S.', 'UNITED STATES')   then 'US'
            when upper(trim(country)) in ('GB', 'UK', 'U.K.', 'UNITED KINGDOM')   then 'GB'
            when upper(trim(country)) in ('DE', 'GERMANY', 'DEUTSCHLAND')         then 'DE'
            when upper(trim(country)) in ('CA', 'CANADA')                         then 'CA'
            when upper(trim(country)) in ('AU', 'AUS', 'AUSTRALIA')               then 'AU'
            when upper(trim(country)) in ('SG', 'SINGAPORE')                      then 'SG'
            when upper(trim(country)) in ('JP', 'JPN', 'JAPAN')                   then 'JP'
            when upper(trim(country)) in ('FR', 'FRA', 'FRANCE')                  then 'FR'
            else 'UNKNOWN'
        end                                                      as country_code,
        initcap(trim(city))                                      as city,
        case
            when lower(replace(trim(segment), '_', ' ')) = 'consumer'       then 'Consumer'
            when lower(replace(trim(segment), '_', ' ')) = 'corporate'      then 'Corporate'
            when lower(replace(trim(segment), '_', ' ')) = 'small business' then 'Small Business'
            else 'Unknown'
        end                                                      as segment,
        {{ parse_messy_date('trim(signup_date)') }}              as signup_date,
        _ingested_at_ts                                          as source_ingested_at
    from ranked
    where _rn = 1
)

select
    c.*,
    m.country_name,
    m.region
from cleaned c
left join (
    select * from (values
        ('US', 'United States',  'North America'),
        ('CA', 'Canada',         'North America'),
        ('GB', 'United Kingdom', 'Europe'),
        ('DE', 'Germany',        'Europe'),
        ('FR', 'France',         'Europe'),
        ('JP', 'Japan',          'Asia Pacific'),
        ('SG', 'Singapore',      'Asia Pacific'),
        ('AU', 'Australia',      'Asia Pacific')
    ) as v (country_code, country_name, region)
) m using (country_code)
