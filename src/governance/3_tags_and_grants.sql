-- STEP 3: apply tags and give consumers access to Gold only. Safe to run again.
-- Run AFTER the pipeline.

-- Tag every schema with its layer
ALTER SCHEMA meridian_t11.landing SET TAGS ('medallion_layer' = 'landing');
ALTER SCHEMA meridian_t11.bronze SET TAGS ('medallion_layer' = 'bronze');
ALTER SCHEMA meridian_t11.silver SET TAGS ('medallion_layer' = 'silver');
ALTER SCHEMA meridian_t11.gold SET TAGS ('medallion_layer' = 'gold');
ALTER SCHEMA meridian_t11.gov SET TAGS ('medallion_layer' = 'support');
ALTER SCHEMA meridian_t11.ops SET TAGS ('medallion_layer' = 'support');

-- Tag sensitive columns: review text
ALTER STREAMING TABLE meridian_t11.bronze.reviews ALTER COLUMN review SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'free_text');
ALTER MATERIALIZED VIEW meridian_t11.silver.reviews ALTER COLUMN review_text_clean SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'free_text');
ALTER MATERIALIZED VIEW meridian_t11.ops.quarantine_reviews ALTER COLUMN raw_review_text SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'free_text');
ALTER MATERIALIZED VIEW meridian_t11.gold.fct_reviews ALTER COLUMN review_text SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'free_text');

-- Tag sensitive columns: franchise location
ALTER STREAMING TABLE meridian_t11.bronze.franchises ALTER COLUMN latitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');
ALTER STREAMING TABLE meridian_t11.bronze.franchises ALTER COLUMN longitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');
ALTER MATERIALIZED VIEW meridian_t11.silver.franchises ALTER COLUMN latitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');
ALTER MATERIALIZED VIEW meridian_t11.silver.franchises ALTER COLUMN longitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');
ALTER MATERIALIZED VIEW meridian_t11.gold.dim_franchises ALTER COLUMN latitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');
ALTER MATERIALIZED VIEW meridian_t11.gold.dim_franchises ALTER COLUMN longitude SET TAGS ('sensitivity' = 'restricted', 'pii_type' = 'location');

-- Consumers read Gold only. The row filter still hides every country they are not entitled to.
-- vdp_monthly_franchise_reviews is left out on purpose: it has no row filter.
GRANT USE CATALOG ON CATALOG meridian_t11 TO `account users`;
GRANT USE SCHEMA ON SCHEMA meridian_t11.gold TO `account users`;
GRANT SELECT ON MATERIALIZED VIEW meridian_t11.gold.dim_franchises TO `account users`;
GRANT SELECT ON MATERIALIZED VIEW meridian_t11.gold.dim_suppliers TO `account users`;
GRANT SELECT ON MATERIALIZED VIEW meridian_t11.gold.fct_reviews TO `account users`;
GRANT SELECT ON MATERIALIZED VIEW meridian_t11.gold.fct_franchise_monthly_revenue TO `account users`;
GRANT SELECT ON VIEW meridian_t11.gold.mv_bakehouse_voice TO `account users`;
