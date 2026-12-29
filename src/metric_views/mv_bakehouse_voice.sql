-- Metric view: one shared definition of every KPI.
-- Run once in the SQL editor AFTER the pipeline has built the Gold tables.
-- Every ratio is SUM / SUM, so it stays correct for any month, country or franchise.
CREATE OR REPLACE VIEW meridian_t11.gold.mv_bakehouse_voice
WITH METRICS
LANGUAGE YAML
AS $$
version: 1.1
comment: Bakehouse Voice KPIs on reviews, sentiment, suppliers and revenue
source: meridian_t11.gold.fct_franchise_monthly_revenue

joins:
  - name: franchise
    source: meridian_t11.gold.dim_franchises
    on: source.franchise_id = franchise.franchise_id

dimensions:
  - name: reporting_month
    expr: source.reporting_month
    comment: First day of the reporting month, used for the review trend
  - name: country
    expr: source.country
    comment: Country of the franchise
  - name: franchise_name
    expr: franchise.franchise_name
    comment: Name of the franchise
  - name: store_size
    expr: franchise.store_size
    comment: Store size category of the franchise

measures:
  - name: total_reviews
    expr: SUM(source.review_count)
    comment: Number of customer reviews
  - name: reviews_per_franchise
    expr: SUM(source.review_count) / COUNT(DISTINCT source.franchise_id)
    comment: Reviews divided by number of franchises, including franchises with no reviews
  - name: sentiment_score
    expr: SUM(source.sentiment_score_sum) / SUM(source.scored_review_count)
    comment: Average sentiment from -1 (negative) to 1 (positive)
  - name: approved_supplier_share
    expr: SUM(source.approved_supplier_reviews) / SUM(source.known_supplier_reviews)
    comment: Share of reviews made while the supplier was approved, counting only known suppliers
  - name: supplier_coverage
    expr: SUM(source.known_supplier_reviews) / SUM(source.review_count)
    comment: Share of reviews whose supplier is known; read together with approved_supplier_share
  - name: revenue_per_review
    expr: SUM(source.total_revenue) / SUM(source.review_count)
    comment: Total revenue divided by number of reviews
$$;
