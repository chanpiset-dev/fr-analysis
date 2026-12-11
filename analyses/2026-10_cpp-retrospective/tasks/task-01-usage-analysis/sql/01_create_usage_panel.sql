-- BigQuery GoogleSQL
-- 目的：活用率算出用データを作成する。
-- 出力粒度：事業 × 販売集約 × 計画断面
-- 指標定義修正済みの本番未承認SQL。
-- TODO: yr_ssn・department_cdを実マスタから一意に付与する。
-- official_plan_qtyは未確認のためNULL。plan_qtyとの同義性確認後に置換する。
-- TODO: 物理名・キー、有効発注、CPP連携対象、販売期間、
--       マスタ参照時点、NULL・負数量、JOINの完全性を確認する。

CREATE OR REPLACE TABLE `project.dataset.usage_panel` AS

WITH
-- ============================================================
-- 01. 販売集約・SKU紐付けマスタ（sku_bridge）
-- 目的：販売集約とSKUの対応を取得する。
-- 入力：w1_skus_in_sls_sku
-- 粒度：対応日 × 事業 × 販売集約 × SKU
-- ============================================================
sku_bridge AS (
    SELECT DISTINCT
        snapshot_date,  -- マスタ対応日
        bu_cd,          -- 事業コード
        sls_sum_id,     -- 販売集約ID
        itm_cd,         -- 単品コード
        cl_cd,          -- 色コード
        sz_cd,          -- サイズコード
        le_cd           -- レングスコード
    FROM
        `project.dataset.w1_skus_in_sls_sku`
),

-- ============================================================
-- 02. 単品属性マスタ（item_master）
-- 目的：単品の年・シーズン属性を取得する。
-- 入力：item_master（仮名）
-- 粒度：事業 × 単品 × 年 × シーズン
-- ============================================================
item_master AS (
    SELECT DISTINCT
        bu_cd,   -- 事業コード
        itm_cd,  -- 単品コード
        yr_cd,   -- 年コード
        ssn_cd   -- シーズンコード
    FROM
        `project.dataset.item_master`
),

-- ============================================================
-- 03. 対象販売集約一覧（target_sls_sum）
-- 目的：26SSのSKUを含む販売集約を一意化する。
-- 入力：sku_bridge、item_master
-- 粒度：事業 × 販売集約
-- TODO: マスタ参照時点を確定する。
-- ============================================================
target_sls_sum AS (
    SELECT DISTINCT
        bridge.bu_cd,       -- 事業コード
        bridge.sls_sum_id   -- 販売集約ID
    FROM
        sku_bridge AS bridge
    INNER JOIN
        item_master AS item
        USING (bu_cd, itm_cd)
    WHERE
        item.yr_cd = 2026
        AND item.ssn_cd IN (1, 2)
),

-- ============================================================
-- 04. 対象週別販売計画（plan_filtered）
-- 目的：対象販売集約の計画履歴を抽出する。
-- 入力：plan_snapshot、target_sls_sum
-- 粒度：事業 × 販売集約 × 断面 × 販売週
-- ============================================================
plan_filtered AS (
    SELECT
        plan.bu_cd,            -- 事業コード
        plan.sls_sum_id,       -- 販売集約ID
        plan.if_mt_oprn_date,  -- 計画断面日
        plan.frst_dy_of_wk,    -- 販売対象週
        plan.adjst_val,        -- 意思入れ指数
        plan.sls_qty,          -- 週別計画数量
        plan.prom_perd,        -- 限定期間指標
        plan.mkdn_rtio         -- 売変率
    FROM
        `project.dataset.plan_snapshot` AS plan
    INNER JOIN
        target_sls_sum
        USING (bu_cd, sls_sum_id)
),

-- ============================================================
-- 05. 前週情報の付与（plan_lag）
-- 目的：同一指数の連続判定に必要な前週情報を取得する。
-- 入力：plan_filtered
-- 粒度：事業 × 販売集約 × 断面 × 販売週
-- ============================================================
plan_lag AS (
    SELECT
        *,                                             -- 元の週別計画
        LAG(adjst_val) OVER w     AS prev_adjst_val,     -- 前行の指数
        LAG(frst_dy_of_wk) OVER w AS prev_week           -- 前行の販売週
    FROM
        plan_filtered
    WINDOW w AS (
        PARTITION BY
            bu_cd,
            sls_sum_id,
            if_mt_oprn_date
        ORDER BY
            frst_dy_of_wk
    )
),

-- ============================================================
-- 06. 連続区間IDの付与（plan_run_id）
-- 目的：同一指数かつ7日間隔の週を同一区間にまとめる。
-- 入力：plan_lag
-- 粒度：事業 × 販売集約 × 断面 × 販売週
-- ============================================================
plan_run_id AS (
    SELECT
        *,  -- 前週情報付き計画
        SUM(
            CASE
                WHEN adjst_val = prev_adjst_val
                    AND DATE_DIFF(frst_dy_of_wk, prev_week, DAY) = 7
                    THEN 0
                ELSE 1
            END
        ) OVER (
            PARTITION BY
                bu_cd,
                sls_sum_id,
                if_mt_oprn_date
            ORDER BY
                frst_dy_of_wk
            ROWS UNBOUNDED PRECEDING
        ) AS run_id  -- 連続区間ID
    FROM
        plan_lag
),

-- ============================================================
-- 07. 連続週数の算出（plan_run_length）
-- 目的：各連続区間の週数を算出する。
-- 入力：plan_run_id
-- 粒度：事業 × 販売集約 × 断面 × 販売週
-- ============================================================
plan_run_length AS (
    SELECT
        *,  -- 連続区間ID付き計画
        COUNT(*) OVER (
            PARTITION BY
                bu_cd,
                sls_sum_id,
                if_mt_oprn_date,
                run_id
        ) AS run_length  -- 連続区間の週数
    FROM
        plan_run_id
),

-- ============================================================
-- 08. 週別意思入れ判定（plan_weekly）
-- 目的：3条件のいずれかを満たす週を意思入れなしとする。
-- 入力：plan_run_length
-- 粒度：事業 × 販売集約 × 断面 × 販売週
-- 注意：is_adjusted は TRUE が意思入れあり。
-- ============================================================
plan_weekly AS (
    SELECT
        bu_cd,            -- 事業コード
        sls_sum_id,       -- 販売集約ID
        if_mt_oprn_date,  -- 計画断面日
        frst_dy_of_wk,    -- 販売対象週
        sls_qty,          -- 週別計画数量
        adjst_val,        -- 意思入れ指数
        prom_perd,        -- 限定期間指標
        mkdn_rtio,        -- 売変率
        run_length,       -- 連続週数

        CASE
            -- 条件1：指数が許容範囲内（境界を除く）
            WHEN adjst_val > 0.9
                AND adjst_val < 1.1
                THEN FALSE

            -- 条件2：同一指数が3週以上連続
            WHEN run_length >= 3
                THEN FALSE

            -- 条件3：限定または売変
            WHEN prom_perd > 0
                OR mkdn_rtio > 0
                THEN FALSE

            ELSE TRUE
        END AS is_adjusted  -- 意思入れありフラグ
    FROM
        plan_run_length
),

-- ============================================================
-- 09. 断面別販売計画（plan_agg）
-- 目的：週別判定と計画数量を断面単位に集計する。
-- 入力：plan_weekly
-- 粒度：事業 × 販売集約 × 断面
-- TODO: 1週でも意思入れありなら断面全体を意思入れありとする
--       暫定閾値、および対象販売期間を確認する。
-- ============================================================
plan_agg AS (
    SELECT
        bu_cd,
        sls_sum_id,
        if_mt_oprn_date,

        COUNT(*)                      AS plan_week_count,        -- 対象週数
        COUNTIF(is_adjusted)            AS adjusted_week_count,    -- 意思入れあり週数
        COUNTIF(NOT is_adjusted)        AS unadjusted_week_count,  -- 意思入れなし週数
        SAFE_DIVIDE(
            COUNTIF(is_adjusted),
            COUNT(*)
        )                             AS adjustment_rate,        -- 意思入れ率
        LOGICAL_OR(is_adjusted)         AS is_adjusted,              -- 断面の意思入れ有無
        SUM(sls_qty)                  AS plan_qty,               -- 計画数量合計
        CAST(NULL AS NUMERIC)         AS official_plan_qty       -- TODO: 正式計画数量の取得元確定後に置換
    FROM
        plan_weekly
    GROUP BY
        bu_cd,
        sls_sum_id,
        if_mt_oprn_date
),

-- ============================================================
-- 10. SKU別発注明細（order_lines）
-- 目的：発注明細に作成日・作成週を付与する。
-- 入力：order_detail、order_header（仮名）
-- 粒度：発注明細（キーの一意性は要確認）
-- TODO: 有効発注状態、物理キー、日付のタイムゾーンを確認。
-- ============================================================
order_lines AS (
    SELECT
        detail.bu_cd,         -- 事業コード
        detail.ord_num,       -- 発注番号
        detail.ord_dtlc_num,  -- 明細番号
        detail.itm_cd,        -- 単品コード
        detail.cl_cd,         -- 色コード
        detail.sz_cd,         -- サイズコード
        detail.le_cd,         -- レングスコード
        DATE(header.ord_create_date) AS ord_create_date,  -- 発注作成日
        DATE_TRUNC(
            DATE(header.ord_create_date),
            WEEK(MONDAY)
        ) AS order_week,     -- 発注作成週（月曜）
        detail.ord_qty_pcs   -- 発注数量
    FROM
        `project.dataset.order_detail` AS detail
    INNER JOIN
        `project.dataset.order_header` AS header
        USING (bu_cd, ord_num)
),

-- ============================================================
-- 11. 販売集約への変換（order_mapped）
-- 目的：発注週のSKU対応から販売集約IDを付与する。
-- 入力：order_lines、sku_bridge
-- 粒度：発注明細 × 販売集約
-- TODO: 未紐付け・多重紐付け・NULLキーを確認する。
-- ============================================================
order_mapped AS (
    SELECT
        orders.*,           -- 発注明細の全カラム
        bridge.sls_sum_id   -- 販売集約ID
    FROM
        order_lines AS orders
    INNER JOIN
        sku_bridge AS bridge
        ON  orders.bu_cd      = bridge.bu_cd
        AND orders.itm_cd     = bridge.itm_cd
        AND orders.cl_cd      = bridge.cl_cd
        AND orders.sz_cd      = bridge.sz_cd
        AND orders.le_cd      = bridge.le_cd
        AND orders.order_week = bridge.snapshot_date
),

-- ============================================================
-- 12. SKU別週次発注集計（order_sku_agg）
-- 目的：同一SKUの発注明細数量を合算する。
-- 入力：order_mapped
-- 粒度：事業 × 販売集約 × 発注週 × SKU
-- ============================================================
order_sku_agg AS (
    SELECT
        bu_cd,
        sls_sum_id,
        order_week,
        itm_cd,
        cl_cd,
        sz_cd,
        le_cd,
        SUM(ord_qty_pcs) AS sku_order_qty  -- SKU別発注数量
    FROM
        order_mapped
    GROUP BY
        bu_cd,
        sls_sum_id,
        order_week,
        itm_cd,
        cl_cd,
        sz_cd,
        le_cd
),

-- ============================================================
-- 13. 週別販売集約発注（order_agg）
-- 目的：販売集約別の発注数量と発注有無を算出する。
-- 入力：order_sku_agg
-- 粒度：事業 × 販売集約 × 発注週
-- TODO: 負数量・取消と発注有無の正式定義を確認する。
-- ============================================================
order_agg AS (
    SELECT
        bu_cd,
        sls_sum_id,
        order_week,

        SUM(sku_order_qty)          AS order_qty,          -- 発注数量合計
        COUNTIF(sku_order_qty > 0)  AS ordered_sku_count,  -- 正数量のSKU数
        COUNTIF(sku_order_qty > 0) > 0 AS has_order         -- 発注ありフラグ
    FROM
        order_sku_agg
    GROUP BY
        bu_cd,
        sls_sum_id,
        order_week
),

-- ============================================================
-- 14. 活用率算出用データ（usage_panel）
-- 目的：計画母集団を保持し、当週発注と意思入れ有無を独立して保持する。
-- 入力：plan_agg、order_agg
-- 粒度：事業 × 販売集約 × 断面
-- TODO: 発注取得・紐付けの完全性確認後に未結合を発注なしと扱う。
-- ============================================================
usage_panel AS (
    SELECT
        plan.bu_cd,            -- 事業コード
        plan.sls_sum_id,       -- 販売集約ID
        plan.if_mt_oprn_date,  -- 計画断面日
        DATE_TRUNC(
            plan.if_mt_oprn_date,
            WEEK(MONDAY)
        ) AS snapshot_week,   -- 断面週（月曜）

        -- 計画側
        plan.plan_week_count,
        plan.adjusted_week_count,
        plan.unadjusted_week_count,
        plan.adjustment_rate,
        plan.is_adjusted,
        plan.plan_qty,
        plan.official_plan_qty,

        -- 発注側
        COALESCE(orders.order_qty, 0)         AS order_qty,
        COALESCE(orders.ordered_sku_count, 0) AS ordered_sku_count,
        COALESCE(orders.has_order, FALSE)     AS has_order
    FROM
        plan_agg AS plan
    LEFT JOIN
        order_agg AS orders
        ON  plan.bu_cd      = orders.bu_cd
        AND plan.sls_sum_id = orders.sls_sum_id
        AND DATE_TRUNC(plan.if_mt_oprn_date, WEEK(MONDAY)) = orders.order_week
)

SELECT
    *
FROM
    usage_panel;
