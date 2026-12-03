{{ config(materialized='table') }}

{% set relation = source('uk_crime', 'csv_uk_crime') %}

{% if execute %}
    {% set columns = adapter.get_columns_in_relation(relation) %}
{% else %}
    {% set columns = [] %}
{% endif %}

{% if columns | length > 0 %}

    {% for col in columns %}

        SELECT
            '{{ col.name }}' AS column_name,
            COUNT(*) AS total_count,
            COUNT(*) - COUNT({{ adapter.quote(col.name) }}) AS null_count,
            ROUND(
                100.0 * (COUNT(*) - COUNT({{ adapter.quote(col.name) }}))
                / NULLIF(COUNT(*), 0),
                2
            ) AS null_rate
        FROM {{ relation }}

        {% if not loop.last %}
            UNION ALL
        {% endif %}

    {% endfor %}

{% else %}

    SELECT
        CAST(NULL AS VARCHAR(128)) AS column_name,
        0 AS total_count,
        0 AS null_count,
        0 AS null_rate
    WHERE 1 = 0

{% endif %}