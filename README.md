# UK Public Safety Analytics

This dbt project combines recorded crime, population and land area in Snowflake. It calculates crimes per square kilometre and per 1,000 residents, and lets analysts compare those measures across Lower Layer Super Output Areas (LSOAs) and local authority districts.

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
