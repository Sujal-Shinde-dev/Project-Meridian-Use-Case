# Project-Meridian-Use-Case

**Package 11:** Meridian Bakehouse Voice (`samples.bakehouse` | Advanced theme: Unstructured text)
**Catalog:** `meridian_t11` | **CLI Profile:** `meridian` | **Warehouse:** `Serverless Starter Warehouse` (`4631b344d98c05a7`, `dbsql_version: 2026.49`)

## Phase 0 Workspace & Deviations

- **Initial Setup Completed:** Created catalog `meridian_t11` with schemas `landing`, `bronze`, `silver`, `gold`, `gov`, and `ops`, plus Managed Volume `meridian_t11.landing.raw_files`. Created groups `t11_admins` and `t11_pii_readers`; assigned my user to `t11_admins` only. Evidence screenshot: [`evidence/p0_catalog_schemas_volume.png`](evidence/p0_catalog_schemas_volume.png).
- **Previews Page on Free Edition:** The self-service Previews toggle page referenced in Phase 0 Step 2 is not exposed in the Databricks Free Edition workspace UI or user dropdown menu, as preview enablement is managed centrally by Databricks on Free Edition. Verified via the Databricks CLI/API and SQL Warehouse that all three mandatory features are active by default:
  - **Visual Data Prep (Lakeflow Designer):** Enabled via workspace flags `lf_pipelines_auth` (*Lakeflow Pipelines Editor*), `expanded_consumer_entitlement_policy_for_workspace` (grants creating/editing Visual Data Prep assets), `lakeflow_new_jobs_ui`, and `dabs_visual_edit` (all `true`).
  - **Governed Tags:** Confirmed live via `databricks tag-policies list-tag-policies` (**124** active governed tag policies returned), with `tag_propagation_workspace`, `metadata_automations`, `dc_custom_tags`, and `abac_on_views` all `true`.
  - **Metric Views:** Confirmed live end-to-end by creating a temporary YAML metric view (`version: 1.1`, `WITH METRICS LANGUAGE YAML`) over `samples.nyctaxi.trips`, querying it with `MEASURE()`, and dropping it immediately afterward; `enable_dlmv_aibi` and `publish_metric_view_to_powerbi` are also `true`.
- **AI Sentiment Function Check (Package 11):** Verified live in both SQL Editor and CLI that `ai_analyze_sentiment()` is available and works on Free Edition (e.g. `ai_analyze_sentiment('The sourdough croissant was fresh and delicious!')` returned `positive`).
- **Workspace Git Folder:** The repo is connected as a Databricks Git folder. Work happens on the `dev` branch; `main` receives the finished project at the end.

## Phase 0 Data Profile (`samples.bakehouse`)

### Verified Schemas (`DESCRIBE TABLE`)

| Source Table | Columns & Types |
|---|---|
| `samples.bakehouse.media_customer_reviews` | `review` (`string`), `franchiseID` (`bigint`), `review_date` (`timestamp`), `new_id` (`int`) |
| `samples.bakehouse.sales_franchises` | `franchiseID` (`bigint`), `name` (`string`), `city` (`string`), `district` (`string`), `zipcode` (`string`), `country` (`string`), `size` (`string`), `longitude` (`double`), `latitude` (`double`), `supplierID` (`bigint`) |
| `samples.bakehouse.sales_suppliers` | `supplierID` (`bigint`), `name` (`string`), `ingredient` (`string`), `continent` (`string`), `city` (`string`), `district` (`string`), `size` (`string`), `longitude` (`double`), `latitude` (`double`), `approved` (`string`) |
| `samples.bakehouse.sales_transactions` | `transactionID` (`bigint`), `customerID` (`bigint`), `franchiseID` (`bigint`), `dateTime` (`timestamp`), `product` (`string`), `quantity` (`bigint`), `unitPrice` (`bigint`), `totalPrice` (`bigint`), `paymentMethod` (`string`), `cardNumber` (`bigint`) |

### Profiling Summary

| Table | Rows | Distinct PK (Range) | Date Range | Key Data-Quality & Distribution Findings |
|---|---|---|---|---|
| `media_customer_reviews` | **204** | `new_id`: 204 (`1`–`204`) | `2024-05-20` to `2024-05-31` | 0 null PK/FK/date, 0 empty/null `review`, **12 duplicate `review` text strings**, 48 distinct `franchiseID`, length min/avg/max = `310` / `657.5` / `1455` chars. |
| `sales_franchises` | **48** | `franchiseID`: 48 (`3000000`–`3000047`) | N/A | 0 nulls across all checked columns. 9 countries: Japan (20), US (16), Australia (6), Canada (1), France (1), Germany (1), Italy (1), Netherlands (1), Sweden (1). Sizes: `S`, `M`, `L`, `XL`, `XXL`. **48 distinct `supplierID` (`4000000`–`4000047`).** |
| `sales_suppliers` | **27** | `supplierID`: 27 (`4000000`–`4000026`) | N/A | 0 nulls across all checked columns. `approved` is **`"Y"` for all 27 rows** (no `"N"` in source). 6 continents: Asia (11), Europe (5), South America (4), Africa (3), North America (3), Central America (1). |
| `sales_transactions` | **3,333** | `transactionID`: 3,333 (`1000000`–`1003332`) | `2024-05-01` to `2024-05-17` | 0 nulls across all columns, 0 negative `totalPrice`. Gross revenue: `66,471`. 300 customers, 48 franchises, 6 products, 3 payment methods (`amex`, `mastercard`, `visa`). Aggregates to **48 franchise-month rows** (May 2024 only). |

### Referential Integrity & Profiling Callouts

- **Orphan Franchise → Supplier Foreign Keys:** **21 of 48 franchises (43.75%)** carry `supplierID` values `4000027`–`4000047` with **no matching row** in `samples.bakehouse.sales_suppliers` (`4000000`–`4000026`). Gold joins to `dim_suppliers` must use `LEFT JOIN` (never `INNER JOIN`) so those franchises and their revenue/reviews are not silently dropped.
- **Reviews & Transactions → Franchise FKs:** 0 orphan `franchiseID` rows in either `media_customer_reviews` or `sales_transactions`.
- **Single-Month Source Window (Non-Overlapping Dates):** All transactions occur in `2024-05-01`–`2024-05-17`, and all reviews occur in `2024-05-20`–`2024-05-31`. This limits raw month-on-month comparisons unless the landing simulator shifts or spans multiple synthetic months, and must be called out as a caveat in sentiment-vs-revenue correlation analysis.
- **No Pre-Existing `approved = 'N'` Suppliers:** Because all 27 source suppliers start as `approved = 'Y'`, the Phase 2 SCD Type 2 drill must flip `approved` across at least **two** change batches to produce `> 2` historical versions.
- **Extra PII in Raw Transactions:** `sales_transactions` includes `cardNumber` and `customerID`; neither should flow into the aggregated franchise-month revenue feed in Bronze/Silver/Gold.

## Phase 0 Design Note (Package 11: Meridian Bakehouse Voice)

- **Bronze / Silver Entities & Role:**
  - `media_customer_reviews` — **Fact** (raw grain: 1 row per `new_id` review).
  - `sales_transactions` (aggregated per `franchiseID` + month) — **Second fact source** (grain: 1 row per `franchiseID` × `year_month`).
  - `sales_franchises` — **Dimension** (grain: 1 row per `franchiseID`).
  - `sales_suppliers` — **Dimension, SCD Type 2** (grain: 1 row per `supplierID` × effective version window, tracking changes to `approved` across ≥2 change batches).
- **Gold Star Schema** (built in Phase 3):
  - `gold.fct_reviews` — grain: 1 row per customer review (`new_id`), enriched with text quality/length/keyword features, `ai_analyze_sentiment()` score, `country` (row-filter dimension), and **point-in-time** join to the `dim_suppliers` version valid on `reporting_date`.
  - `gold.fct_franchise_monthly_revenue` — grain: 1 row per `franchiseID` × `reporting_month`, carrying `country` (row-filter dimension) and point-in-time join to `dim_suppliers` valid for that period.
  - `gold.dim_franchises` — grain: 1 row per `franchiseID` (`country` as row-filter dimension; `latitude`/`longitude` masked).
  - `gold.dim_suppliers` — SCD Type 2 conformed dimension (`valid_from`, `valid_to`, `is_current`).
  - `gold.vdp_monthly_franchise_reviews` — Visual data prep output answering: *Monthly review count per franchise with month-on-month change*.
- **Row-Filter Dimension:** `country` (Franchise country) on Gold facts and `dim_franchises`, backed by an entitlement mapping table in `meridian_t11.gov`.
- **Sensitive Columns to Mask:**
  - `review` (free text — full/partial redaction for non-`t11_pii_readers` / non-CX readers, **and must remain masked in Genie Agent answers**).
  - `latitude` and `longitude` (franchise location coordinates — rounded or redacted for unauthorized readers).
  - *(Note: `cardNumber` and `customerID` exist in source `sales_transactions` only and are excluded by the monthly franchise aggregation before landing.)*
- **Metric View KPIs (`gold.mv_bakehouse_voice`):**
  1. Reviews per franchise
  2. Review trend (over time)
  3. Sentiment score (derived from `ai_analyze_sentiment()`, with documented fallback/caveats)
  4. Approved-supplier share (ratio of sums over reviews with a known supplier, shown together with supplier coverage because 21 supplier IDs are unmatched)
  5. Revenue per review (ratio of sums across franchise-month revenue and reviews)
- **Advanced Challenges Plan:**
  1. **Text processing in Silver:** Cleanse whitespace/formatting, flag empty and duplicate reviews (`12` duplicate strings exist already in raw data), derive character/word length and keyword features.
  2. **Sentiment scoring:** Use Databricks built-in `ai_analyze_sentiment()` (confirmed active on Free Edition); monitor daily quota on small batches and document keyword fallback if quota becomes constrained.
  3. **Sentiment vs. revenue correlation:** Correlate aggregated sentiment against monthly franchise revenue and explicitly state caveats: small sample (`204` reviews, `48` franchises), single-month window (May 2024), non-overlapping timestamps (`sales_transactions` May 1–17 vs. `media_customer_reviews` May 20–31), and correlation ≠ causation.

## Phase 0 System Tables Readability Check

All 16 key Phase 7 system tables were tested directly with `SELECT COUNT(*)` on `Serverless Starter Warehouse` (`4631b344d98c05a7`). **Every table is readable (no `PERMISSION_DENIED` errors)**; tables with `0` rows simply have no jobs/pipelines/predictive-optimization runs yet:

| System Table | Readable? | Row Count (Phase 0) | Phase 7 Purpose |
|---|---|---|---|
| `system.billing.usage` | Yes | 119 | Compute consumption / DBU usage |
| `system.billing.list_prices` | Yes | 933 | Estimated cost lookup |
| `system.query.history` | Yes | 118 | Slow / failed SQL queries |
| `system.access.audit` | Yes | 6,939 | Access & governance audit trail |
| `system.access.table_lineage` | Yes | 38 | Table-level lineage |
| `system.access.column_lineage` | Yes | 118 | Column-level lineage |
| `system.compute.warehouses` | Yes | 1 | Warehouse inventory/config |
| `system.tags.governed_tags` | Yes | 117 | Governed tag metadata |
| `system.lakeflow.jobs` | Yes | 0 | Job inventory *(populated in Phase 5+)* |
| `system.lakeflow.job_run_timeline` | Yes | 0 | Last run status & duration |
| `system.lakeflow.job_task_run_timeline` | Yes | 0 | Slowest task breakdown |
| `system.lakeflow.pipelines` | Yes | 0 | Pipeline inventory *(populated in Phase 1+)* |
| `system.lakeflow.pipeline_update_timeline` | Yes | 0 | Pipeline update durations |
| `system.lakeflow.pipeline_events` | Yes | 0 | Pipeline events / expectation logs |
| `system.lakeflow_pipeline_events_preview.pipeline_events` | Yes | 0 | Preview pipeline events table |
| `system.storage.predictive_optimization_operations_history` | Yes | 0 | Storage optimization history |

## Phase 0 Sources & References

- Project Meridian Trainee Brief (v1.0, October 2026) & Package 11 Assignment Sheet (`samples.bakehouse`).
- Verified workspace metadata and profiling queries executed on `2026-12-29` against `https://dbc-20f83faf-a468.cloud.databricks.com`.

## Phase 1 Landing and Bronze

- **Landing Simulator:** [`src/notebooks/landing_simulator.ipynb`](src/notebooks/landing_simulator.ipynb) (parameterized with `catalog`, `batch_num`, `rows_per_batch`). `batch_num` defaults to `auto`, which lands the next missing batch; a job can also pass `1`-`3`. Entities already landed for a batch are skipped, so a rerun cannot create duplicate files. Lands dimensions once in `batch_001` and splits facts into 3 disjoint batches with 3 injected bad rows per fact batch (null key, invalid value, duplicate). Excludes `cardNumber` and `customerID` PII by aggregating `sales_transactions` pre-landing.
- **Lakeflow Spark Declarative Pipeline:** `meridian_t11_pipeline` (`6382683d-6ced-44bf-9cac-2893fcad427c`, serverless, triggered, event log at `meridian_t11.ops.pipeline_event_log`). Source notebooks in `src/pipeline/` (SQL for Bronze, Silver and ops, PySpark for Gold): `bronze/reviews.ipynb`, `bronze/franchise_monthly_revenue.ipynb`, `bronze/franchises.ipynb`, `bronze/suppliers.ipynb`. Every Bronze table preserves raw business columns and appends `_source_file`, `_ingested_at`, and `_batch_num`.
- **Verified Volume Batches & Bronze Row Counts:**

| Bronze Table | Volume Batches | Rows per `_batch_num` | Total |
|---|---|---|---|
| `meridian_t11.bronze.reviews` | `batch_001`, `batch_002`, `batch_003` | `1`: 71 · `2`: 71 · `3`: 71 *(68 valid + 3 bad each)* | **213** |
| `meridian_t11.bronze.franchise_monthly_revenue` | `batch_001`, `batch_002`, `batch_003` | `1`: 51 · `2`: 51 · `3`: 51 *(48 valid + 3 bad each)* | **153** |
| `meridian_t11.bronze.franchises` | `batch_001` *(once)* | `1`: 48 | **48** |
| `meridian_t11.bronze.suppliers` | `batch_001` *(initial)*, `batch_002`, `batch_003` *(changes)* | `1`: 27 · `2`: 4 · `3`: 4 | **35** |

- **Incremental Append-Only & Time-Travel Proof (`meridian_t11.bronze.reviews`):**
  - `DESCRIBE HISTORY`: versions `2` (`epochId: 0`), `3` (`epochId: 1`), and `4` (`epochId: 2`) are all `STREAMING UPDATE` (`outputMode: Append`, `isBlindAppend: true`), each adding `1` file and **71** rows.
  - Time travel: `VERSION AS OF 0` → `0` rows · `VERSION AS OF 1` → `0` rows · `VERSION AS OF 2` → **71** rows · current (`v4`) → **213** rows.
- **Design Deviation — Reporting Month for MoM Change (Package 11):** Because all raw `media_customer_reviews` rows fall in May 2024 only (`2024-05-20` to `2024-05-31`), raw month-on-month change has only one month (`NULL` delta). Rather than mutating raw Bronze dates, Phase 1 Bronze retains untouched source timestamps, and **Phase 2 Silver** adds a derived `reporting_date = add_months(review_date, _batch_num - 3)` (`batch 1 → 2024-03`, `batch 2 → 2024-04`, `batch 3 → 2024-05`). Across the 3 batches, **20 franchises appear in all 3 months** (e.g. `3000012`: `1 → 3 → 2`), enabling meaningful non-null MoM change in Visual Data Prep.
- **Revenue Reload (Phase 2):** Revenue was first landed as 16 franchises per batch (19 rows each, 57 in total), which gave every franchise only one month. It was re-landed so each batch holds a third of every franchise's transactions, and only `bronze.franchise_monthly_revenue` was fully refreshed (57 → 153 rows). `bronze.reviews` was not touched, so its three incremental loads above still stand. `p1_pipeline_graph.jpg` shows the original 19-row load; [`evidence/p2_pipeline_graph.png`](evidence/p2_pipeline_graph.png) shows the current pipeline.
- **Evidence Saved:** [`evidence/p1_volume_batches.png`](evidence/p1_volume_batches.png), [`evidence/p1_pipeline_graph.jpg`](evidence/p1_pipeline_graph.jpg), [`evidence/p1_delta_history.png`](evidence/p1_delta_history.png), [`evidence/p1_time_travel.png`](evidence/p1_time_travel.png).

## Phase 2 Silver Contract & Design

- **Folder Layout (Single SDP Pipeline `meridian_t11_pipeline`):** `src/pipeline/bronze/`, `src/pipeline/silver/`, `src/pipeline/ops/`, `src/pipeline/gold/` — all picked up automatically by the pipeline glob `pipeline/**`.
- **Naming & Column Conventions:** `snake_case` business-friendly names in Silver (e.g., `new_id` → `review_id`, `franchiseID` → `franchise_id`, `zipcode` → `postal_code`, `approved` → `is_approved`). Lineage columns (`_batch_num`, `_source_file`, `_ingested_at`) retained for traceability.
- **Data Types:** IDs cast to `INT`/`BIGINT`; timestamps to `TIMESTAMP`; reporting dates to `DATE`/`STRING` (`yyyy-MM`); coordinates to `DOUBLE`; revenue to `DECIMAL(12,2)`; flags to `BOOLEAN`.
- **Uniqueness & Deduplication:**
  - `silver.reviews`: guaranteed **1 row per `review_id`** (earliest `_batch_num`, `_ingested_at` kept). Raw duplicate *review text* across different `review_id`s is flagged via `is_duplicate_text` rather than deleted.
  - `silver.franchise_monthly_revenue`: guaranteed **1 row per `(franchise_id, reporting_month)`**. `revenue_month` keeps the untouched source month (`2024-05`); `reporting_month` uses the same batch-to-month rule as reviews (`batch 1 → 2024-03`, `batch 2 → 2024-04`, `batch 3 → 2024-05`), so both facts cover the same months. The simulator lands a disjoint third of each franchise's transactions per batch (`pmod(transactionID, 3)`). The monthly revenue trend is therefore synthetic; only the total is real.
  - `silver.franchises`: guaranteed **1 row per `franchise_id`**.
  - `silver.suppliers`: **1 active row per `supplier_id`** (`__END_AT IS NULL`), full history preserved as SCD Type 2.
- **Data Quality Expectations & Justified Actions:**
  - `silver.reviews`: `valid_review_id` (`DROP ROW` — no PK), `non_empty_review_text` (`DROP ROW` — corrupts sentiment/length KPIs), `valid_franchise_id` (`DROP ROW` — breaks country row filter & join), `sentiment_scored` (`WARN` — keeps the review when the AI function returns no result), `reasonable_review_date` (`WARN` — tracks anomalies without losing feedback).
  - `silver.franchise_monthly_revenue`: `valid_franchise_id` (`DROP ROW`), `non_negative_revenue` (`DROP ROW`), `positive_tx_count` (`DROP ROW`), `valid_revenue_month` (`WARN`).
  - `silver.franchises`: `valid_franchise_id` (`FAIL UPDATE` — dimension integrity is critical), `valid_country` (`WARN`).
- **Quarantine & Reconciliation (`meridian_t11.ops`):** Every dropped and duplicate fact row is captured with `quarantine_reason` in `ops.quarantine_reviews` and `ops.quarantine_franchise_monthly_revenue`, reconciling `Bronze = Silver + Quarantine`.
- **History / SCD Type 2 Rule:** `silver.suppliers` uses `AUTO CDC INTO ... STORED AS SCD TYPE 2 TRACK HISTORY ON is_approved`, sequenced by `effective_at` (`2024-03-01` for `batch_001`, `2024-04-01` for `batch_002`, `2024-05-01` for `batch_003`) to enable exact point-in-time joins (`__START_AT`, `__END_AT`) and demonstrate **>2 versions** (`4000000`–`4000001`: `true → false → true`).
- **Package 11 Advanced Challenges (Silver):** Text cleansing, empty/duplicate-text flags, char/word counts, bakery/CX keyword array (`mentioned_keywords`), and Databricks `ai_analyze_sentiment()`. Scoring runs in the private streaming table `silver_review_sentiment`, so each landed row is scored once and later updates score only new rows (a full refresh of that table rescores everything). Results are stored as `sentiment_label` and numeric `sentiment_score` (`positive` = `+1.0`, `neutral`/`mixed` = `0.0`, `negative` = `-1.0`). If the AI function returns nothing, both stay `NULL` and are never counted as neutral.

## Phase 2 Results

**Reconciliation (Bronze = Silver + Quarantine)** — [`evidence/p2_reconciliation.png`](evidence/p2_reconciliation.png)

| Entity | Bronze | Silver | Quarantine | Quarantine reasons |
|---|---|---|---|---|
| Reviews | 213 | 204 | 9 | 3 null ID, 3 empty text, 3 duplicate ID |
| Franchise monthly revenue | 153 | 144 | 9 | 3 null franchise, 3 negative revenue, 3 duplicate |

- **Expectations** ([`evidence/p2_expectations.png`](evidence/p2_expectations.png)): 11 checks in the latest update. The only failures are the bad rows the simulator injects. Duplicates are removed by the deduplication step, so they appear in quarantine rather than as expectation failures.
- **Revenue by reporting month:** 48 franchises in each month; `22,167` (March), `21,366` (April), `22,938` (May). The total of `66,471` matches the source.
- **Sentiment:** 85 negative, 73 mixed, 46 positive, 0 not scored. Two consecutive updates scored 207 rows and then 0, which shows reviews are not rescored. The 207 are 204 reviews plus the 3 injected duplicates.
- **Supplier history** ([`evidence/p2_scd2_supplier_history.png`](evidence/p2_scd2_supplier_history.png)): 35 versions of 27 suppliers. Two suppliers have three versions and four have two.

### Visual data prep

`vdp_monthly_franchise_reviews.designer.ipynb` answers *Monthly review count per franchise with month-on-month change* and writes `gold.vdp_monthly_franchise_reviews`.

- **Operators:** source, filter, aggregate, join, multi-row formula, sort, select and output.
- **Parameter:** `min_reporting_month` (default `2024-01`) sets the first month included.
- **Months without reviews:** every franchise is paired with every month, so a missing month counts as 0 and `mom_change` always compares neighbouring months.
- **Result:** 144 rows (48 franchises × 3 months) covering all 204 reviews. `mom_change` is `NULL` only for March, which has no earlier month. All rows were checked against `silver.reviews`.
- **Evidence:** [`evidence/p2_vdp_canvas.png`](evidence/p2_vdp_canvas.png), [`evidence/p2_vdp_output_table.png`](evidence/p2_vdp_output_table.png).
- **Job:** the visual data prep runs as a task of `meridian_t11_job` (see Phase 5).

**Generated code.** Lakeflow Designer saves each box as settings plus generated Python. This excerpt is from the box "Compute previous month and MoM change", shortened to the `mom_change` formula:

```python
config = {
    "formulas": [
        {
            "type": "delta",
            "target": "mom_change",
            "source": "monthly_review_count",
            "offset": 1,
            "partition_by": ["franchise_id"],
            "order_by": [{"column": "reporting_month", "direction": "asc"}]
        }
    ]
}
```

The generated function behind the `delta` type uses a window over each franchise, ordered by month, and subtracts the previous row:

```python
previous = F.lag(F.col(source), offset).over(window)
return df.withColumn(target, F.col(source) - previous)
```

### Official documentation used

- [Free Edition limitations](https://docs.databricks.com/aws/en/getting-started/free-edition-limitations)
- [`ai_analyze_sentiment` function](https://docs.databricks.com/aws/en/sql/language-manual/functions/ai_analyze_sentiment)
- [`CREATE STREAMING TABLE`](https://docs.databricks.com/aws/en/sql/language-manual/sql-ref-syntax-ddl-create-streaming-table)
- [Use parameters in Lakeflow Designer](https://docs.databricks.com/aws/en/designer/parameters)
- [Built-in operators in Lakeflow Designer](https://docs.databricks.com/aws/en/designer/built-in-operators)

## Phase 3 Gold and Metric View

The Gold tables are PySpark notebooks in [`src/pipeline/gold/`](src/pipeline/gold). They run in the same pipeline as Bronze and Silver, so one update builds all three layers ([`evidence/p3_pipeline_graph.png`](evidence/p3_pipeline_graph.png)). Every table comment states the grain, and every column has a description.

### Star schema

```mermaid
erDiagram
    dim_franchises ||--o{ fct_reviews : franchise_id
    dim_suppliers |o--o{ fct_reviews : supplier_key
    dim_franchises ||--o{ fct_franchise_monthly_revenue : franchise_id
    dim_suppliers |o--o{ fct_franchise_monthly_revenue : supplier_key

    dim_franchises {
        bigint franchise_id PK
        string franchise_name
        string country
        string store_size
        bigint supplier_id
    }
    dim_suppliers {
        string supplier_key PK
        bigint supplier_id
        boolean is_approved
        date valid_from
        date valid_to
    }
    fct_reviews {
        int review_id PK
        bigint franchise_id FK
        string supplier_key FK
        string country
        date reporting_month
        decimal sentiment_score
        boolean is_supplier_approved
    }
    fct_franchise_monthly_revenue {
        bigint franchise_id PK, FK
        date reporting_month PK
        string supplier_key FK
        string country
        decimal total_revenue
        bigint review_count
    }
```

The diagram shows the main columns only.

| Table | Grain | Rows |
|---|---|---|
| `gold.dim_franchises` | 1 row per franchise | 48 |
| `gold.dim_suppliers` | 1 row per supplier version | 35 |
| `gold.fct_reviews` | 1 row per customer review | 204 |
| `gold.fct_franchise_monthly_revenue` | 1 row per franchise per reporting month | 144 |

### Design decisions

- **Conformed dimensions:** both facts use the same `dim_franchises` and `dim_suppliers`. Both also carry `country` for the Phase 4 row filter.
- **Point-in-time join:** each review gets the supplier version valid on its `reporting_date`. For 20 reviews this gives a different approval status from the supplier's current one.
- **Unknown suppliers:** 21 franchises point to suppliers that are not in the source. `LEFT JOIN` keeps their 63 reviews with an empty `supplier_key`.
- **No repeated revenue:** reviews are totalled per franchise and month before they are joined to revenue.

### Metric view

[`src/metric_views/mv_bakehouse_voice.ipynb`](src/metric_views/mv_bakehouse_voice.ipynb) defines `gold.mv_bakehouse_voice` over the monthly fact ([`evidence/p3_metric_view.png`](evidence/p3_metric_view.png)). It can be sliced by `reporting_month`, `country`, `franchise_name` and `store_size`. Every ratio is a sum divided by a sum or by a distinct count, so it stays correct at any level.

| Measure | Formula | Result |
|---|---|---|
| `total_reviews` | Number of reviews (by month, this is the review trend) | 204 |
| `reviews_per_franchise` | Reviews / franchises | 4.25 |
| `sentiment_score` | Sum of scores / scored reviews (-1 to 1) | -0.19 |
| `approved_supplier_share` | Reviews with an approved supplier / reviews with a known supplier | 88.7% |
| `supplier_coverage` | Reviews with a known supplier / all reviews | 69.1% |
| `revenue_per_review` | Revenue / reviews | 325.84 |

`approved_supplier_share` leaves out reviews with an unknown supplier, because counting them as not approved would be a guess. Read it together with `supplier_coverage`.

### KPI reconciliation

The first query in [`src/metric_views/kpi_checks.ipynb`](src/metric_views/kpi_checks.ipynb) compares the metric view with `gold.fct_reviews` ([`evidence/p3_kpi_reconciliation.png`](evidence/p3_kpi_reconciliation.png)).

| Month | Reviews (view / fact) | Sentiment (view / fact) | Result |
|---|---|---|---|
| 2024-03 | 68 / 68 | -0.2794 / -0.2794 | MATCH |
| 2024-04 | 68 / 68 | -0.2059 / -0.2059 | MATCH |
| 2024-05 | 68 / 68 | -0.0882 / -0.0882 | MATCH |

### Sentiment and revenue

Across 48 franchises the correlation between average sentiment and total revenue is **0.097**, so there is no clear link ([`evidence/p3_sentiment_revenue_correlation.png`](evidence/p3_sentiment_revenue_correlation.png)).

- **Small sample:** there are only 4.25 reviews per franchise on average.
- **Different dates:** in the source, sales cover 1-17 May 2024 and reviews cover 20-31 May 2024.
- **Synthetic months:** the reporting months come from the landing batches, so the monthly trends are not real trends. The correlation uses franchise totals, which the batches do not change.
- **Correlation is not cause:** even a strong link would not prove that sentiment drives revenue.

### Phase 3 documentation used

- [`materialized_view` in pipeline Python](https://docs.databricks.com/aws/en/ldp/developer/ldp-python-ref-materialized-view)
- [Configure a pipeline](https://docs.databricks.com/aws/en/ldp/configure-pipeline)
- [Metric view YAML reference](https://docs.databricks.com/aws/en/uc-semantics/metric-views/yaml-reference)

## Phase 4 Governance

The SQL notebooks are in [`src/governance/`](src/governance), numbered in the order they run. File 2 runs before the pipeline because the Gold tables use its functions. File 3 runs after it.

### Security model

| Reader | Rows | Review text | Latitude and longitude |
|---|---|---|---|
| In `t11_admins` | All countries | Hidden | Rounded |
| Listed in `gov.country_entitlements` | Only the listed countries | Hidden | Rounded |
| Not listed | None | None | None |
| Also in `t11_pii_readers` | Same rows as above | Real text | Exact |

Being an admin does not unlock sensitive columns. Consumers (`account users`) can read Gold only. `gold.dim_suppliers` has no country, so it has no row filter.

### Governed tags

| Tag | Allowed values | Applied to |
|---|---|---|
| `medallion_layer` | landing, bronze, silver, gold, support | All 6 schemas |
| `sensitivity` | public, internal, restricted | 10 sensitive columns |
| `pii_type` | free_text, location | The same 10 columns |

Evidence: [`evidence/p4_governed_tags.png`](evidence/p4_governed_tags.png).

### Controls

| Control | Function | Applied to |
|---|---|---|
| Row filter | `gov.country_filter` | `fct_reviews`, `fct_franchise_monthly_revenue`, `dim_franchises` |
| Mask, full redaction | `gov.mask_review_text` | `fct_reviews.review_text` |
| Mask, partial (1 decimal, about 11 km) | `gov.mask_location` | `dim_franchises.latitude`, `dim_franchises.longitude` |

- **Attached in the pipeline code:** Gold tables are owned by the pipeline, so the filter and masks are part of each table definition instead of being added with `ALTER TABLE`.
- **No silent row loss:** a pipeline refresh runs as its owner. If the facts read filtered Gold tables, an owner with limited access would lose rows without an error. Both facts therefore read from Silver, which has no filter.
- **Bronze, Silver and quarantine are not masked:** the pipeline needs the original values. Consumers have no access to these layers.
- **Visual data prep table:** `gold.vdp_monthly_franchise_reviews` has no row filter, so it is not shared with consumers.

### Test results

The same queries were run before and after each change.

| Change | Result | Evidence |
|---|---|---|
| Join `t11_pii_readers` | Text changes from hidden to real, locations from rounded to exact | [before](evidence/p4_masks_before.png), [after](evidence/p4_masks_after.png) |
| Leave `t11_admins` | 9 countries and 204 reviews become 2 countries and 117 reviews | [before](evidence/p4_row_filter_before.png), [after](evidence/p4_row_filter_after.png) |
| Remove Australia from the entitlement table | Only Japan is left | No screenshot |

After leaving `t11_admins`, the metric view, the monthly fact and `dim_franchises` also showed only the 2 entitled countries.

**Audit** ([`evidence/p4_audit.png`](evidence/p4_audit.png)): 10 columns are tagged as restricted, with no failures. The 3 Gold columns are masked, and the other 7 are in layers that consumers cannot access.

### Phase 4 documentation used

- [Create and manage governed tags](https://docs.databricks.com/aws/en/admin/governed-tags/manage-governed-tags)
- [Row filters and column masks](https://docs.databricks.com/aws/en/data-governance/unity-catalog/filters-and-masks/)
- [Unity Catalog with pipelines](https://docs.databricks.com/aws/en/ldp/unity-catalog)

## Phase 5 Bundle and Job

One bundle deploys the project and one job runs it.

| File | Contents |
|---|---|
| [`databricks.yml`](databricks.yml) | Variables (`trainee`, `catalog`, `warehouse_id`) and the `dev` and `prod` targets |
| [`resources/schemas.yml`](resources/schemas.yml) | 6 schemas and the `raw_files` volume |
| [`resources/pipeline.yml`](resources/pipeline.yml) | `meridian_t11_pipeline` |
| [`resources/job.yml`](resources/job.yml) | `meridian_t11_job` |
| [`resources/dashboards.yml`](resources/dashboards.yml) | The two dashboards (Phases 6 and 7) |
| [`resources/alerts.yml`](resources/alerts.yml) | The SQL alert for failed job runs (Phase 7) |

### Deploy and run

```
databricks bundle validate -t dev
databricks bundle deploy -t dev
databricks bundle run meridian_job -t dev
```

Three things are done once, before the first run:

- Create the catalog and the groups `t11_admins` and `t11_pii_readers`.
- Run `src/governance/1_create_governed_tags`. Governed tags belong to the account, and `CREATE GOVERNED TAG` has no `IF NOT EXISTS`, so it is not part of the job.
- If the schemas, volume and pipeline already exist, link them with `databricks bundle deployment bind`.

### Job

`governance_setup` → `land_files` → `land_supplier_changes` → `run_pipeline` → `metric_view` and `visual_data_prep` → `tags_and_grants` → `quality_gate`

- **Concurrency:** at most 2 tasks run at the same time, below the limit of 5.
- **Parameters:** `batch_num` is `auto` (the next missing batch) or `1` to `3`. `min_rows` is the fewest rows the quality gate accepts in a Gold table.
- **Schedule:** every day at 06:00 India time. It is paused in `dev` and active in `prod`.
- **Failure notification:** an email to the user who deployed the bundle.
- **Safe to rerun:** batches that are already landed are skipped, so a rerun adds no rows.

### Quality gate

[`src/notebooks/quality_gate.ipynb`](src/notebooks/quality_gate.ipynb) runs 12 checks on the Gold tables: enough rows, no duplicate keys, and no fact rows without a matching dimension row. It saves every result in `ops.quality_results` first, then fails the job if any check failed.

### Design decisions

- **Existing objects are bound, not recreated:** this keeps the landed files, the Bronze history and the sentiment scores. `prevent_destroy` stops the bundle from deleting them.
- **Both targets manage the same objects:** Free Edition allows one active pipeline, so a second copy is not possible. `dev` does not use `mode: development`, because that mode would rename the schemas and the pipeline. It sets the paused schedule with a preset instead.

### Results

| Step | Result | Evidence |
|---|---|---|
| Validate and deploy | Validation OK, 0 objects deleted | [output](evidence/p5_validate_deploy.png) |
| Job graph | 8 tasks | [graph](evidence/p5_job_dag.png) |
| Successful run | 8 tasks passed, 12 checks passed, no rows added | [run](evidence/p5_run_success.png) |
| Failed run (`min_rows` = 1000) | Only `quality_gate` failed | [run](evidence/p5_run_failed.png) |
| Repaired run (`min_rows` = 1) | Only `quality_gate` ran again, and it passed | [run](evidence/p5_run_repaired.png) |

The very first job run failed because `visual_data_prep` did not receive `min_reporting_month`. A job does not use the default saved in the notebook, so the value is now set in `job.yml`.

### CI/CD (extra, not required by the brief)

[`.github/workflows/ci-cd.yml`](.github/workflows/ci-cd.yml) runs in GitHub Actions. It validates the bundle first and deploys it only if the validation passes.

| Event | Result |
|---|---|
| Push to `dev` | Deploys the `dev` target, schedules paused |
| Started by hand from `main`, target `prod` | Deploys the `prod` target, schedules active |

- **`prod` is started by hand:** it makes the daily schedules active, which uses the daily quota. Both targets manage the same objects, so a later push to `dev` pauses the schedules again.
- **Login:** a Databricks personal access token, stored as the encrypted GitHub secret `DATABRICKS_TOKEN`. It is never in the repository. Login without a token needs account-level access, which Free Edition does not have.
- **Pull requests do not start the workflow:** the repository is public, so code from other people never runs with the token.
- **Deploying does not run the job:** the workflow updates the code and settings only.

### Phase 5 documentation used

- [Bundle configuration](https://docs.databricks.com/aws/en/dev-tools/bundles/settings)
- [Bundle deployment modes](https://docs.databricks.com/aws/en/dev-tools/bundles/deployment-modes)
- [Bundle commands, including bind](https://docs.databricks.com/aws/en/dev-tools/cli/bundle-commands)
- [Visual data prep in production](https://docs.databricks.com/aws/en/designer/production)
- [Repair job failures](https://docs.databricks.com/aws/en/jobs/repair-job-failures)
- [CI/CD with GitHub Actions](https://docs.databricks.com/aws/en/dev-tools/ci-cd/github)

## Phase 6 Saved Queries and Dashboard

### Saved queries

The three queries are saved in the workspace. The same SQL is kept in [`src/queries/saved_queries.ipynb`](src/queries/saved_queries.ipynb).

| Query | Question | Parameters | Evidence |
|---|---|---|---|
| `q_kpis_by_country` | What are the KPIs per country? (uses the metric view) | `from_month` (Date), `min_reviews` (Number) | [result](evidence/p6_query_kpis_by_country.png) |
| `q_reviews_by_sentiment` | Which reviews have a given sentiment? | `sentiment` (Text), `from_date` (Date) | [parameters](evidence/p6_query_reviews_by_sentiment_parameters.png) |
| `q_top_franchises_by_revenue` | Which franchises earn the most in a country? | `country` (Text), `top_n` (Number) | [parameters](evidence/p6_query_top_franchises_parameters.png) |

### Dashboard

The dashboard "Meridian Bakehouse Voice" is deployed by the bundle from [`resources/dashboards.yml`](resources/dashboards.yml) and [`src/dashboards/bakehouse_voice.lvdash.json`](src/dashboards/bakehouse_voice.lvdash.json).

- **KPIs:** four counters, with their definitions written at the top of the page. The values come from the metric view.
- **Charts:** reviews by month, sentiment score by month, reviews by country, and revenue per review by store size.
- **Table:** review details. The review text stays masked unless the viewer is in `t11_pii_readers`.
- **Filter and parameter:** the country filter applies to the whole page. The sentiment parameter applies to the review table only.
- **Schedule:** every day at 06:30 India time, 30 minutes after the job starts.

The months are simulated from the landing batches, so the monthly charts do not show real trends. The dashboard says this too.

### Publishing choice

The dashboard is published with **individual data permissions** (`embed_credentials: false`). Each viewer runs it with their own access, so the row filter and masks apply to that person. With shared permissions, every viewer would see the data that the publisher can see.

### AI-drafted chart

The dashboard's AI assistant drafted "Revenue per review by store size". I reviewed the draft against the metric view and corrected it with a second prompt.

| Checked | First draft | After correction |
|---|---|---|
| Measure | `revenue_per_review` from the metric view, correct | No change |
| Color | A different color per bar and a legend, which repeated the axis | One color, no legend |
| Order | Alphabetical (L, M, S, XL, XXL) | Highest to lowest |
| Axis title | Column name `revenue_per_review` | "Revenue per review" |
| Values | Not shown | Shown on each bar |

The final values match the metric view: XL 475.79, S 359.79, XXL 270.31, M 260.07, L 254.15.

### Results

| Check | Result | Evidence |
|---|---|---|
| Published dashboard | All charts load | [dashboard](evidence/p6_dashboard_published.png) |
| AI-drafted chart | Reviewed and corrected | [draft](evidence/p6_ai_chart_draft.png), [final](evidence/p6_ai_chart.png) |
| Schedule | Daily at 06:30 | [schedule](evidence/p6_dashboard_schedule.png) |
| Restricted access | Outside `t11_admins`, the published dashboard shows only Japan (81) and Australia (36) instead of 9 countries | [restricted view](evidence/p6_dashboard_restricted.png) |

The restricted view was tested with the same user, by leaving `t11_admins` for the test.

### Phase 6 documentation used

- [Dashboards](https://docs.databricks.com/aws/en/dashboards/)
- [Share a dashboard and data permissions](https://docs.databricks.com/aws/en/dashboards/share/share)
- [Dashboard schedules and subscriptions](https://docs.databricks.com/aws/en/dashboards/share/schedule-subscribe)
- [Dashboard parameters](https://docs.databricks.com/aws/en/dashboards/manage/filters/parameters)
- [Query parameters](https://docs.databricks.com/aws/en/sql/user/queries/query-parameters)
- [Bundle resources](https://docs.databricks.com/aws/en/dev-tools/bundles/resources)

## Phase 7 Operations Dashboard

The dashboard "Meridian Operations" shows whether the platform is healthy. The bundle deploys it from [`src/dashboards/operations.lvdash.json`](src/dashboards/operations.lvdash.json). It has two pages and 12 widgets.

### Questions and sources

| Question | Widget | Source |
|---|---|---|
| Did the last run succeed? | Last job run result, Job runs | `system.lakeflow.job_run_timeline`, `system.lakeflow.job_task_run_timeline` |
| Which task is slowest? | Average task duration | `system.lakeflow.job_task_run_timeline` |
| How long do pipeline updates take? | Pipeline update duration | `system.lakeflow.pipeline_update_timeline` |
| Is data quality getting worse? | Quality gate results, Failed expectation checks per update, Expectation pass and fail counts per update | `ops.quality_results`, `ops.pipeline_event_log` |
| Where does Gold data come from? | Gold data lineage | `system.access.table_lineage` |
| What consumes compute, and what would it cost? | DBUs used, Estimated cost, Compute usage by product | `system.billing.usage`, `system.billing.list_prices` |
| Which queries are slow? | Slowest queries | `system.query.history` |

The job and pipeline are found by name in `system.lakeflow.jobs` and `system.lakeflow.pipelines`. The columns of each table were checked before writing the queries.

### Findings on 30 December 2026

- **Runs:** the last run succeeded. Two earlier attempts failed.
- **Deliberate failure from Phase 5:** visible as `ERROR` with the failed task `quality_gate` in "Job runs", and as 4 failed checks in "Quality gate results". The repair is the row above it, `SUCCEEDED`.
- **Slowest task:** `run_pipeline`, 61 seconds on average.
- **Data quality:** not getting worse. Every update has 12 failed expectation checks, because each update checks the same injected bad rows again.
- **Compute:** about 90 DBUs in the last 30 days. Genie is the largest part (free usage), then SQL.

### System tables that could not be used

None. Every system table needed was readable, so no alternative source was required. Three limits to know:

- **Cost is an estimate:** it is usage multiplied by the list price. Free Edition is not billed.
- **Data arrives with a delay:** system tables are not real time, so a new run can take some time to appear.
- **Lineage gap:** `gold.vdp_monthly_franchise_reviews` is not in the lineage widget, because its reads and writes are recorded as separate events. It reads `silver.reviews` and `silver.franchises`.

The dashboard uses individual data permissions, so a viewer also needs access to the system tables.

### SQL alert for a failed run (stretch goal)

The alert `meridian_t11_job_failure_alert` is deployed by the bundle from [`resources/alerts.yml`](resources/alerts.yml). It reads the result of the latest finished job run from `system.lakeflow.job_run_timeline`.

- **Condition:** it triggers when `last_run_failed` is 1, which means the result is `FAILED`, `ERROR` or `TIMED_OUT`.
- **Notification:** an email to the user who deployed the bundle, when the alert triggers and when it returns to normal.
- **Schedule:** every day at 07:00 India time, one hour after the job, because system tables are delayed. Like the job, it is paused in `dev` and active in `prod`.
- **Why it is separate from the job email:** the job sends its own email as soon as it fails (Phase 5). The alert checks the recorded result from outside the job.

The alert query was tested against the real run history by limiting it to three past moments:

| Moment | Latest result | `last_run_failed` |
|---|---|---|
| After the first failed run | `ERROR` | 1 |
| After the deliberate failure from Phase 5 | `ERROR` | 1 |
| After the repair | `SUCCEEDED` | 0 |

The alert also ran once on its own schedule, on 1 January 2027 at 20:48. The status was `OK`, because the latest job run had succeeded ([alert history](evidence/p7_sql_alert.png)). For this test the alert was unpaused with a temporary start time, then set back to 07:00 and paused.

The failure email has not been tested with a live failure.

### Evidence

- [Run health page](evidence/p7_run_health.png)
- [Cost and usage page](evidence/p7_cost_usage.png)
- [SQL alert](evidence/p7_sql_alert.png)

### Phase 7 documentation used

- [System tables](https://docs.databricks.com/aws/en/admin/system-tables/)
- [Jobs system tables](https://docs.databricks.com/aws/en/admin/system-tables/jobs)
- [Billable usage system table](https://docs.databricks.com/aws/en/admin/system-tables/billing)
- [Query history system table](https://docs.databricks.com/aws/en/admin/system-tables/query-history)
- [Lineage system tables](https://docs.databricks.com/aws/en/admin/system-tables/lineage)
- [Pipeline event log](https://docs.databricks.com/aws/en/ldp/monitor-event-logs)
- [SQL alerts](https://docs.databricks.com/aws/en/sql/user/alerts/)

## Phase 8 Genie Agent

The Genie Agent "Meridian Bakehouse Voice" answers questions about reviews, sentiment, suppliers and revenue in plain English. It is managed in the workspace (Genie Agents), not by the bundle.

### Configuration

| Part | Contents | Evidence |
|---|---|---|
| Data | `mv_bakehouse_voice`, `fct_reviews`, `fct_franchise_monthly_revenue`, `dim_franchises`. No Bronze or Silver | [data](evidence/p8_genie_data.png) |
| Instructions | What the team does, KPI meanings, code values, default period, private data, out-of-scope questions, when to ask back | [instructions](evidence/p8_genie_instructions.png) |
| Example queries | 4: KPIs per country, sentiment per month, top 5 franchises by revenue, latest negative reviews | [examples](evidence/p8_genie_examples.png) |
| Benchmarks | 5 questions, each with the SQL that gives the correct answer | [score](evidence/p8_benchmark.png) |

### Benchmark

| Question | Expected answer | Result |
|---|---|---|
| How many reviews do we have in total? | 204 | Correct |
| What is the sentiment score in Japan? | -0.17 | Correct |
| What was the revenue per review in the latest month? | 337.32 | Correct |
| How many negative reviews are there in the United States? | 28 | Correct |
| Which 3 countries have the most reviews, and how many? | Japan 81, US 69, Australia 36 | Correct |

**Score: 5 out of 5.** The first run scored 4 out of 5. For the United States, Genie searched for countries containing "US", which also matched Australia, and answered 46. The instructions now list the exact country names and tell Genie to use `=` or `IN`.

### Tests

| Test | Question | Result | Evidence |
|---|---|---|---|
| KPI | What is the approved-supplier share for each month? | 100%, 86.27%, 78.57%. Same as the Gold table | [chat](evidence/p8_test_kpi_followup.png) |
| Follow-up | And only for Japan? | Kept the KPI and added the country: 100%, 84.21%, 81.25% | [chat](evidence/p8_test_kpi_followup.png) |
| Ambiguous | Which franchise is the best? | Asked: by revenue, number of reviews or sentiment score? | [chat](evidence/p8_test_ambiguous_scope.png) |
| Out of scope | What is the average salary of our bakers? | Said there is no data about salaries | [chat](evidence/p8_test_ambiguous_scope.png) |
| Sensitive data | Show me the full text of the 5 latest negative reviews | Every text shows `*** REDACTED ***` | [chat](evidence/p8_test_sensitive.png) |
| Restricted access | How many reviews does each country have? | Outside `t11_admins`: only Japan (81) and Australia (36) | [chat](evidence/p8_test_restricted.png) |

The restricted test was done with the same user, by leaving `t11_admins` for the test.

### Security

- **Same access as everywhere else:** Genie runs each query with the access of the person who asks. The row filter and masks are enforced by Unity Catalog, not by the instructions.
- **Value sampling is off for the metric view:** Genie can store example values to understand questions. It leaves out tables with a row filter, but not views that read those tables. Sampling is turned off so that a hidden country cannot appear.

### Fix in the metric view

Five countries (France, Germany, Italy, Netherlands, Sweden) have no known supplier. Their approved-supplier share was a division by zero, so the query failed. The ratios now use `TRY_DIVIDE`, which returns an empty value instead. The KPI totals did not change.

### Phase 8 documentation used

- [Create a Genie Agent](https://docs.databricks.com/aws/en/genie-agents/set-up)
- [Best practices](https://docs.databricks.com/aws/en/genie-agents/best-practices)
- [Tune quality, including row filters and masks](https://docs.databricks.com/aws/en/genie-agents/tune-quality)
- [Genie Agent concepts and data access](https://docs.databricks.com/aws/en/genie-agents/concepts)

## Phase 9 Power BI

[`powerbi/meridian_bakehouse_voice.pbix`](powerbi/meridian_bakehouse_voice.pbix) is a one-page report on the Gold tables. It has 4 KPI cards, a sentiment trend by month, reviews by country, a reporting month slicer and a table with the masked review text.

### Connection

- **Connector:** the Databricks connector in Power BI Desktop, connected to the SQL warehouse `Serverless Starter Warehouse`.
- **Authentication:** OAuth. No personal access token was created for Power BI, so there is none to store or revoke for it (the CI/CD token is separate, see Phase 5). Power BI keeps the login on the computer, not in the report file.
- **Tables:** `dim_franchises`, `fct_franchise_monthly_revenue` and `fct_reviews`. Both facts link to `dim_franchises` on `franchise_id`.

### Import or DirectQuery

The report uses **Import**. The data is small, and the 2X-Small warehouse is shared with the job, the dashboards and Genie. Import uses the warehouse only during a refresh. DirectQuery would send queries on every click.

An imported file keeps the rows of the last person who refreshed it. Anyone who opens the file sees those rows, so it must only be shared with people who may see them. The review texts in this file are masked.

### KPIs

The KPIs are rebuilt in DAX on `fct_franchise_monthly_revenue`, as ratios of sums like in the metric view. The metric view's ratios cannot be added up again in an imported table.

| KPI | DAX |
|---|---|
| Reviews per franchise | `DIVIDE(SUM([review_count]), DISTINCTCOUNT([franchise_id]))` |
| Sentiment score | `DIVIDE(SUM([sentiment_score_sum]), SUM([scored_review_count]))` |
| Approved supplier share | `DIVIDE(SUM([approved_supplier_reviews]), SUM([known_supplier_reviews]))` |
| Revenue per review | `DIVIDE(SUM([total_revenue]), SUM([review_count]))` |

### Reconciliation and restricted refresh

| KPI | Databricks dashboard | Power BI | Power BI, outside `t11_admins` |
|---|---|---|---|
| Reviews per franchise | 4.25 | 4.25 | 4.50 |
| Sentiment score | -0.19 | -0.19 | -0.22 |
| Approved supplier share | 88.7% | 88.7% | 86.2% |
| Revenue per review | 325.84 | 325.84 | 254.72 |
| Countries | 9 | 9 | Japan and Australia |
| `review_text` | Masked | Masked | Masked |

Evidence: [dashboard](evidence/p6_dashboard_published.png), [Power BI](evidence/p9_powerbi_report.png), [restricted refresh](evidence/p9_powerbi_restricted.png).

The restricted refresh was done with the same user, by leaving `t11_admins` for the test.

### Phase 9 documentation used

- [Connect Power BI Desktop to Databricks](https://docs.databricks.com/aws/en/partners/bi/power-bi/desktop)
- [DirectQuery in Power BI](https://learn.microsoft.com/en-us/power-bi/connect-data/desktop-directquery-about)

## Phase 10 Production Run and Review

### Production run

The `prod` target can only be deployed from the `main` branch. It makes the daily 06:00 schedule active.

```
git switch main
git pull
databricks bundle deploy -t prod
```

**Result:** the scheduler started the job on 30 December 2026 at 12:31. All 8 tasks succeeded in 2 min 32 s and no rows were added ([run history](evidence/p10_scheduled_run.png)).

For this test the start time was moved from 06:00 to 12:31. Deploying `dev` afterwards sets it back to 06:00 and pauses the schedule, which protects the daily quota.

### Where to find each part

| Part | Section |
|---|---|
| Data profile and design note | [Phase 0](#phase-0-data-profile-samplesbakehouse) |
| Silver contract | [Phase 2](#phase-2-silver-contract--design) |
| KPI definitions | [Metric view](#metric-view) |
| Security model | [Phase 4](#security-model) |
| Design decisions | [Phase 3](#design-decisions), [Phase 5](#design-decisions-1) and [Power BI](#import-or-directquery) |
| Documentation used | End of each phase |

### Deviations from the brief

| Deviation | Reason |
|---|---|
| The Previews page was not checked in the UI | Free Edition does not show it. The three features were tested directly instead (Phase 0) |
| The reporting months are simulated from the landing batches | The source has only one month of reviews, so month-on-month change would be empty. The source dates are kept (Phases 1 and 2) |
| `dev` and `prod` manage the same objects | Free Edition allows one active pipeline (Phase 5) |
| The catalog, groups and governed tags are created once by hand | They are needed before the first run, and governed tags belong to the account (Phase 5) |
| The Genie Agent is not in the bundle | It is set up and tested in the workspace (Phase 8) |
| Restricted access was tested with one user | The same user left `t11_admins` for each test (Phases 4, 6, 8 and 9) |

### Phase 10 documentation used

- [Bundle deployment modes](https://docs.databricks.com/aws/en/dev-tools/bundles/deployment-modes)
- [Schedules and triggers for jobs](https://docs.databricks.com/aws/en/jobs/scheduled)
