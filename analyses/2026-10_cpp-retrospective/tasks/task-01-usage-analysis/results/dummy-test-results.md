# ダミーデータ検証：期待結果（BigQuery未実行）

実装元コミット: 3456b2bfe564c71a2aa28c36e0a81d3df4839864。以下は手計算による期待値であり、BigQueryの実測値ではない。

## 実行方法
同じBigQueryセッションで tests/01〜04 を順番に実行する（または4ファイルを連結して1スクリプトとして実行）。TEMP TABLEのみ使用。各段階で全行と件数を出力する。ASSERT失敗時は原因を調査する。

## 入力概要
|販売集約|指数（3週）|週数量|限定|発注明細数量|対象|
|---|---|---:|---:|---|---|
|A|1,1,1|10|0|5,5|○|
|B|1.2,1.3,1.3|20|0|20|○|
|C|1.2,1.2,1.2|30|0|なし|○|
|D|1.2,1.2,1.2|40|1|0|○|
|E|1.2,1.2,1.2|40|0|なし|対象外|

## 全段階の期待件数
|CTE|期待行数|重点確認|実測|
|---|---:|---|---|
|sku_bridge|5|対応キー一意・参照日|未実行|
|item_master|5|単品属性の多重性|未実行|
|target_sls_sum|4|E除外・対象参照日|未実行|
|plan_filtered|12|対象週・計画重複|未実行|
|plan_lag|12|断面内の前行・週順序|未実行|
|plan_run_id|12|7日間隔・指数変化|未実行|
|plan_run_length|12|連続週数|未実行|
|plan_weekly|12|3条件OR・NULL|未実行|
|plan_agg|4|断面閾値・数量保存|未実行|
|order_lines|4|ヘッダー一意・有効発注|未実行|
|order_mapped|4|未紐付け・多重紐付け|未実行|
|order_sku_agg|3|同一SKU明細合算|未実行|
|order_agg|3|正数量SKU・取消|未実行|
|usage_panel|4|LEFT JOIN件数・数量|未実行|
|usage_base|4|出力キー・NULL|未実行|
|usage_agg|1|分子分母・数量重み|未実行|
|usage_summary|1|分母0・指標定義|未実行|

## 週別計画の期待値（各セルは3週分）
|販売集約|prev_adjst_val|run_id|run_length|plan_used|
|---|---|---|---|---|
|A|NULL,1,1|1,1,1|3,3,3|F,F,F|
|B|NULL,1.2,1.3|1,2,2|1,2,2|T,T,T|
|C|NULL,1.2,1.2|1,1,1|3,3,3|F,F,F|
|D|NULL,1.2,1.2|1,1,1|3,3,3|F,F,F|

## 発注集計（order_sku_agg / order_agg）
|販売集約|発注数量|正数量SKU数|has_order|
|---|---:|---:|---|
|A|10|1|TRUE|
|B|20|1|TRUE|
|D|0|0|FALSE|

## plan_agg / usage_panel / usage_base
|販売集約|週数|意思入れ週数|意思入れなし週数|意思入れ率|plan_qty|plan_used|order_qty|has_order|is_utilized|
|---|---:|---:|---:|---:|---:|---|---:|---|---|
|A|3|0|3|0|30|FALSE|10|TRUE|TRUE|
|B|3|3|0|1|60|TRUE|20|TRUE|FALSE|
|C|3|0|3|0|90|FALSE|0|FALSE|FALSE|
|D|3|0|3|0|120|FALSE|0|FALSE|FALSE|

## usage_agg / usage_summary
|項目|期待値|
|---|---:|
|total_count|4|
|ordered_count|2|
|utilized_count|1|
|unadjusted_count|3|
|total_plan_qty|300|
|unadjusted_plan_qty|240|
|utilized_plan_qty|30|
|ordered_qty|30|
|utilized_order_qty|10|
|ordered_count_usage_rate|0.5|
|ordered_qty_usage_rate|1/3|
|overall_count_usage_rate|0.25|
|overall_qty_usage_rate|0.1|

未カバー：境界0.9/1.1、限定単独条件（Dは連続条件も成立）、売変単独、欠週、NULL、負数量、複数事業・断面、分母0、マスタ多重・未紐付け。追加ケースが必要。本番仕様は未確定。
