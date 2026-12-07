{# Parse dates that arrive as YYYY-MM-DD, MM/DD/YYYY or DD-Mon-YYYY #}
{% macro parse_messy_date(col) -%}
    coalesce(
        try_to_date({{ col }}, 'YYYY-MM-DD'),
        try_to_date({{ col }}, 'MM/DD/YYYY'),
        try_to_date({{ col }}, 'DD-MON-YYYY')
    )
{%- endmacro %}

{# "$86.75" / " 86.75 " -> 86.75 #}
{% macro parse_money(col) -%}
    try_to_decimal(replace(replace(trim({{ col }}), '$', ''), ',', ''), 12, 2)
{%- endmacro %}

{# "10%" -> 0.10, "0.1" -> 0.10, "" -> 0 #}
{% macro parse_pct(col) -%}
    case
        when nullif(trim({{ col }}), '') is null then 0
        when contains({{ col }}, '%') then try_to_decimal(replace(trim({{ col }}), '%', ''), 6, 2) / 100
        else try_to_decimal(trim({{ col }}), 6, 4)
    end
{%- endmacro %}

{# "true" / "Y" / "1" / "yes" -> TRUE #}
{% macro parse_bool(col) -%}
    lower(trim({{ col }})) in ('true', 't', 'y', 'yes', '1')
{%- endmacro %}
