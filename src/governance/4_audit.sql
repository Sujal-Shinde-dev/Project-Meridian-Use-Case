-- STEP 4: audit. Every column tagged as restricted must be protected.
-- Gold columns must have a mask. Other layers keep the original value for the pipeline,
-- so nobody may be granted access to them.
WITH tagged AS (
  SELECT schema_name, table_name, column_name
  FROM meridian_t11.information_schema.column_tags
  WHERE tag_name = 'sensitivity' AND tag_value = 'restricted'
),
granted_schemas AS (
  SELECT DISTINCT schema_name
  FROM meridian_t11.information_schema.schema_privileges
  WHERE privilege_type IN ('USE SCHEMA', 'USE_SCHEMA', 'SELECT', 'ALL PRIVILEGES', 'ALL_PRIVILEGES')
)
SELECT
  t.schema_name, t.table_name, t.column_name, m.mask_name,
  CASE
    WHEN m.mask_name IS NOT NULL THEN 'OK: masked'
    WHEN t.schema_name <> 'gold' AND g.schema_name IS NULL THEN 'OK: no consumer access'
    ELSE 'FAIL'
  END AS result
FROM tagged AS t
LEFT JOIN meridian_t11.information_schema.column_masks AS m
  ON m.table_schema = t.schema_name
  AND m.table_name = t.table_name
  AND m.column_name = t.column_name
LEFT JOIN granted_schemas AS g ON g.schema_name = t.schema_name
ORDER BY t.schema_name = 'gold' DESC, t.schema_name, t.table_name, t.column_name;
