-- Silver suppliers dimension: SCD Type 2 using AUTO CDC INTO (tracks is_approved across batches)
CREATE TEMPORARY VIEW silver_suppliers_stg AS
SELECT
  CAST(supplierID AS BIGINT) AS supplier_id,
  TRIM(name) AS supplier_name,
  TRIM(ingredient) AS ingredient,
  TRIM(continent) AS continent,
  TRIM(city) AS city,
  TRIM(district) AS district,
  UPPER(TRIM(size)) AS supplier_size,
  CAST(longitude AS DOUBLE) AS longitude,
  CAST(latitude AS DOUBLE) AS latitude,
  CASE UPPER(TRIM(approved)) WHEN 'Y' THEN TRUE WHEN 'N' THEN FALSE END AS is_approved,
  add_months(TIMESTAMP '2024-05-01 00:00:00', _batch_num - 3) AS effective_at,
  _batch_num
FROM STREAM(meridian_t11.bronze.suppliers)
WHERE supplierID IS NOT NULL;

CREATE OR REFRESH STREAMING TABLE meridian_t11.silver.suppliers
COMMENT 'SCD Type 2 suppliers dimension tracking is_approved history (__START_AT / __END_AT)';

CREATE FLOW suppliers_scd2_flow AS AUTO CDC INTO meridian_t11.silver.suppliers
FROM STREAM(silver_suppliers_stg)
KEYS (supplier_id)
SEQUENCE BY effective_at
COLUMNS * EXCEPT (effective_at)
STORED AS SCD TYPE 2
TRACK HISTORY ON is_approved;
