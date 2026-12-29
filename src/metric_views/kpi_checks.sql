-- 1) Reconciliation: metric view and fact tables must give the same KPIs per month
WITH from_metric_view AS (
  SELECT reporting_month,
         MEASURE(total_reviews) AS mv_reviews,
         ROUND(MEASURE(sentiment_score), 4) AS mv_sentiment
  FROM meridian_t11.gold.mv_bakehouse_voice
  GROUP BY reporting_month
),
from_fact AS (
  SELECT reporting_month,
         COUNT(*) AS fact_reviews,
         ROUND(AVG(sentiment_score), 4) AS fact_sentiment
  FROM meridian_t11.gold.fct_reviews
  GROUP BY reporting_month
)
SELECT *,
       CASE WHEN mv_reviews <=> fact_reviews AND mv_sentiment <=> fact_sentiment
            THEN 'MATCH' ELSE 'MISMATCH' END AS result
FROM from_metric_view
FULL JOIN from_fact USING (reporting_month)
ORDER BY reporting_month;

-- 2) Does sentiment move with revenue? (range -1 to 1, close to 0 means no clear link)
-- Caveats: few reviews per franchise, synthetic months, and correlation is not cause.
SELECT ROUND(CORR(sentiment, revenue), 3) AS sentiment_revenue_correlation,
       COUNT(*) AS franchises
FROM (
  SELECT franchise_id,
         SUM(sentiment_score_sum) / SUM(scored_review_count) AS sentiment,
         SUM(total_revenue) AS revenue
  FROM meridian_t11.gold.fct_franchise_monthly_revenue
  GROUP BY franchise_id
  HAVING SUM(scored_review_count) > 0
);
