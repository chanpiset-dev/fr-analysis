-- BigQuery GoogleSQL
-- 目的：事業・断面別に4種類の活用率を算出する。
-- 本番未承認の暫定SQL。
-- TODO: usage-rate-design.md 第6章との仕様差異を解消する。
--       全指標の分子は is_utilized。数量重みは暫定。

CREATE OR REPLACE TABLE `project.dataset.usage_summary` AS

WITH
-- ============================================================
-- 01. 活用率集計用入力（usage_base）
-- 目的：指標計算に必要なカラムを抽出する。
-- 入力：usage_panel
-- 粒度：事業 × 販売集約 × 断面
-- ============================================================
usage_base AS (
    SELECT
        bu_cd,            -- 事業コード
        sls_sum_id,       -- 販売集約ID
        if_mt_oprn_date,  -- 計画断面日
        plan_used,        -- 意思入れありフラグ
        has_order,        -- 発注ありフラグ
        is_utilized,      -- 活用ありフラグ
        plan_qty,         -- 計画数量
        order_qty         -- 発注数量
    FROM
        `project.dataset.usage_panel`
),

-- ============================================================
-- 02. 分子・分母の集計（usage_agg）
-- 目的：販売集約数と数量を事業・断面別に集計する。
-- 入力：usage_base
-- 粒度：事業 × 断面
-- ============================================================
usage_agg AS (
    SELECT
        bu_cd,
        if_mt_oprn_date,

        -- 個数ベース
        COUNT(*)                   AS total_count,       -- 全販売集約数
        COUNTIF(has_order)         AS ordered_count,     -- 発注あり販売集約数
        COUNTIF(is_utilized)       AS utilized_count,    -- 活用販売集約数
        COUNTIF(NOT plan_used)     AS unadjusted_count,  -- 意思入れなし販売集約数

        -- 計画数量ベース
        SUM(plan_qty)                       AS total_plan_qty,       -- 全計画数量
        SUM(IF(NOT plan_used, plan_qty, 0)) AS unadjusted_plan_qty,  -- 意思入れなし計画数量
        SUM(IF(is_utilized, plan_qty, 0))   AS utilized_plan_qty,    -- 活用計画数量

        -- 発注数量ベース
        SUM(IF(has_order, order_qty, 0))   AS ordered_qty,          -- 発注ありの発注数量
        SUM(IF(is_utilized, order_qty, 0)) AS utilized_order_qty    -- 活用発注数量
    FROM
        usage_base
    GROUP BY
        bu_cd,
        if_mt_oprn_date
),

-- ============================================================
-- 03. 活用率集計結果（usage_summary）
-- 目的：4種類の活用率を算出する。分母0の場合はNULL。
-- 入力：usage_agg
-- 粒度：事業 × 断面
-- ============================================================
usage_summary AS (
    SELECT
        *,  -- 集計キー・分子・分母を保持

        -- ① 発注あり・個数
        SAFE_DIVIDE(
            utilized_count,  -- 活用販売集約数
            ordered_count    -- 発注あり販売集約数
        ) AS ordered_count_usage_rate,

        -- ② 発注あり・数量
        -- TODO: 正式計画数量による加重との仕様差異を確認する。
        SAFE_DIVIDE(
            utilized_order_qty,  -- 活用発注数量
            ordered_qty          -- 発注ありの発注数量
        ) AS ordered_qty_usage_rate,

        -- ③ 全体・個数
        -- TODO: 発注なしを非活用とする暫定定義を確認する。
        SAFE_DIVIDE(
            utilized_count,  -- 活用販売集約数
            total_count      -- 全販売集約数
        ) AS overall_count_usage_rate,

        -- ④ 全体・数量
        SAFE_DIVIDE(
            utilized_plan_qty,  -- 活用計画数量
            total_plan_qty      -- 全計画数量
        ) AS overall_qty_usage_rate
    FROM
        usage_agg
)

SELECT
    *
FROM
    usage_summary;
