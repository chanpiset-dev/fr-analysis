-- sku_bridge: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM sku_bridge) = 5 AS 'sku_bridge: count';
ASSERT NOT EXISTS (SELECT 1 FROM sku_bridge GROUP BY snapshot_date,bu_cd,sls_sum_id,itm_cd,cl_cd,sz_cd,le_cd HAVING COUNT(*) > 1) AS 'sku_bridge: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM sku_bridge WHERE snapshot_date IS NULL OR bu_cd IS NULL OR sls_sum_id IS NULL OR itm_cd IS NULL OR cl_cd IS NULL OR sz_cd IS NULL OR le_cd IS NULL) AS 'sku_bridge: null key';

-- item_master: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM item_master) = 5 AS 'item_master: count';
ASSERT NOT EXISTS (SELECT 1 FROM item_master GROUP BY bu_cd,itm_cd,yr_cd,ssn_cd HAVING COUNT(*) > 1) AS 'item_master: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM item_master WHERE bu_cd IS NULL OR itm_cd IS NULL OR yr_cd IS NULL OR ssn_cd IS NULL) AS 'item_master: null key';

-- target_sls_sum: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM target_sls_sum) = 4 AS 'target_sls_sum: count';
ASSERT NOT EXISTS (SELECT 1 FROM target_sls_sum GROUP BY bu_cd,sls_sum_id HAVING COUNT(*) > 1) AS 'target_sls_sum: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM target_sls_sum WHERE bu_cd IS NULL OR sls_sum_id IS NULL) AS 'target_sls_sum: null key';

-- plan_filtered: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_filtered) = 12 AS 'plan_filtered: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_filtered GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk HAVING COUNT(*) > 1) AS 'plan_filtered: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_filtered WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL) AS 'plan_filtered: null key';

-- plan_lag: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_lag) = 12 AS 'plan_lag: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_lag GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk HAVING COUNT(*) > 1) AS 'plan_lag: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_lag WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL) AS 'plan_lag: null key';

-- plan_run_id: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_run_id) = 12 AS 'plan_run_id: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_run_id GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk HAVING COUNT(*) > 1) AS 'plan_run_id: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_run_id WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL) AS 'plan_run_id: null key';

-- plan_run_length: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_run_length) = 12 AS 'plan_run_length: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_run_length GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk HAVING COUNT(*) > 1) AS 'plan_run_length: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_run_length WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL) AS 'plan_run_length: null key';

-- plan_weekly: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_weekly) = 12 AS 'plan_weekly: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_weekly GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date,frst_dy_of_wk HAVING COUNT(*) > 1) AS 'plan_weekly: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_weekly WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL) AS 'plan_weekly: null key';

-- plan_agg: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM plan_agg) = 4 AS 'plan_agg: count';
ASSERT NOT EXISTS (SELECT 1 FROM plan_agg GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date HAVING COUNT(*) > 1) AS 'plan_agg: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM plan_agg WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL) AS 'plan_agg: null key';

-- order_lines: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM order_lines) = 4 AS 'order_lines: count';
ASSERT NOT EXISTS (SELECT 1 FROM order_lines GROUP BY bu_cd,ord_num,ord_dtlc_num HAVING COUNT(*) > 1) AS 'order_lines: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM order_lines WHERE bu_cd IS NULL OR ord_num IS NULL OR ord_dtlc_num IS NULL) AS 'order_lines: null key';

-- order_mapped: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM order_mapped) = 4 AS 'order_mapped: count';
ASSERT NOT EXISTS (SELECT 1 FROM order_mapped GROUP BY bu_cd,ord_num,ord_dtlc_num,sls_sum_id HAVING COUNT(*) > 1) AS 'order_mapped: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM order_mapped WHERE bu_cd IS NULL OR ord_num IS NULL OR ord_dtlc_num IS NULL OR sls_sum_id IS NULL) AS 'order_mapped: null key';

-- order_sku_agg: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM order_sku_agg) = 3 AS 'order_sku_agg: count';
ASSERT NOT EXISTS (SELECT 1 FROM order_sku_agg GROUP BY bu_cd,sls_sum_id,order_week,itm_cd,cl_cd,sz_cd,le_cd HAVING COUNT(*) > 1) AS 'order_sku_agg: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM order_sku_agg WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR order_week IS NULL OR itm_cd IS NULL OR cl_cd IS NULL OR sz_cd IS NULL OR le_cd IS NULL) AS 'order_sku_agg: null key';

-- order_agg: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM order_agg) = 3 AS 'order_agg: count';
ASSERT NOT EXISTS (SELECT 1 FROM order_agg GROUP BY bu_cd,sls_sum_id,order_week HAVING COUNT(*) > 1) AS 'order_agg: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM order_agg WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR order_week IS NULL) AS 'order_agg: null key';

-- usage_panel: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM usage_panel) = 4 AS 'usage_panel: count';
ASSERT NOT EXISTS (SELECT 1 FROM usage_panel GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date HAVING COUNT(*) > 1) AS 'usage_panel: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM usage_panel WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL) AS 'usage_panel: null key';

-- usage_base: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM usage_base) = 4 AS 'usage_base: count';
ASSERT NOT EXISTS (SELECT 1 FROM usage_base GROUP BY bu_cd,sls_sum_id,if_mt_oprn_date HAVING COUNT(*) > 1) AS 'usage_base: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM usage_base WHERE bu_cd IS NULL OR sls_sum_id IS NULL OR if_mt_oprn_date IS NULL) AS 'usage_base: null key';

-- usage_agg: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM usage_agg) = 1 AS 'usage_agg: count';
ASSERT NOT EXISTS (SELECT 1 FROM usage_agg GROUP BY bu_cd,if_mt_oprn_date HAVING COUNT(*) > 1) AS 'usage_agg: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM usage_agg WHERE bu_cd IS NULL OR if_mt_oprn_date IS NULL) AS 'usage_agg: null key';

-- usage_summary: 件数・論理キー重複・キーNULL
ASSERT (SELECT COUNT(*) FROM usage_summary) = 1 AS 'usage_summary: count';
ASSERT NOT EXISTS (SELECT 1 FROM usage_summary GROUP BY bu_cd,if_mt_oprn_date HAVING COUNT(*) > 1) AS 'usage_summary: duplicate';
ASSERT NOT EXISTS (SELECT 1 FROM usage_summary WHERE bu_cd IS NULL OR if_mt_oprn_date IS NULL) AS 'usage_summary: null key';
ASSERT (SELECT SUM(ord_qty_pcs) FROM order_lines) = (SELECT SUM(ord_qty_pcs) FROM order_mapped) AS 'mapping quantity';
ASSERT (SELECT SUM(ord_qty_pcs) FROM order_mapped) = (SELECT SUM(order_qty) FROM order_agg) AS 'order quantity';
ASSERT (SELECT SUM(plan_qty) FROM plan_agg) = (SELECT SUM(plan_qty) FROM usage_panel) AS 'plan quantity';
ASSERT (SELECT COUNT(*) FROM plan_agg) = (SELECT COUNT(*) FROM usage_panel) AS 'left join population';
ASSERT (SELECT COUNTIF(is_utilized) FROM usage_panel) = 1 AS 'utilized count';
ASSERT (SELECT COUNTIF(has_order) FROM usage_panel) = 2 AS 'ordered count';
ASSERT (SELECT COUNTIF(plan_used) FROM usage_panel) = 1 AS 'adjusted count';
ASSERT (SELECT ABS(ordered_count_usage_rate-0.5)<1e-9 AND ABS(ordered_qty_usage_rate-1.0/3)<1e-9 AND ABS(overall_count_usage_rate-0.25)<1e-9 AND ABS(overall_qty_usage_rate-0.1)<1e-9 FROM usage_summary) AS 'four metrics';
