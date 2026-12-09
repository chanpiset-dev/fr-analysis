-- 同一BigQueryセッションで実行する。永続テーブルを変更しない。
CREATE TEMP TABLE w1_skus_in_sls_sku AS
SELECT DATE '2026-06-01' AS snapshot_date, 'BU' AS bu_cd, x AS sls_sum_id,
       x AS itm_cd, 'C' AS cl_cd, 'S' AS sz_cd, 'L' AS le_cd
FROM UNNEST(['A','B','C','D','E']) AS x;

CREATE TEMP TABLE fixture_item_master AS
SELECT 'BU' AS bu_cd, x AS itm_cd, IF(x='E',2025,2026) AS yr_cd, 1 AS ssn_cd
FROM UNNEST(['A','B','C','D','E']) AS x;

CREATE TEMP TABLE plan_snapshot AS
SELECT 'BU' AS bu_cd, x AS sls_sum_id, DATE '2026-06-01' AS if_mt_oprn_date,
       week AS frst_dy_of_wk,
       CASE WHEN x='A' THEN 1.0 WHEN x='B' AND week=DATE '2026-06-01' THEN 1.2
            WHEN x='B' THEN 1.3 ELSE 1.2 END AS adjst_val,
       CASE x WHEN 'A' THEN 10 WHEN 'B' THEN 20 WHEN 'C' THEN 30 ELSE 40 END AS sls_qty,
       IF(x='D',1,0) AS prom_perd, 0 AS mkdn_rtio
FROM UNNEST(['A','B','C','D','E']) AS x
CROSS JOIN UNNEST(GENERATE_DATE_ARRAY(DATE '2026-06-01',DATE '2026-06-15',INTERVAL 7 DAY)) AS week;

CREATE TEMP TABLE order_header AS
SELECT 'BU' AS bu_cd, x AS ord_num, DATE '2026-06-02' AS ord_create_date
FROM UNNEST(['A','B','D']) AS x;

CREATE TEMP TABLE order_detail AS
SELECT 'BU' AS bu_cd, x AS ord_num, n AS ord_dtlc_num, x AS itm_cd,
       'C' AS cl_cd, 'S' AS sz_cd, 'L' AS le_cd,
       CASE x WHEN 'A' THEN 5 WHEN 'B' THEN 20 ELSE 0 END AS ord_qty_pcs
FROM UNNEST(['A','B','D']) AS x
CROSS JOIN UNNEST(IF(x='A',[1,2],[1])) AS n;
