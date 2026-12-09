-- BigQuery GoogleSQL: conversation review draft.
-- TODO: reconcile metric definitions with usage-rate-design.md section 6.
-- All numerators use is_utilized. Quantity weights remain provisional.
CREATE OR REPLACE TABLE `project.dataset.usage_summary` AS
WITH usage_base AS (
 SELECT bu_cd,sls_sum_id,if_mt_oprn_date,plan_used,has_order,is_utilized,plan_qty,order_qty
 FROM `project.dataset.usage_panel`
),
usage_agg AS (
 SELECT bu_cd,if_mt_oprn_date,COUNT(*) AS total_count,
 COUNTIF(has_order) AS ordered_count,COUNTIF(is_utilized) AS utilized_count,
 COUNTIF(NOT plan_used) AS unadjusted_count,SUM(plan_qty) AS total_plan_qty,
 SUM(IF(NOT plan_used,plan_qty,0)) AS unadjusted_plan_qty,
 SUM(IF(is_utilized,plan_qty,0)) AS utilized_plan_qty,
 SUM(IF(has_order,order_qty,0)) AS ordered_qty,
 SUM(IF(is_utilized,order_qty,0)) AS utilized_order_qty
 FROM usage_base GROUP BY 1,2
),
usage_summary AS (
 SELECT *,SAFE_DIVIDE(utilized_count,ordered_count) AS ordered_count_usage_rate,
 SAFE_DIVIDE(utilized_order_qty,ordered_qty) AS ordered_qty_usage_rate,
 SAFE_DIVIDE(utilized_count,total_count) AS overall_count_usage_rate,
 SAFE_DIVIDE(utilized_plan_qty,total_plan_qty) AS overall_qty_usage_rate
 FROM usage_agg
)
SELECT * FROM usage_summary;
