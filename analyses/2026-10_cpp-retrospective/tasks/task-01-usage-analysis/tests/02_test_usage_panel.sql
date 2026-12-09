CREATE TEMP TABLE sku_bridge AS
SELECT DISTINCT
        snapshot_date,  -- マスタ対応日
        bu_cd,          -- 事業コード
        sls_sum_id,     -- 販売集約ID
        itm_cd,         -- 単品コード
        cl_cd,          -- 色コード
        sz_cd,          -- サイズコード
        le_cd           -- レングスコード
    FROM
        `w1_skus_in_sls_sku`;

SELECT 'sku_bridge' AS stage, COUNT(*) AS row_count FROM sku_bridge;
SELECT * FROM sku_bridge;

CREATE TEMP TABLE item_master AS
SELECT DISTINCT
        bu_cd,   -- 事業コード
        itm_cd,  -- 単品コード
        yr_cd,   -- 年コード
        ssn_cd   -- シーズンコード
    FROM
        `fixture_item_master`;

SELECT 'item_master' AS stage, COUNT(*) AS row_count FROM item_master;
SELECT * FROM item_master;

CREATE TEMP TABLE target_sls_sum AS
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
        AND item.ssn_cd IN (1, 2);

SELECT 'target_sls_sum' AS stage, COUNT(*) AS row_count FROM target_sls_sum;
SELECT * FROM target_sls_sum;

CREATE TEMP TABLE plan_filtered AS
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
        `plan_snapshot` AS plan
    INNER JOIN
        target_sls_sum
        USING (bu_cd, sls_sum_id);

SELECT 'plan_filtered' AS stage, COUNT(*) AS row_count FROM plan_filtered;
SELECT * FROM plan_filtered;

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

SELECT 'plan_lag' AS stage, COUNT(*) AS row_count FROM plan_lag;
SELECT * FROM plan_lag;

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

SELECT 'plan_run_id' AS stage, COUNT(*) AS row_count FROM plan_run_id;
SELECT * FROM plan_run_id;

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

SELECT 'plan_run_length' AS stage, COUNT(*) AS row_count FROM plan_run_length;
SELECT * FROM plan_run_length;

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

SELECT 'plan_weekly' AS stage, COUNT(*) AS row_count FROM plan_weekly;
SELECT * FROM plan_weekly;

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

SELECT 'plan_agg' AS stage, COUNT(*) AS row_count FROM plan_agg;
SELECT * FROM plan_agg;

CREATE TEMP TABLE order_lines AS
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
        `order_detail` AS detail
    INNER JOIN
        `order_header` AS header
        USING (bu_cd, ord_num);

SELECT 'order_lines' AS stage, COUNT(*) AS row_count FROM order_lines;
SELECT * FROM order_lines;

CREATE TEMP TABLE order_mapped AS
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
        AND orders.order_week = bridge.snapshot_date;

SELECT 'order_mapped' AS stage, COUNT(*) AS row_count FROM order_mapped;
SELECT * FROM order_mapped;

CREATE TEMP TABLE order_sku_agg AS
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
        le_cd;

SELECT 'order_sku_agg' AS stage, COUNT(*) AS row_count FROM order_sku_agg;
SELECT * FROM order_sku_agg;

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

SELECT 'order_agg' AS stage, COUNT(*) AS row_count FROM order_agg;
SELECT * FROM order_agg;

CREATE TEMP TABLE usage_panel AS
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
        plan.plan_used,
        plan.plan_qty,

        -- 発注側
        COALESCE(orders.order_qty, 0)         AS order_qty,
        COALESCE(orders.ordered_sku_count, 0) AS ordered_sku_count,
        COALESCE(orders.has_order, FALSE)     AS has_order,

        -- 活用：意思入れなし、かつ発注あり
        CASE
            WHEN NOT plan.plan_used
                AND COALESCE(orders.has_order, FALSE)
                THEN TRUE
            ELSE FALSE
        END AS is_utilized
    FROM
        plan_agg AS plan
    LEFT JOIN
        order_agg AS orders
        ON  plan.bu_cd      = orders.bu_cd
        AND plan.sls_sum_id = orders.sls_sum_id
        AND DATE_TRUNC(plan.if_mt_oprn_date, WEEK(MONDAY)) = orders.order_week;

SELECT 'usage_panel' AS stage, COUNT(*) AS row_count FROM usage_panel;
SELECT * FROM usage_panel;

