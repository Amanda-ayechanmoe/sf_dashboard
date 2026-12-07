{{
    config(
        materialized='incremental',
        incremental_strategy='append',
        on_schema_change='append_new_columns'
    )
}}

-- BRONZE: raw values exactly as received (all text) + lineage/audit columns.
-- Append-only: each run only picks up rows ingested since the last run.
select
    src.*,
    try_to_timestamp_ntz(src._ingested_at)        as _ingested_at_ts,
    '{{ ref('raw_order_items') }}' as _source_relation,
    sha2(to_json(object_construct(*)), 256)   as _row_hash,
    '{{ invocation_id }}' as _dbt_invocation_id,
    current_timestamp()::timestamp_ntz            as _bronze_loaded_at
from {{ ref('raw_order_items') }} as src

{% if is_incremental() %}
where try_to_timestamp_ntz(src._ingested_at) > (select coalesce(max(_ingested_at_ts), '1900-01-01'::timestamp_ntz) from {{ this }})
{% endif %}
