{{ config(materialized='table') }}

SELECT *
FROM {{ source('uk_crime', 'csv_uk_population_lsoa') }}