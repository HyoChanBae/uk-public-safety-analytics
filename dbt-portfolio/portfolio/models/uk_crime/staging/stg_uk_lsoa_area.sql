{{ config(materialized='table') }}

SELECT *
FROM {{ source('uk_crime', 'csv_uk_lsoa_area_km') }}