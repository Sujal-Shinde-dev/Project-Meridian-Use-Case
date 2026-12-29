-- Silver franchises dimension (conformed, renamed, typed, 1 row per franchise_id)
CREATE OR REFRESH MATERIALIZED VIEW meridian_t11.silver.franchises (
  CONSTRAINT valid_franchise_id EXPECT (franchise_id IS NOT NULL AND franchise_id > 0) ON VIOLATION FAIL UPDATE,
  CONSTRAINT valid_country EXPECT (country IS NOT NULL AND LENGTH(TRIM(country)) > 0)
)
COMMENT 'Cleaned and conformed franchise dimension (1 row per franchise_id)'
AS
SELECT
  CAST(franchiseID AS BIGINT) AS franchise_id,
  TRIM(name) AS franchise_name,
  TRIM(city) AS city,
  TRIM(district) AS district,
  TRIM(zipcode) AS postal_code,
  TRIM(country) AS country,
  UPPER(TRIM(size)) AS store_size,
  CAST(longitude AS DOUBLE) AS longitude,
  CAST(latitude AS DOUBLE) AS latitude,
  CAST(supplierID AS BIGINT) AS supplier_id,
  _batch_num,
  _source_file,
  _ingested_at
FROM meridian_t11.bronze.franchises
QUALIFY ROW_NUMBER() OVER (PARTITION BY franchiseID ORDER BY _batch_num DESC, _ingested_at DESC) = 1;
