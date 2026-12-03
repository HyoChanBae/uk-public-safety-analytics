{{ config(materialized='table') }}

WITH base AS (

    SELECT
        A.LSOA_CODE,
        A.LSOA_NAME,

        -- 실제 범죄 발생 좌표 및 범죄 유형
        A.LATITUDE,
        A.LONGITUDE,
        A.CRIME_TYPE,

        -- 관할 경찰 ↔ 지역 매핑
        A.REPORTED_BY,
        A.REGION,

        -- 맵핑된 주소(행정구역)
        B.LADNM,

        -- 범죄 및 지역 통계
        A.CRIME_COUNT,
        A.POPULATION,
        A.AREA_KM2,
        A.CRIME_DENSITY_KM2,
        A.CRIME_RATE_PER_1000
    FROM {{ ref('fct_uk_crime_density') }} A
    LEFT JOIN {{ ref('stg_uk_lsoa_address') }} B
        ON A.LSOA_CODE = B.LSOA21CD

),

-- LSOA 단위로 먼저 집계 (면적/인구 중복 합산 방지)
lsoa_agg AS (

    SELECT
        LSOA_CODE,
        MAX(LSOA_NAME) AS LSOA_NAME,
        MAX(LADNM) AS LADNM,
        MAX(AREA_KM2) AS AREA_KM2,
        MAX(POPULATION) AS POPULATION,
        SUM(CRIME_COUNT) AS LSOA_CRIME_COUNT
    FROM base
    GROUP BY LSOA_CODE

),

-- 맵핑 주소(LADNM) 단위 건수·밀도
ladnm_agg AS (

    SELECT
        LADNM,
        SUM(LSOA_CRIME_COUNT) AS LADNM_CRIME_COUNT,
        SUM(AREA_KM2) AS LADNM_AREA_KM2,
        SUM(POPULATION) AS LADNM_POPULATION,

        ROUND(
            SUM(LSOA_CRIME_COUNT) / NULLIF(SUM(AREA_KM2), 0),
            2
        ) AS LADNM_CRIME_DENSITY_KM2,

        ROUND(
            SUM(LSOA_CRIME_COUNT) * 1000.0 / NULLIF(SUM(POPULATION), 0),
            2
        ) AS LADNM_CRIME_RATE_PER_1000
    FROM lsoa_agg
    GROUP BY LADNM

),

lsoa_density AS (

    SELECT
        B.*,
        L.LSOA_CRIME_COUNT,

        ROUND(
            L.LSOA_CRIME_COUNT / NULLIF(L.AREA_KM2, 0),
            2
        ) AS LSOA_CRIME_DENSITY_KM2,

        ROUND(
            L.LSOA_CRIME_COUNT * 1000.0 / NULLIF(L.POPULATION, 0),
            2
        ) AS LSOA_CRIME_RATE_PER_1000,

        A.LADNM_CRIME_COUNT,
        A.LADNM_AREA_KM2,
        A.LADNM_POPULATION,
        A.LADNM_CRIME_DENSITY_KM2,
        A.LADNM_CRIME_RATE_PER_1000
    FROM base B
    LEFT JOIN lsoa_agg L
        ON B.LSOA_CODE = L.LSOA_CODE
    LEFT JOIN ladnm_agg A
        ON B.LADNM = A.LADNM

)

SELECT
    *,

    -- LSOA 공간/인구 밀도 순위
    DENSE_RANK() OVER (
        ORDER BY LSOA_CRIME_DENSITY_KM2 DESC
    ) AS LSOA_CRIME_DENSITY_RANK,

    DENSE_RANK() OVER (
        ORDER BY LSOA_CRIME_RATE_PER_1000 DESC
    ) AS LSOA_CRIME_RATE_RANK,

    -- 맵핑 주소(LADNM) 공간/인구 밀도 순위
    DENSE_RANK() OVER (
        ORDER BY LADNM_CRIME_DENSITY_KM2 DESC
    ) AS LADNM_CRIME_DENSITY_RANK,

    DENSE_RANK() OVER (
        ORDER BY LADNM_CRIME_RATE_PER_1000 DESC
    ) AS LADNM_CRIME_RATE_RANK

FROM lsoa_density
