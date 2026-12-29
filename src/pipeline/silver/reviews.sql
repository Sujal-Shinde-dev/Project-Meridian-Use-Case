-- Silver customer reviews (Package 11: text cleansing, dedup, length/keyword features, AI sentiment)
CREATE OR REFRESH PRIVATE MATERIALIZED VIEW silver_reviews_dedup (
  CONSTRAINT valid_review_id EXPECT (review_id IS NOT NULL) ON VIOLATION DROP ROW,
  CONSTRAINT non_empty_review_text EXPECT (review_text_clean IS NOT NULL AND LENGTH(review_text_clean) > 0) ON VIOLATION DROP ROW,
  CONSTRAINT valid_franchise_id EXPECT (franchise_id IS NOT NULL AND franchise_id > 0) ON VIOLATION DROP ROW,
  CONSTRAINT reasonable_review_date EXPECT (review_date >= TIMESTAMP '2020-01-01')
)
COMMENT 'Deduplicated and validated reviews prior to AI sentiment scoring'
AS
SELECT
  CAST(new_id AS INT) AS review_id,
  CAST(franchiseID AS BIGINT) AS franchise_id,
  TRIM(REGEXP_REPLACE(review, '\\s+', ' ')) AS review_text_clean,
  CAST(review_date AS TIMESTAMP) AS review_date,
  add_months(CAST(review_date AS DATE), _batch_num - 3) AS reporting_date,
  DATE_FORMAT(add_months(CAST(review_date AS DATE), _batch_num - 3), 'yyyy-MM') AS reporting_month,
  _batch_num,
  _source_file,
  _ingested_at
FROM meridian_t11.bronze.reviews
QUALIFY
  new_id IS NULL
  OR TRIM(REGEXP_REPLACE(review, '\\s+', ' ')) = ''
  OR franchiseID IS NULL
  OR franchiseID <= 0
  OR ROW_NUMBER() OVER (PARTITION BY new_id ORDER BY _batch_num ASC, _ingested_at ASC) = 1;

CREATE OR REFRESH MATERIALIZED VIEW meridian_t11.silver.reviews
COMMENT 'Validated, deduplicated customer reviews with text features and Databricks AI sentiment (1 row per review_id)'
AS
WITH enriched AS (
  SELECT
    review_id,
    franchise_id,
    review_text_clean,
    review_date,
    reporting_date,
    reporting_month,
    FALSE AS is_empty_review,
    COUNT(*) OVER (PARTITION BY LOWER(review_text_clean)) > 1 AS is_duplicate_text,
    LENGTH(review_text_clean) AS review_char_length,
    SIZE(SPLIT(review_text_clean, ' ')) AS review_word_count,
    FILTER(
      ARRAY(
        CASE WHEN LOWER(review_text_clean) LIKE '%croissant%' THEN 'croissant' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%sourdough%' THEN 'sourdough' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%bread%' THEN 'bread' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%pastry%' OR LOWER(review_text_clean) LIKE '%pastries%' THEN 'pastry' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%cookie%' THEN 'cookie' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%coffee%' THEN 'coffee' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%service%' THEN 'service' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%staff%' THEN 'staff' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%fresh%' THEN 'fresh' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%friendly%' THEN 'friendly' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%delicious%' THEN 'delicious' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%price%' THEN 'price' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%wait%' THEN 'wait' END,
        CASE WHEN LOWER(review_text_clean) LIKE '%stale%' THEN 'stale' END
      ),
      x -> x IS NOT NULL
    ) AS mentioned_keywords,
    COALESCE(ai_analyze_sentiment(review_text_clean), 'neutral') AS sentiment_label,
    _batch_num,
    _source_file,
    _ingested_at
  FROM silver_reviews_dedup
)
SELECT
  review_id,
  franchise_id,
  review_text_clean,
  review_date,
  reporting_date,
  reporting_month,
  is_empty_review,
  is_duplicate_text,
  review_char_length,
  review_word_count,
  mentioned_keywords,
  SIZE(mentioned_keywords) AS keyword_count,
  sentiment_label,
  CASE sentiment_label
    WHEN 'positive' THEN 1.0
    WHEN 'negative' THEN -1.0
    ELSE 0.0
  END AS sentiment_score,
  _batch_num,
  _source_file,
  _ingested_at
FROM enriched;
