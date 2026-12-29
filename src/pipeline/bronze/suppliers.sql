-- Bronze streaming table for suppliers dimension (supports initial load + SCD2 change batches)
CREATE OR REFRESH STREAMING TABLE meridian_t11.bronze.suppliers
COMMENT 'Raw append-only supplier dimension files landed from /Volumes/meridian_t11/landing/raw_files/suppliers/'
AS
SELECT
  *,
  _metadata.file_path AS _source_file,
  current_timestamp() AS _ingested_at,
  TRY_CAST(regexp_extract(_metadata.file_path, 'batch_([0-9]+)', 1) AS INT) AS _batch_num
FROM STREAM read_files(
  '/Volumes/meridian_t11/landing/raw_files/suppliers/',
  format => 'json',
  schemaHints => 'supplierID BIGINT, name STRING, ingredient STRING, continent STRING, city STRING, district STRING, size STRING, longitude DOUBLE, latitude DOUBLE, approved STRING',
  schemaEvolutionMode => 'rescue'
);
