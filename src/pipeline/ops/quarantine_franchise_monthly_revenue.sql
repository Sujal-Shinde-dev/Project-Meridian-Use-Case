-- Quarantine table for dropped/duplicate Bronze franchise_monthly_revenue rows
CREATE OR REFRESH MATERIALIZED VIEW meridian_t11.ops.quarantine_franchise_monthly_revenue
COMMENT 'Rejected and duplicate rows captured from meridian_t11.bronze.franchise_monthly_revenue with quarantine_reason'
AS
WITH ranked AS (
  SELECT
    *,
    CASE
      WHEN franchiseID IS NULL OR franchiseID <= 0 THEN 1
      WHEN total_revenue < 0 THEN 1
      WHEN transaction_count <= 0 THEN 1
      ELSE ROW_NUMBER() OVER (PARTITION BY franchiseID, revenue_month, _batch_num ORDER BY _ingested_at ASC)
    END AS _dedup_rn
  FROM meridian_t11.bronze.franchise_monthly_revenue
)
SELECT
  CAST(franchiseID AS BIGINT) AS franchise_id,
  CAST(revenue_month AS STRING) AS revenue_month,
  DATE_FORMAT(add_months(TRY_CAST(CONCAT(revenue_month, '-01') AS DATE), _batch_num - 3), 'yyyy-MM') AS reporting_month,
  CAST(transaction_count AS BIGINT) AS transaction_count,
  CAST(total_units AS BIGINT) AS total_units,
  CAST(total_revenue AS DECIMAL(12, 2)) AS total_revenue,
  CASE
    WHEN franchiseID IS NULL OR franchiseID <= 0 THEN 'invalid_franchise_id'
    WHEN total_revenue < 0 THEN 'negative_revenue'
    WHEN transaction_count <= 0 THEN 'non_positive_tx_count'
    WHEN _dedup_rn > 1 THEN 'duplicate_franchise_month'
  END AS quarantine_reason,
  _batch_num,
  _source_file,
  _ingested_at
FROM ranked
WHERE
  franchiseID IS NULL
  OR franchiseID <= 0
  OR total_revenue < 0
  OR transaction_count <= 0
  OR _dedup_rn > 1;
