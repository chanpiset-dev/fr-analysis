-- 独立した新規セッションで実行。実装CTEの本体を再利用した単体テスト。
CREATE TEMP TABLE plan_filtered AS
SELECT bu AS bu_cd, id AS sls_sum_id, snap AS if_mt_oprn_date,
 DATE_ADD(DATE '2026-06-01',INTERVAL day DAY) AS frst_dy_of_wk,
 val AS adjst_val, 10 AS sls_qty, promo AS prom_perd, markdown AS mkdn_rtio
FROM UNNEST([
 STRUCT('BU' AS bu,'LOW' AS id,DATE '2026-06-01' AS snap,0 AS day,0.9 AS val,0 AS promo,0 AS markdown),
 ('BU','HIGH',DATE '2026-06-01',0,1.1,0,0),
 ('BU','INSIDE',DATE '2026-06-01',0,0.9001,0,0),
 ('BU','PROMO',DATE '2026-06-01',0,1.2,1,0),
 ('BU','MARKDOWN',DATE '2026-06-01',0,1.2,0,1),
 ('BU','GAP',DATE '2026-06-01',0,1.2,0,0),
 ('BU','GAP',DATE '2026-06-01',7,1.2,0,0),
 ('BU','GAP',DATE '2026-06-01',21,1.2,0,0),
 ('BU','MIX',DATE '2026-06-01',0,1.0,0,0),
 ('BU','MIX',DATE '2026-06-01',7,1.2,0,0),
 ('BU','MIX',DATE '2026-06-08',0,1.0,0,0),
 ('OTHER','MIX',DATE '2026-06-01',0,1.0,0,0),
 ('BU','NULLVAL',DATE '2026-06-01',0,CAST(NULL AS FLOAT64),0,0)
]);
CREATE TEMP TABLE plan_lag AS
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
    );

CREATE TEMP TABLE plan_run_id AS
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
        plan_lag;

CREATE TEMP TABLE plan_run_length AS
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
        plan_run_id;

CREATE TEMP TABLE plan_weekly AS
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
        END AS plan_used  -- 意思入れありフラグ
    FROM
        plan_run_length;

CREATE TEMP TABLE plan_agg AS
SELECT
        bu_cd,
        sls_sum_id,
        if_mt_oprn_date,

        COUNT(*)                      AS plan_week_count,        -- 対象週数
        COUNTIF(plan_used)            AS adjusted_week_count,    -- 意思入れあり週数
        COUNTIF(NOT plan_used)        AS unadjusted_week_count,  -- 意思入れなし週数
        SAFE_DIVIDE(
            COUNTIF(plan_used),
            COUNT(*)
        )                             AS adjustment_rate,        -- 意思入れ率
        LOGICAL_OR(plan_used)         AS plan_used,              -- 断面の意思入れ有無
        SUM(sls_qty)                  AS plan_qty                -- 計画数量合計
    FROM
        plan_weekly
    GROUP BY
        bu_cd,
        sls_sum_id,
        if_mt_oprn_date;

ASSERT (SELECT COUNT(*) FROM plan_weekly)=13 AS 'edge count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_weekly WHERE plan_used IS DISTINCT FROM
 (sls_sum_id IN ('LOW','HIGH','GAP','NULLVAL') OR (sls_sum_id='MIX' AND bu_cd='BU' AND if_mt_oprn_date=DATE '2026-06-01' AND frst_dy_of_wk=DATE '2026-06-08'))) AS 'edge flags';
ASSERT NOT EXISTS (SELECT 1 FROM plan_run_length WHERE sls_sum_id='GAP' AND run_length != IF(frst_dy_of_wk=DATE '2026-06-22',1,2)) AS 'gap';
ASSERT (SELECT COUNT(*) FROM plan_agg WHERE sls_sum_id='MIX')=3 AS 'partition count';
ASSERT (SELECT adjustment_rate=0.5 AND plan_used FROM plan_agg WHERE sls_sum_id='MIX' AND bu_cd='BU' AND if_mt_oprn_date=DATE '2026-06-01') AS 'mixed weeks';
SELECT * FROM plan_weekly ORDER BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk;

-- 負数量・NULL数量は現行挙動の確認であり、業務上の合格条件ではない。
CREATE TEMP TABLE order_sku_agg AS
SELECT 'BU' AS bu_cd, id AS sls_sum_id, DATE '2026-06-01' AS order_week,
 sku_order_qty FROM UNNEST([STRUCT('NEG' AS id,5 AS sku_order_qty),('NEG',-8),('ZERO',0),('NULLQ',CAST(NULL AS INT64))]);
CREATE TEMP TABLE order_agg AS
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
        order_week;
ASSERT (SELECT has_order AND order_qty=-3 FROM order_agg WHERE sls_sum_id='NEG') AS 'positive SKU despite negative total';
ASSERT (SELECT NOT has_order AND order_qty=0 FROM order_agg WHERE sls_sum_id='ZERO') AS 'zero';
ASSERT (SELECT NOT has_order AND order_qty IS NULL FROM order_agg WHERE sls_sum_id='NULLQ') AS 'null quantity';
SELECT * FROM order_agg;

CREATE TEMP TABLE usage_panel AS
SELECT 'BU' AS bu_cd,'Z' AS sls_sum_id,DATE '2026-06-01' AS if_mt_oprn_date,
 FALSE AS plan_used,FALSE AS has_order,FALSE AS is_utilized,0 AS plan_qty,0 AS order_qty;
CREATE TEMP TABLE usage_base AS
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
        `usage_panel`;

CREATE TEMP TABLE usage_agg AS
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
        if_mt_oprn_date;

CREATE TEMP TABLE usage_summary AS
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
        usage_agg;

ASSERT (SELECT ordered_count_usage_rate IS NULL AND ordered_qty_usage_rate IS NULL AND overall_count_usage_rate=0 AND overall_qty_usage_rate IS NULL FROM usage_summary) AS 'zero denominators';
SELECT * FROM usage_summary;
