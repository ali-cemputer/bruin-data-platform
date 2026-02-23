# NYC Taxi Pipeline

An end-to-end ELT pipeline built with [Bruin](https://getbruin.com) that ingests NYC taxi trip data, transforms it, and produces aggregated reports — all running locally on DuckDB.

## What is Bruin?

Bruin is an open-source, CLI-first data platform that combines ingestion, transformation, orchestration, and quality checks in a single tool. Think of it as Airbyte + dbt + Airflow in one.

## Pipeline Structure

```
pipeline/
└── assets/
    ├── ingestion/
    │   ├── trips.py                  # Fetches monthly Parquet files from NYC TLC
    │   ├── payment_lookup.asset.yml  # Seed: loads payment type lookup CSV
    │   └── requirements.txt
    ├── staging/
    │   └── trips.sql                 # Cleans and deduplicates raw trips
    └── reports/
        └── trips_report.sql          # Aggregates trips by date, type, payment
```

## Quickstart

**1. Install Bruin CLI**
```bash
curl -LsSf https://getbruin.com/install/cli | sh
```

**2. Validate the pipeline**
```bash
bruin validate pipeline/pipeline.yml
```

**3. Run the full pipeline**
```bash
bruin run pipeline/pipeline.yml --full-refresh
```

## Configuration

- **`.bruin.yml`** — environments and connections (local DuckDB by default)
- **`pipeline/pipeline.yml`** — schedule (`daily`), start date, and variables (e.g. `taxi_types: ["yellow"]`)

## Key Commands

| Command | Purpose |
|---|---|
| `bruin validate <path>` | Check for errors without running |
| `bruin run <path>` | Execute pipeline |
| `bruin run --full-refresh` | Rebuild all tables from scratch |
| `bruin run --only checks` | Run quality checks only |
| `bruin lineage <path>` | View asset dependencies |

## Resources

- [Bruin Docs](https://getbruin.com/docs/bruin/)
- [Bruin Community Slack](https://join.slack.com/t/bruindatacommunity/shared_invite/zt-3oaskee9f-YbvwEEdMgQ1elmKzqmIHTg)
- [Bruin Cloud](https://cloud.getbruin.com/register) — deploy and schedule pipelines (free tier available)