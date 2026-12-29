-- Silver franchise monthly revenue (validated, typed, 1 row per franchise_id x reporting_month)
-- revenue_month is the untouched source month; reporting_month uses the same batch-to-month rule as silver.reviews
CREATE OR REFRESH MATERIALIZED VIEW meridian_t11.silver.franchise_monthly_revenue (
  CONSTRAINT valid_franchise_id EXPECT (franchise_id IS NOT NULL AND franchise_id > 0) ON VIOLATION DROP ROW,
  CONSTRAINT non_negative_revenue EXPECT (total_revenue >= 0) ON VIOLATION DROP ROW,
  CONSTRAINT positive_tx_count EXPECT (transaction_count > 0) ON VIOLATION DROP ROW,
  CONSTRAINT valid_revenue_month EXPECT (revenue_month RLIKE '^[0-9]{4}-[0-9]{2}$')
)
COMMENT 'Validated, deduplicated monthly franchise revenue (1 row per franchise_id x reporting_month)'
AS
SELECT
  CAST(franchiseID AS BIGINT) AS franchise_id,
  CAST(revenue_month AS STRING) AS revenue_month,
  DATE_FORMAT(add_months(TRY_CAST(CONCAT(revenue_month, '-01') AS DATE), _batch_num - 3), 'yyyy-MM') AS reporting_month,
  CAST(transaction_count AS BIGINT) AS transaction_count,
  CAST(total_units AS BIGINT) AS total_units,
  CAST(total_revenue AS DECIMAL(12, 2)) AS total_revenue,
  _batch_num,
  _source_file,
  _ingested_at
FROM meridian_t11.bronze.franchise_monthly_revenue
QUALIFY
  franchiseID IS NULL
  OR franchiseID <= 0
  OR total_revenue < 0
  OR transaction_count <= 0
  OR ROW_NUMBER() OVER (PARTITION BY franchiseID, revenue_month, _batch_num ORDER BY _ingested_at ASC) = 1;
