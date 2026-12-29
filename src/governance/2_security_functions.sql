-- STEP 2: entitlement table, row filter and column masks. Safe to run again.
-- Run BEFORE the pipeline, because the Gold tables use these functions.

-- Who may see which country: one row per user and country (a user can have many)
CREATE TABLE IF NOT EXISTS meridian_t11.gov.country_entitlements (
  user_email STRING NOT NULL COMMENT 'Login email of the user',
  country STRING NOT NULL COMMENT 'Franchise country this user may see'
)
COMMENT 'Row security entitlements. Grain: 1 row per user per country.';

-- Row filter: admins see every country, others only the countries listed for them
CREATE OR REPLACE FUNCTION meridian_t11.gov.country_filter(row_country STRING)
RETURNS BOOLEAN
COMMENT 'TRUE if the reader may see rows of this country'
RETURN is_account_group_member('t11_admins')
  OR EXISTS (
    SELECT 1
    FROM meridian_t11.gov.country_entitlements AS e
    WHERE e.user_email = session_user()
      AND e.country = row_country
  );

-- Mask 1, full redaction: review text is hidden completely
CREATE OR REPLACE FUNCTION meridian_t11.gov.mask_review_text(review_text STRING)
RETURNS STRING
COMMENT 'Shows review text only to t11_pii_readers'
RETURN CASE
  WHEN is_account_group_member('t11_pii_readers') THEN review_text
  ELSE '*** REDACTED ***'
END;

-- Mask 2, partial masking: 1 decimal shows the area (about 11 km), not the address
CREATE OR REPLACE FUNCTION meridian_t11.gov.mask_location(coordinate DOUBLE)
RETURNS DOUBLE
COMMENT 'Shows exact coordinates only to t11_pii_readers, others get 1 decimal'
RETURN CASE
  WHEN is_account_group_member('t11_pii_readers') THEN coordinate
  ELSE ROUND(coordinate, 1)
END;

-- Test entitlements for the person running this script: Japan and Australia
MERGE INTO meridian_t11.gov.country_entitlements AS t
USING (
  SELECT session_user() AS user_email, explode(array('Japan', 'Australia')) AS country
) AS s
ON t.user_email = s.user_email AND t.country = s.country
WHEN NOT MATCHED THEN INSERT (user_email, country) VALUES (s.user_email, s.country);
