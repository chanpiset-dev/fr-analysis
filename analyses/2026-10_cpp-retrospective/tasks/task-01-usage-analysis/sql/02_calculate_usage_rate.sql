-- BigQuery GoogleSQL
-- 目的：事業・断面別に元資料3-2の4指標を算出する。
-- 本番未承認。01の実データ契約確定後にyr_ssn・department_cdを集計キーに追加する。
-- official_plan_qtyが未確定/欠損の場合、発注あり数量率はNULL。
-- 発注数量は率の重みに使用しない。

CREATE OR REPLACE TABLE `project.dataset.usage_summary` AS
WITH usage_base AS (
    SELECT
        bu_cd, sls_sum_id, if_mt_oprn_date,
        is_adjusted, has_order, plan_qty, official_plan_qty
    FROM `project.dataset.usage_panel`
),
usage_agg AS (
    SELECT
        bu_cd,
        if_mt_oprn_date,
        COUNT(*) AS total_count,
        COUNTIF(NOT is_adjusted) AS unadjusted_count,
        COUNTIF(has_order) AS ordered_count,
        COUNTIF(has_order AND NOT is_adjusted) AS ordered_unadjusted_count,
        SUM(plan_qty) AS total_plan_qty,
        SUM(IF(NOT is_adjusted, plan_qty, 0)) AS unadjusted_plan_qty,
        SUM(IF(has_order, official_plan_qty, 0)) AS ordered_official_plan_qty,
        SUM(IF(has_order AND NOT is_adjusted, official_plan_qty, 0))
            AS ordered_unadjusted_official_plan_qty,
        COUNTIF(has_order AND official_plan_qty IS NULL) AS missing_official_plan_qty_count,

        -- 4分類（個数・計画数量）
        COUNTIF(NOT is_adjusted AND has_order) AS unadjusted_ordered_count,
        COUNTIF(NOT is_adjusted AND NOT has_order) AS unadjusted_unordered_count,
        COUNTIF(is_adjusted AND has_order) AS adjusted_ordered_count,
        COUNTIF(is_adjusted AND NOT has_order) AS adjusted_unordered_count,
        SUM(IF(NOT is_adjusted AND has_order, plan_qty, 0)) AS unadjusted_ordered_plan_qty,
        SUM(IF(NOT is_adjusted AND NOT has_order, plan_qty, 0)) AS unadjusted_unordered_plan_qty,
        SUM(IF(is_adjusted AND has_order, plan_qty, 0)) AS adjusted_ordered_plan_qty,
        SUM(IF(is_adjusted AND NOT has_order, plan_qty, 0)) AS adjusted_unordered_plan_qty
    FROM usage_base
    GROUP BY bu_cd, if_mt_oprn_date
),
usage_summary AS (
    SELECT
        *,
        SAFE_DIVIDE(ordered_unadjusted_count, ordered_count) AS ordered_count_usage_rate,
        IF(missing_official_plan_qty_count > 0, NULL,
            SAFE_DIVIDE(ordered_unadjusted_official_plan_qty, ordered_official_plan_qty)
        ) AS ordered_qty_usage_rate,
        SAFE_DIVIDE(unadjusted_count, total_count) AS overall_count_usage_rate,
        SAFE_DIVIDE(unadjusted_plan_qty, total_plan_qty) AS overall_qty_usage_rate
    FROM usage_agg
)
SELECT * FROM usage_summary;
