-- Bronze streaming table for monthly franchise revenue (aggregated pre-landing; no cardNumber/customerID PII)
CREATE OR REFRESH STREAMING TABLE meridian_t11.bronze.franchise_monthly_revenue
COMMENT 'Raw append-only franchise monthly revenue landed from /Volumes/meridian_t11/landing/raw_files/franchise_monthly_revenue/'
AS
SELECT
  *,
  _metadata.file_path AS _source_file,
  current_timestamp() AS _ingested_at,
  TRY_CAST(regexp_extract(_metadata.file_path, 'batch_([0-9]+)', 1) AS INT) AS _batch_num
FROM STREAM read_files(
  '/Volumes/meridian_t11/landing/raw_files/franchise_monthly_revenue/',
  format => 'json',
  schemaHints => 'franchiseID BIGINT, revenue_month STRING, transaction_count BIGINT, total_units BIGINT, total_revenue BIGINT',
  schemaEvolutionMode => 'rescue'
);
