-- BigQuery GoogleSQL: review draft, not approved for production.
-- TODO: confirm physical names, keys, valid orders, CPP eligibility, sales horizon,
-- snapshot mapping reference date, quantity nulls/negatives, and join completeness.
CREATE OR REPLACE TABLE `project.dataset.usage_panel` AS
WITH
-- 01. Mapping: date x business x sales aggregation x SKU.
sku_bridge AS (
 SELECT DISTINCT snapshot_date, bu_cd, sls_sum_id, itm_cd, cl_cd, sz_cd, le_cd
 FROM `project.dataset.w1_skus_in_sls_sku`
),
-- 02. Item attributes: business x item x year x season.
item_master AS (
 SELECT DISTINCT bu_cd, itm_cd, yr_cd, ssn_cd
 FROM `project.dataset.item_master`
),
-- 03. Target: business x sales aggregation. TODO: reference date.
target_sls_sum AS (
 SELECT DISTINCT b.bu_cd,b.sls_sum_id
 FROM sku_bridge b JOIN item_master m USING(bu_cd,itm_cd)
 WHERE m.yr_cd=2026 AND m.ssn_cd IN (1,2)
),
-- 04. Plan: business x aggregation x snapshot x sales week.
plan_filtered AS (
 SELECT p.bu_cd,p.sls_sum_id,p.if_mt_oprn_date,p.frst_dy_of_wk,
 p.adjst_val,p.sls_qty,p.prom_perd,p.mkdn_rtio
 FROM `project.dataset.plan_snapshot` p JOIN target_sls_sum USING(bu_cd,sls_sum_id)
),
-- 05-07. Consecutive equal adjustment indices; same grain.
plan_lag AS (
 SELECT *,LAG(adjst_val) OVER w AS prev_adjst_val,LAG(frst_dy_of_wk) OVER w AS prev_week
 FROM plan_filtered WINDOW w AS (PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date ORDER BY frst_dy_of_wk)
),
plan_run_id AS (
 SELECT *,SUM(CASE WHEN adjst_val=prev_adjst_val AND DATE_DIFF(frst_dy_of_wk,prev_week,DAY)=7 THEN 0 ELSE 1 END)
 OVER(PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date ORDER BY frst_dy_of_wk ROWS UNBOUNDED PRECEDING) AS run_id
 FROM plan_lag
),
plan_run_length AS (
 SELECT *,COUNT(*) OVER(PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date,run_id) AS run_length FROM plan_run_id
),
-- 08. Weekly adjustment: TRUE means manual adjustment.
plan_weekly AS (
 SELECT bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk,sls_qty,adjst_val,prom_perd,mkdn_rtio,run_length,
 CASE WHEN adjst_val>0.9 AND adjst_val<1.1 THEN FALSE WHEN run_length>=3 THEN FALSE
 WHEN prom_perd>0 OR mkdn_rtio>0 THEN FALSE ELSE TRUE END AS plan_used
 FROM plan_run_length
),
-- 09. Plan aggregation: business x aggregation x snapshot.
plan_agg AS (
 SELECT bu_cd,sls_sum_id,if_mt_oprn_date,COUNT(*) AS plan_week_count,
 COUNTIF(plan_used) AS adjusted_week_count,COUNTIF(NOT plan_used) AS unadjusted_week_count,
 SAFE_DIVIDE(COUNTIF(plan_used),COUNT(*)) AS adjustment_rate,LOGICAL_OR(plan_used) AS plan_used,SUM(sls_qty) AS plan_qty
 FROM plan_weekly GROUP BY 1,2,3
),
-- 10. Order detail. TODO: valid status, physical keys and date timezone.
order_lines AS (
 SELECT d.bu_cd,d.ord_num,d.ord_dtlc_num,d.itm_cd,d.cl_cd,d.sz_cd,d.le_cd,
 DATE(h.ord_create_date) AS ord_create_date,DATE_TRUNC(DATE(h.ord_create_date),WEEK(MONDAY)) AS order_week,d.ord_qty_pcs
 FROM `project.dataset.order_detail` d JOIN `project.dataset.order_header` h USING(bu_cd,ord_num)
),
-- 11. Mapping: order detail x aggregation. TODO: audit unmatched and fanout.
order_mapped AS (
 SELECT o.*,m.sls_sum_id FROM order_lines o JOIN sku_bridge m
 ON o.bu_cd=m.bu_cd AND o.itm_cd=m.itm_cd AND o.cl_cd=m.cl_cd AND o.sz_cd=m.sz_cd AND o.le_cd=m.le_cd AND o.order_week=m.snapshot_date
),
-- 12. SKU x business x aggregation x order week.
order_sku_agg AS (
 SELECT bu_cd,sls_sum_id,order_week,itm_cd,cl_cd,sz_cd,le_cd,SUM(ord_qty_pcs) AS sku_order_qty
 FROM order_mapped GROUP BY 1,2,3,4,5,6,7
),
-- 13. Business x aggregation x order week.
order_agg AS (
 SELECT bu_cd,sls_sum_id,order_week,SUM(sku_order_qty) AS order_qty,
 COUNTIF(sku_order_qty>0) AS ordered_sku_count,COUNTIF(sku_order_qty>0)>0 AS has_order
 FROM order_sku_agg GROUP BY 1,2,3
),
-- 14. Plan population retained. TODO: confirm complete mapping before interpreting missing as no order.
usage_panel AS (
 SELECT p.bu_cd,p.sls_sum_id,p.if_mt_oprn_date,DATE_TRUNC(p.if_mt_oprn_date,WEEK(MONDAY)) AS snapshot_week,
 p.plan_week_count,p.adjusted_week_count,p.unadjusted_week_count,p.adjustment_rate,p.plan_used,p.plan_qty,
 COALESCE(o.order_qty,0) AS order_qty,COALESCE(o.ordered_sku_count,0) AS ordered_sku_count,
 COALESCE(o.has_order,FALSE) AS has_order,
 CASE WHEN NOT p.plan_used AND COALESCE(o.has_order,FALSE) THEN TRUE ELSE FALSE END AS is_utilized
 FROM plan_agg p LEFT JOIN order_agg o ON p.bu_cd=o.bu_cd AND p.sls_sum_id=o.sls_sum_id
 AND DATE_TRUNC(p.if_mt_oprn_date,WEEK(MONDAY))=o.order_week
)
SELECT * FROM usage_panel;
