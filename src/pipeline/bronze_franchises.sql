-- Bronze streaming table for franchises dimension
CREATE OR REFRESH STREAMING TABLE meridian_t11.bronze.franchises
COMMENT 'Raw append-only franchise dimension files landed from /Volumes/meridian_t11/landing/raw_files/franchises/'
AS
SELECT
  *,
  _metadata.file_path AS _source_file,
  current_timestamp() AS _ingested_at,
  TRY_CAST(regexp_extract(_metadata.file_path, 'batch_([0-9]+)', 1) AS INT) AS _batch_num
FROM STREAM read_files(
  '/Volumes/meridian_t11/landing/raw_files/franchises/',
  format => 'json',
  schemaHints => 'franchiseID BIGINT, name STRING, city STRING, district STRING, zipcode STRING, country STRING, size STRING, longitude DOUBLE, latitude DOUBLE, supplierID BIGINT',
  schemaEvolutionMode => 'rescue'
);
