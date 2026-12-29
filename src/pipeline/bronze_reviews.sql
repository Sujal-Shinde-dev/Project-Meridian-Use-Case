-- Bronze streaming table for customer reviews (append-only, raw business columns preserved)
CREATE OR REFRESH STREAMING TABLE meridian_t11.bronze.reviews
COMMENT 'Raw append-only customer reviews landed from /Volumes/meridian_t11/landing/raw_files/reviews/'
AS
SELECT
  *,
  _metadata.file_path AS _source_file,
  current_timestamp() AS _ingested_at,
  TRY_CAST(regexp_extract(_metadata.file_path, 'batch_([0-9]+)', 1) AS INT) AS _batch_num
FROM STREAM read_files(
  '/Volumes/meridian_t11/landing/raw_files/reviews/',
  format => 'json',
  schemaHints => 'review STRING, franchiseID BIGINT, review_date TIMESTAMP, new_id INT',
  schemaEvolutionMode => 'rescue'
);
