/* @bruin

# Docs:
# - Materialization: https://getbruin.com/docs/bruin/assets/materialization
# - Quality checks (built-ins): https://getbruin.com/docs/bruin/quality/available_checks
# - Custom checks: https://getbruin.com/docs/bruin/quality/custom

# TODO: Set the asset name (recommended: staging.trips).
name: staging.trips
# TODO: Set platform type.
# Docs: https://getbruin.com/docs/bruin/assets/sql
# suggested type: duckdb.sql
type: duckdb.sql

# TODO: Declare dependencies so `bruin run ... --downstream` and lineage work.
# Examples:
# depends:
#   - ingestion.trips
#   - ingestion.payment_lookup
depends:
  - ingestion.trips
  - ingestion.payment_lookup

# TODO: Choose time-based incremental processing if the dataset is naturally time-windowed.
# - This module expects you to use `time_interval` to reprocess only the requested window.
materialization:
  # What is materialization?
  # Materialization tells Bruin how to turn your SELECT query into a persisted dataset.
  # Docs: https://getbruin.com/docs/bruin/assets/materialization
  #
  # Materialization "type":
  # - table: persisted table
  # - view: persisted view (if the platform supports it)
  type: table
  # TODO: set a materialization strategy.
  # Docs: https://getbruin.com/docs/bruin/assets/materialization
  # suggested strategy: time_interval
  #
  # Incremental strategies (what does "incremental" mean?):
  # Incremental means you update only part of the destination instead of rebuilding everything every run.
  # In Bruin, this is controlled by `strategy` plus keys like `incremental_key` and `time_granularity`.
  #
  # Common strategies you can choose from (see docs for full list):
  # - create+replace (full rebuild)
  # - truncate+insert (full refresh without drop/create)
  # - append (insert new rows only)
  # - delete+insert (refresh partitions based on incremental_key values)
  # - merge (upsert based on primary key)
  # - time_interval (refresh rows within a time window)
  strategy: time_interval
  incremental_key: pickup_datetime
  time_granularity: timestamp

# TODO: Define output columns, mark primary keys, and add a few checks.
columns:
  - name: pickup_datetime
    type: timestamp
    description: Trip pickup timestamp.
    primary_key: true
    nullable: false
    checks:
      - name: not_null
  - name: dropoff_datetime
    type: timestamp
    description: Trip dropoff timestamp.
    primary_key: true
    nullable: false
    checks:
      - name: not_null
  - name: pickup_location_id
    type: integer
    description: Pickup location id.
    primary_key: true
    nullable: false
    checks:
      - name: not_null
  - name: dropoff_location_id
    type: integer
    description: Dropoff location id.
    primary_key: true
    nullable: false
    checks:
      - name: not_null
  - name: fare_amount
    type: float
    description: Fare amount in USD.
    primary_key: true
  - name: taxi_type
    type: string
    description: Taxi type from ingestion layer.
    primary_key: true
    checks:
      - name: accepted_values
        value: [yellow, green]
  - name: payment_type_id
    type: integer
    description: Payment type id from source.
  - name: payment_type_name
    type: string
    description: Payment type name from lookup table.
  - name: trip_distance
    type: float
    description: Distance of the trip in miles.
    checks:
      - name: non_negative
  - name: total_amount
    type: float
    description: Total charged amount in USD.
  - name: source_url
    type: string
    description: Source parquet URL.
  - name: extracted_at
    type: timestamp
    description: UTC extraction timestamp from ingestion.

custom_checks:
  - name: no_duplicate_trip_keys
    description: Composite trip key should be unique after deduplication.
    query: |
      SELECT COUNT(*)
      FROM (
        SELECT
          pickup_datetime,
          dropoff_datetime,
          pickup_location_id,
          dropoff_location_id,
          fare_amount,
          taxi_type,
          COUNT(*) AS row_count
        FROM staging.trips
        GROUP BY 1, 2, 3, 4, 5, 6
        HAVING COUNT(*) > 1
      ) duplicates
    value: 0

@bruin */

WITH raw_trips AS (
  SELECT
    CAST(tpep_pickup_datetime AS TIMESTAMP) AS pickup_ts,
    CAST(tpep_dropoff_datetime AS TIMESTAMP) AS dropoff_ts,
    CAST(pu_location_id AS INTEGER) AS pickup_location_id,
    CAST(do_location_id AS INTEGER) AS dropoff_location_id,
    CAST(payment_type AS INTEGER) AS payment_type_id,
    CAST(trip_distance AS DOUBLE) AS trip_distance,
    CAST(fare_amount AS DOUBLE) AS fare_amount,
    CAST(total_amount AS DOUBLE) AS total_amount,
    taxi_type,
    source_url,
    CAST(extracted_at AS TIMESTAMP) AS extracted_at
  FROM ingestion.trips
),
filtered AS (
  SELECT
    pickup_ts AS pickup_datetime,
    dropoff_ts AS dropoff_datetime,
    pickup_location_id,
    dropoff_location_id,
    payment_type_id,
    trip_distance,
    fare_amount,
    total_amount,
    taxi_type,
    source_url,
    extracted_at
  FROM raw_trips
  WHERE pickup_ts >= '{{ start_datetime }}'::TIMESTAMP
    AND pickup_ts < '{{ end_datetime }}'::TIMESTAMP
    AND pickup_ts IS NOT NULL
    AND dropoff_ts IS NOT NULL
    AND pickup_location_id IS NOT NULL
    AND dropoff_location_id IS NOT NULL
),
deduped AS (
  SELECT *
  FROM (
    SELECT
      *,
      ROW_NUMBER() OVER (
        PARTITION BY
          pickup_datetime,
          dropoff_datetime,
          pickup_location_id,
          dropoff_location_id,
          fare_amount,
          taxi_type
        ORDER BY extracted_at DESC
      ) AS row_num
    FROM filtered
  ) ranked
  WHERE row_num = 1
)
SELECT
  d.pickup_datetime,
  d.dropoff_datetime,
  d.pickup_location_id,
  d.dropoff_location_id,
  d.fare_amount,
  d.taxi_type,
  d.payment_type_id,
  COALESCE(p.payment_type_name, 'Unknown') AS payment_type_name,
  d.trip_distance,
  d.total_amount,
  d.source_url,
  d.extracted_at
FROM deduped d
LEFT JOIN ingestion.payment_lookup p
  ON d.payment_type_id = p.payment_type_id
