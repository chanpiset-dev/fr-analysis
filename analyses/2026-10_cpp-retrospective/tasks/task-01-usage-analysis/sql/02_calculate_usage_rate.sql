-- BigQuery GoogleSQL
-- 目的：事業・断面別に元資料3-2の4指標を算出する。
-- 本番未承認。01の実データ契約確定後にyr_ssn・department_cdを集計キーに追加する。
-- official_plan_qtyが未確定/欠損の場合、発注あり数量率はNULL。
-- 発注数量は率の重みに使用しない。

CREATE OR REPLACE TABLE `project.dataset.usage_summary` AS

WITH
-- ============================================================
-- 01. 活用率集計用入力（usage_base）
-- 目的：指標計算に必要なカラムを抽出する。
-- 入力：usage_panel
-- 粒度：事業 × 販売集約 × 計画断面
-- ============================================================
usage_base AS (
    SELECT
        bu_cd,             -- 事業コード
        sls_sum_id,        -- 販売集約ID
        if_mt_oprn_date,   -- 計画断面日
        is_adjusted,       -- 意思入れありフラグ
        has_order,         -- 発注ありフラグ
        plan_qty,          -- 計画数量
        official_plan_qty  -- オフィシャル計画数量
    FROM
        `project.dataset.usage_panel`
),

-- ============================================================
-- 02. 分子・分母の集計（usage_agg）
-- 目的：4指標と内訳グラフに必要な加算可能な値を集計する。
-- 入力：usage_base
-- 粒度：事業 × 計画断面
-- ============================================================
usage_agg AS (
    SELECT
        bu_cd,
        if_mt_oprn_date,

        -- 個数ベース：全体・発注あり
        COUNT(*)                            AS total_count,               -- 全対象集約数
        COUNTIF(NOT is_adjusted)            AS unadjusted_count,          -- 意思入れなし集約数
        COUNTIF(has_order)                  AS ordered_count,             -- 発注あり集約数
        COUNTIF(has_order AND NOT is_adjusted)
                                            AS ordered_unadjusted_count, -- 発注あり・意思入れなし集約数

        -- 数量ベース：全体（計画数量）
        SUM(plan_qty)                       AS total_plan_qty,            -- 全対象計画数量
        SUM(IF(NOT is_adjusted, plan_qty, 0))
                                            AS unadjusted_plan_qty,       -- 意思入れなし計画数量

        -- 数量ベース：発注あり（オフィシャル計画数量）
        SUM(IF(has_order, official_plan_qty, 0))
                                            AS ordered_official_plan_qty, -- 発注あり正式計画数量
        SUM(IF(
            has_order AND NOT is_adjusted,
            official_plan_qty,
            0
        ))                                  AS ordered_unadjusted_official_plan_qty, -- 発注あり・意思入れなし正式計画数量

        -- 品質確認：発注あり集約の正式計画数量の欠損
        COUNTIF(has_order AND official_plan_qty IS NULL)
                                            AS missing_official_plan_qty_count,

        -- 4分類：個数（意思入れ有無 × 発注有無）
        COUNTIF(NOT is_adjusted AND has_order)
                                            AS unadjusted_ordered_count,   -- 意思入れなし・発注あり
        COUNTIF(NOT is_adjusted AND NOT has_order)
                                            AS unadjusted_unordered_count, -- 意思入れなし・発注なし
        COUNTIF(is_adjusted AND has_order)   AS adjusted_ordered_count,     -- 意思入れあり・発注あり
        COUNTIF(is_adjusted AND NOT has_order)
                                            AS adjusted_unordered_count,   -- 意思入れあり・発注なし

        -- 4分類：計画数量（内訳グラフ用）
        SUM(IF(NOT is_adjusted AND has_order, plan_qty, 0))
                                            AS unadjusted_ordered_plan_qty,   -- 意思入れなし・発注あり
        SUM(IF(NOT is_adjusted AND NOT has_order, plan_qty, 0))
                                            AS unadjusted_unordered_plan_qty, -- 意思入れなし・発注なし
        SUM(IF(is_adjusted AND has_order, plan_qty, 0))
                                            AS adjusted_ordered_plan_qty,     -- 意思入れあり・発注あり
        SUM(IF(is_adjusted AND NOT has_order, plan_qty, 0))
                                            AS adjusted_unordered_plan_qty     -- 意思入れあり・発注なし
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
-- 粒度：事業 × 計画断面
-- ============================================================
usage_summary AS (
    SELECT
        *,  -- 集計キー・分子・分母・内訳・品質確認値を保持

        -- ① 発注あり・個数
        SAFE_DIVIDE(
            ordered_unadjusted_count,  -- 発注あり・意思入れなし集約数
            ordered_count              -- 発注あり集約数
        ) AS ordered_count_usage_rate,

        -- ② 発注あり・数量
        -- 正式計画数量に欠損があれば、部分集計による率を公開しない。
        IF(
            missing_official_plan_qty_count > 0,
            NULL,
            SAFE_DIVIDE(
                ordered_unadjusted_official_plan_qty, -- 発注あり・意思入れなし正式計画数量
                ordered_official_plan_qty             -- 発注あり正式計画数量
            )
        ) AS ordered_qty_usage_rate,

        -- ③ 全体・個数（発注有無を問わない）
        SAFE_DIVIDE(
            unadjusted_count,  -- 意思入れなし集約数
            total_count        -- 全対象集約数
        ) AS overall_count_usage_rate,

        -- ④ 全体・数量（発注有無を問わない）
        SAFE_DIVIDE(
            unadjusted_plan_qty, -- 意思入れなし計画数量
            total_plan_qty       -- 全対象計画数量
        ) AS overall_qty_usage_rate
    FROM
        usage_agg
)

SELECT
    *
FROM
    usage_summary;
