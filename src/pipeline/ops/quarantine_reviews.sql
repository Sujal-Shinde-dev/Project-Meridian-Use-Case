-- Quarantine table for dropped/duplicate Bronze review rows (reconciles: bronze = silver + quarantine)
CREATE OR REFRESH MATERIALIZED VIEW meridian_t11.ops.quarantine_reviews
COMMENT 'Rejected and duplicate rows captured from meridian_t11.bronze.reviews with quarantine_reason'
AS
WITH ranked AS (
  SELECT
    *,
    TRIM(REGEXP_REPLACE(review, '\\s+', ' ')) AS review_text_clean,
    CASE
      WHEN new_id IS NULL THEN 1
      WHEN TRIM(REGEXP_REPLACE(review, '\\s+', ' ')) IS NULL OR TRIM(REGEXP_REPLACE(review, '\\s+', ' ')) = '' THEN 1
      WHEN franchiseID IS NULL OR franchiseID <= 0 THEN 1
      ELSE ROW_NUMBER() OVER (PARTITION BY new_id ORDER BY _batch_num ASC, _ingested_at ASC)
    END AS _dedup_rn
  FROM meridian_t11.bronze.reviews
)
SELECT
  CAST(new_id AS INT) AS review_id,
  CAST(franchiseID AS BIGINT) AS franchise_id,
  review AS raw_review_text,
  CAST(review_date AS TIMESTAMP) AS review_date,
  CASE
    WHEN new_id IS NULL THEN 'null_review_id'
    WHEN review_text_clean IS NULL OR review_text_clean = '' THEN 'empty_review_text'
    WHEN franchiseID IS NULL OR franchiseID <= 0 THEN 'invalid_franchise_id'
    WHEN _dedup_rn > 1 THEN 'duplicate_review_id'
  END AS quarantine_reason,
  _batch_num,
  _source_file,
  _ingested_at
FROM ranked
WHERE
  new_id IS NULL
  OR review_text_clean IS NULL
  OR review_text_clean = ''
  OR franchiseID IS NULL
  OR franchiseID <= 0
  OR _dedup_rn > 1;
