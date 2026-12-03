{{ config(materialized='table') }}

WITH crime_count AS (

    -- 1. 좌표 × 범죄유형 × LSOA × 관할경찰 단위 범죄 건수
    SELECT
        LONGITUDE,
        LATITUDE,
        CRIME_TYPE,
        LSOA_CODE,
        REPORTED_BY,
        CASE
            WHEN REPORTED_BY = 'Metropolitan Police Service' THEN 'London'
            WHEN REPORTED_BY = 'Northumbria Police' THEN 'Newcastle'
            WHEN REPORTED_BY = 'Thames Valley Police' THEN 'Reading'
        END AS REGION,
        COUNT(*) AS CRIME_COUNT
    FROM {{ ref('stg_uk_crime') }}
    WHERE LSOA_CODE IS NOT NULL
      AND LONGITUDE IS NOT NULL
      AND LATITUDE IS NOT NULL
      AND CRIME_TYPE IS NOT NULL
      AND REPORTED_BY IS NOT NULL
    GROUP BY
        LONGITUDE,
        LATITUDE,
        CRIME_TYPE,
        LSOA_CODE,
        REPORTED_BY

),

population AS (

    -- 2. 지역별 인구
    SELECT
        LSOA_CODE,
        LSOA_NAME,
        POPULATION
    FROM {{ ref('stg_uk_population') }}

),

area AS (

    -- 3. 지역별 면적
    SELECT
        LSOA21CD AS LSOA_CODE,
        LAND_COUNT_AREA_KM AS AREA_KM2
    FROM {{ ref('stg_uk_lsoa_area') }}

),

joined AS (

    -- 4. 범죄 + 인구 + 면적 결합
    SELECT
        C.LONGITUDE,
        C.LATITUDE,
        C.CRIME_TYPE,
        C.LSOA_CODE,
        P.LSOA_NAME,
        C.REPORTED_BY,
        C.REGION,

        C.CRIME_COUNT,
        P.POPULATION,
        A.AREA_KM2
    FROM crime_count C
    LEFT JOIN population P
        ON C.LSOA_CODE = P.LSOA_CODE
    LEFT JOIN area A
        ON C.LSOA_CODE = A.LSOA_CODE

)

-- 5. grain: LONGITUDE × LATITUDE × CRIME_TYPE × LSOA_CODE × REPORTED_BY
SELECT
    LONGITUDE,
    LATITUDE,
    CRIME_TYPE,
    LSOA_CODE,
    LSOA_NAME,
    REPORTED_BY,
    REGION,

    CRIME_COUNT,
    POPULATION,
    AREA_KM2,

    ROUND(
        CRIME_COUNT / NULLIF(AREA_KM2, 0),
        2
    ) AS CRIME_DENSITY_KM2,

    ROUND(
        CRIME_COUNT * 1000.0 / NULLIF(POPULATION, 0),
        2
    ) AS CRIME_RATE_PER_1000

FROM joined
