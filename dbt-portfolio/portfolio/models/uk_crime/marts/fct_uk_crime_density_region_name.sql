{{ config(materialized='table') }}

WITH population_by_lsoa AS (

    SELECT
        LSOA_CODE,
        -- 첫 숫자 앞의 이름을 지역 키로 사용합니다. 예: Islington 017E → Islington
        NULLIF(TRIM(REGEXP_SUBSTR(MAX(LSOA_NAME), '^[^0-9]+')), '') AS REGION_NAME,
        MAX(POPULATION) AS POPULATION
    FROM {{ ref('stg_uk_population') }}
    WHERE LSOA_CODE IS NOT NULL
      AND POPULATION > 0
    GROUP BY LSOA_CODE

),

crime_by_lsoa AS (

    SELECT
        LSOA_CODE,
        COUNT(*) AS CRIME_COUNT
    FROM {{ ref('stg_uk_crime') }}
    WHERE CRIME_TYPE IS NOT NULL
      AND REPORTED_BY IS NOT NULL
    GROUP BY LSOA_CODE

),

region_totals AS (

    SELECT
        P.REGION_NAME,
        SUM(COALESCE(C.CRIME_COUNT, 0)) AS CRIME_COUNT,
        SUM(P.POPULATION) AS POPULATION
    FROM population_by_lsoa P
    LEFT JOIN crime_by_lsoa C
        ON P.LSOA_CODE = C.LSOA_CODE
    WHERE P.REGION_NAME IS NOT NULL
    GROUP BY P.REGION_NAME
    -- 범죄가 기록된 지역을 비교 대상으로 삼고, 그 안의 모든 LSOA 인구를 합산합니다.
    HAVING COUNT(C.LSOA_CODE) > 0

),

rates AS (

    SELECT
        REGION_NAME,
        CRIME_COUNT,
        POPULATION,
        1000.0 * CRIME_COUNT / NULLIF(POPULATION, 0) AS REGION_RATE,
        1000.0 * SUM(CRIME_COUNT) OVER ()
            / NULLIF(SUM(POPULATION) OVER (), 0) AS OVERALL_RATE
    FROM region_totals

)

SELECT
    REGION_NAME,
    CRIME_COUNT,
    POPULATION,
    ROUND(REGION_RATE, 2) AS CRIME_RATE_PER_1000,
    ROUND(OVERALL_RATE, 2) AS OVERALL_CRIME_RATE_PER_1000,
    ROUND(100.0 * REGION_RATE / NULLIF(OVERALL_RATE, 0), 0) AS RELATIVE_CRIME_INDEX
FROM rates
