"""@bruin

# TODO: Set the asset name (recommended pattern: schema.asset_name).
# - Convention in this module: use an `ingestion.` schema for raw ingestion tables.
name: ingestion.trips

# TODO: Set the asset type.
# Docs: https://getbruin.com/docs/bruin/assets/python
type: python

# TODO: Pick a Python image version (Bruin runs Python in isolated environments).
# Example: python:3.11
image: python:3.11

# TODO: Set the connection.
connection: duckdb-default

# TODO: Choose materialization (optional, but recommended).
# Bruin feature: Python materialization lets you return a DataFrame (or list[dict]) and Bruin loads it into your destination.
# This is usually the easiest way to build ingestion assets in Bruin.
# Alternative (advanced): you can skip Bruin Python materialization and write a "plain" Python asset that manually writes
# into DuckDB (or another destination) using your own client library and SQL. In that case:
# - you typically omit the `materialization:` block
# - you do NOT need a `materialize()` function; you just run Python code
# Docs: https://getbruin.com/docs/bruin/assets/python#materialization
materialization:
  # TODO: choose `table` or `view` (ingestion generally should be a table)
  type: table
  # TODO: pick a strategy.
  # suggested strategy: append
  strategy: append


@bruin"""

from __future__ import annotations

import json
import os
from datetime import datetime

import pandas as pd


BASE_URL = "https://d37ci6vzurychx.cloudfront.net/trip-data"
SUPPORTED_TAXI_TYPES = {"yellow", "green"}


def materialize() -> pd.DataFrame:
  bruin_vars_raw = os.getenv("BRUIN_VARS", "{}")
  bruin_vars = json.loads(bruin_vars_raw)
  taxi_types = bruin_vars.get("taxi_types", ["yellow"])

  if not isinstance(taxi_types, list):
    raise ValueError("taxi_types must be a list")

  taxi_types = [str(t).strip().lower() for t in taxi_types if str(t).strip()]
  invalid_taxi_types = sorted(set(taxi_types) - SUPPORTED_TAXI_TYPES)
  if invalid_taxi_types:
    raise ValueError(f"Unsupported taxi_types: {invalid_taxi_types}")

  start_date_str = os.getenv("BRUIN_START_DATE")
  end_date_str = os.getenv("BRUIN_END_DATE")

  if not start_date_str or not end_date_str:
    raise ValueError("BRUIN_START_DATE and BRUIN_END_DATE must be set")

  start_date = datetime.strptime(start_date_str, "%Y-%m-%d")
  end_date = datetime.strptime(end_date_str, "%Y-%m-%d")

  if end_date < start_date:
    raise ValueError("BRUIN_END_DATE must be greater than or equal to BRUIN_START_DATE")

  month_start = start_date.replace(day=1)
  month_end = end_date.replace(day=1)
  month_list = pd.date_range(start=month_start, end=month_end, freq="MS")

  all_frames: list[pd.DataFrame] = []

  for current_date in month_list:
    for taxi_type in taxi_types:
      year = current_date.strftime("%Y")
      month = current_date.strftime("%m")
      url = f"{BASE_URL}/{taxi_type}_tripdata_{year}-{month}.parquet"

      try:
        frame = pd.read_parquet(url)
      except Exception:
        continue

      frame["taxi_type"] = taxi_type
      frame["source_url"] = url
      all_frames.append(frame)

  if not all_frames:
    return pd.DataFrame(columns=["taxi_type", "source_url", "extracted_at"])

  final_df = pd.concat(all_frames, ignore_index=True)
  final_df["extracted_at"] = pd.Timestamp.now(tz="UTC")
  return final_df


