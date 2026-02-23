/* @bruin

# Docs:
# - SQL assets: https://getbruin.com/docs/bruin/assets/sql
# - Materialization: https://getbruin.com/docs/bruin/assets/materialization
# - Quality checks: https://getbruin.com/docs/bruin/quality/available_checks

name: reports.trips_report

type: duckdb.sql

depends:
  - staging.trips

materialization:
  type: table
  strategy: time_interval
  incremental_key: pickup_date
  time_granularity: date

columns:
  - name: pickup_date
    type: date
    description: Pickup date (UTC day) for aggregation.
    primary_key: true
    checks:
      - name: not_null
  - name: taxi_type
    type: string
    description: Taxi type dimension.
    primary_key: true
    checks:
      - name: accepted_values
        value: [yellow, green]
  - name: payment_type_name
    type: string
    description: Payment type name dimension.
    primary_key: true
    checks:
      - name: not_null
  - name: trip_count
    type: integer
    description: Number of trips.
    checks:
      - name: non_negative
  - name: total_fare_amount
    type: float
    description: Sum of fare amount in USD.
  - name: total_amount_sum
    type: float
    description: Sum of total amount in USD.
  - name: total_distance
    type: float
    description: Sum of trip distance in miles.
    checks:
      - name: non_negative
  - name: avg_fare_amount
    type: float
    description: Average fare amount in USD.

@bruin */

-- Purpose of reports:
-- - Aggregate staging data for dashboards and analytics
-- Required Bruin concepts:
-- - Filter using `{{ start_datetime }}` / `{{ end_datetime }}` for incremental runs
-- - GROUP BY your dimension + date columns

SELECT
  CAST(pickup_datetime AS DATE) AS pickup_date,
  taxi_type,
  payment_type_name,
  COUNT(*) AS trip_count,
  SUM(fare_amount) AS total_fare_amount,
  SUM(total_amount) AS total_amount_sum,
  SUM(trip_distance) AS total_distance,
  AVG(fare_amount) AS avg_fare_amount
FROM staging.trips
WHERE pickup_datetime >= '{{ start_datetime }}'::TIMESTAMP
  AND pickup_datetime < '{{ end_datetime }}'::TIMESTAMP
GROUP BY 1, 2, 3
