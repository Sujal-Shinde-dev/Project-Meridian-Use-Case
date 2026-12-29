-- STEP 5: access tests. Run the SAME queries before and after changing your groups
-- or entitlements. Group changes can take a few minutes to apply.

-- Test A: who am I right now?
SELECT
  is_account_group_member('t11_admins') AS is_admin,
  is_account_group_member('t11_pii_readers') AS is_pii_reader;

-- Test B: row filter on the fact table
SELECT country, COUNT(*) AS reviews
FROM meridian_t11.gold.fct_reviews
GROUP BY country
ORDER BY country;

-- Test C: review text mask
SELECT review_id, country, review_text
FROM meridian_t11.gold.fct_reviews
WHERE country = 'Japan'
ORDER BY review_id
LIMIT 5;

-- Test D: location mask, and row filter on the dimension
SELECT franchise_id, franchise_name, country, latitude, longitude
FROM meridian_t11.gold.dim_franchises
ORDER BY franchise_id;

-- Test E: the metric view must follow the same row filter as Test B
SELECT country, MEASURE(total_reviews) AS reviews
FROM meridian_t11.gold.mv_bakehouse_voice
GROUP BY country
ORDER BY country;
