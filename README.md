# UK Public Safety Analytics

This dbt project combines recorded crime, population and land area in Snowflake. It calculates crimes per square kilometre and per 1,000 residents, and lets analysts compare those measures across Lower Layer Super Output Areas (LSOAs) and local authority districts.

## Power BI report

Download `uk-public-safety-analytics.pbix` and the three CSV files, then open the report in Power BI Desktop. [Power BI report and data on Google Drive](https://drive.google.com/drive/folders/1g7T9IVgbVO3hwLubHpOVFc5QxAaNsF2N?usp=sharing)

| Report page | What it shows | Source CSV |
| --- | --- | --- |
| Page 1 | A map of recorded crime using latitude and longitude. Bubble size shows the count of nonblank crime IDs. | `stg_uk_crime__2026_01~_2026_07.csv` |
| Crime Trend by Category | Monthly crime counts by crime type, with a slicer for `FALLS_WITHIN`. | `stg_uk_crime__2026_01~_2026_07.csv` |
| Bubble size represents population | A scatter chart of crimes per 1,000 residents and crimes per square kilometre, grouped by local authority district and crime type. | `FCT_UK_CRIME_DENSITY_REGION.csv` |
| Regional Crime Distribution | A bar chart of the relative crime index by region. An index of 100 represents the overall rate. | `fct_uk_crime_density_region_name.csv` |

### Reconnect the CSV files

1. Save the three CSVs in a local folder and keep their file names.
2. Open the PBIX and select **Home → Transform data**. In Power Query, select each of the three CSV queries and open the gear beside **Source** under **Applied Steps**.
3. Browse to the matching local CSV. Set **File origin** to **65001: Unicode (UTF-8)** and **Delimiter** to **Comma**. Check that the preview shows separate columns and that the existing header and type-conversion steps still work. Repeat for all three queries. [Microsoft Power Query Text/CSV connector](https://learn.microsoft.com/en-us/power-query/connectors/text-csv)
4. Select **Close & Apply**, then **Home → Refresh**. Save the PBIX to keep the updated file paths. [Microsoft Power Query Editor walkthrough](https://learn.microsoft.com/en-us/power-bi/transform-model/desktop-tutorial-analyzing-sales-data-from-excel-and-an-odata-feed)

### Import the CSVs into a new report

Select **Home → Get data → Text/CSV** for each file. Use the same UTF-8 and comma settings, then select **Transform Data**. If Power Query displays `Column1`, `Column2`, and similar headers, select **Use First Row as Headers**. Set the following types before selecting **Close & Apply**. [Microsoft Power Query data types](https://learn.microsoft.com/en-us/power-query/data-types)

| Columns | Power Query type |
| --- | --- |
| `CRIME_ID`, `LSOA_CODE`, `REGION_NAME`, `LADNM`, `CRIME_TYPE`, and other names or codes | Text |
| Crime counts, populations, ranks, and `RELATIVE_CRIME_INDEX` | Whole Number |
| `LATITUDE`, `LONGITUDE`, land area, crime density, and crime rates | Decimal Number |
| `MONTH` | Date. Convert values such as `2026-01` to the first day of the month. In a Power Query custom column, use `Date.FromText([MONTH] & "-01", [Format = "yyyy-MM-dd"])`. |

For the map, set the data categories of `LATITUDE` and `LONGITUDE` to **Latitude** and **Longitude**, and use **Don't summarize** for both coordinates. [Microsoft guide to Power BI maps](https://learn.microsoft.com/en-us/power-bi/visuals/power-bi-map-tips-and-tricks)

For a district-level scatter chart, use one bubble per `LADNM` and set `LADNM_CRIME_RATE_PER_1000`, `LADNM_CRIME_DENSITY_KM2`, and `LADNM_POPULATION` to **Maximum**. The district values repeat on detail rows, so summing them inflates the plotted values. [Microsoft guide to Power BI aggregations](https://learn.microsoft.com/en-us/power-bi/create-reports/service-aggregates)

## Sources and staging

The models read four existing tables in `DEMO_RAW_DB.PUBLIC`. The LSOA code links crime records to population, land area and district names. [Source definitions](dbt-portfolio/portfolio/models/uk_crime/sources.yml)

| Source table | Staging logic | Model |
| --- | --- | --- |
| `CSV_UK_CRIME` | Keeps records with a crime ID, outcome category, both coordinates, LSOA code and LSOA name. | [stg_uk_crime](dbt-portfolio/portfolio/models/uk_crime/staging/stg_uk_crime.sql) |
| `CSV_UK_POPULATION_LSOA` | Passes through the population data used to calculate crimes per 1,000 residents. | [stg_uk_population](dbt-portfolio/portfolio/models/uk_crime/staging/stg_uk_population.sql) |
| `CSV_UK_LSOA_AREA_KM` | Passes through land area in square kilometres for the density calculation. | [stg_uk_lsoa_area](dbt-portfolio/portfolio/models/uk_crime/staging/stg_uk_lsoa_area.sql) |
| `CSV_LSOA_ADDRESS` | Selects the most frequent district name (`LADNM`) per LSOA, breaking ties alphabetically. | [stg_uk_lsoa_address](dbt-portfolio/portfolio/models/uk_crime/staging/stg_uk_lsoa_address.sql) |

## Crime measures

The marts count qualifying crime rows across all loaded months. A row must pass the staging filters and have both a crime type and a reporting police force.

| Use case | What one row represents | Model |
| --- | --- | --- |
| Map crime by location and type | One combination of coordinates, crime type, LSOA and reporting force. Each count uses the LSOA's land area and population for its density and rate. | [fct_uk_crime_density](dbt-portfolio/portfolio/models/uk_crime/marts/fct_uk_crime_density.sql) |
| Compare LSOAs or districts | The same detail row, with its LSOA and district totals, rates and ranks attached. District totals cover the LSOAs present in the crime data. | [fct_uk_crime_density_region](dbt-portfolio/portfolio/models/uk_crime/marts/fct_uk_crime_density_region.sql) |
| Compare a named region with the overall rate | One region derived from the LSOA name. For example, `Islington 017E` becomes `Islington`. A region with qualifying crime includes all its positive-population LSOAs in the denominator. | [fct_uk_crime_density_region_name](dbt-portfolio/portfolio/models/uk_crime/marts/fct_uk_crime_density_region_name.sql) |

In the named-region mart, `RELATIVE_CRIME_INDEX` compares the region's rate with the population-weighted rate across all included regions. An index of 120 means about 20% more recorded crimes per 1,000 residents than the overall rate.

For a district comparison, run this query in the target schema. `DISTINCT` returns each district's figures once because the mart repeats them on its detail rows.

```sql
select distinct
    ladnm,
    ladnm_crime_count,
    ladnm_crime_rate_per_1000
from fct_uk_crime_density_region
where ladnm is not null
order by ladnm_crime_rate_per_1000 desc nulls last;
```

## Run the project

Use Poetry and Python 3.11.9 or a later 3.11 release. The project pins dbt Core and the Snowflake adapter to 1.7.0. [Project dependencies](dbt-portfolio/pyproject.toml)

Configure a Snowflake target under the `portfolio` profile in `~/.dbt/profiles.yml`. Supply your account, authentication details, warehouse, role, destination database and schema. The role needs to read the four source tables and create tables in the destination schema.

Run these commands from the repository root.

```sh
cd dbt-portfolio
poetry install
cd portfolio
poetry run dbt debug
poetry run dbt run --select path:models/uk_crime
```

## Inspect missing values

The `column_null_profile` model reads `CSV_UK_CRIME` before the staging filters run. It returns one row per source column with `TOTAL_COUNT`, `NULL_COUNT` and `NULL_RATE` (a percentage rounded to two decimal places). To refresh just this table, run the following command from `dbt-portfolio/portfolio/`. [Profile model](dbt-portfolio/portfolio/models/uk_crime/quality/column_null_profile.sql)

```sh
poetry run dbt run --select column_null_profile
```

The profiler discovers columns with `adapter.get_columns_in_relation` inside the model's SQL. dbt also looks in `macros/` for reusable project macros. That directory currently contains only `.gitkeep`. [Project configuration](dbt-portfolio/portfolio/dbt_project.yml)
