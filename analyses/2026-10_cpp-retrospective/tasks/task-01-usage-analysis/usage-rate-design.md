# CPP活用率 — データ設計・実装合意案

既存の [データ理解](data-understanding.md) と [原資料準拠設計](../../docs/cpp-retrospective.md) を補完する新規資料。今回のヒアリング結果を発注仕様に優先適用する。公開用の合成データのみ使用。SQLはBigQuery Standard SQLの例であり実環境未実行。

## 1. 目的・ヒアリング結果

事業・販売集約・計画断面ごとに意思入れと当週発注の有無を判定し、4種類の活用率を算出する。

### 1.1 発注側

| No. | 確認事項 | 質問 | 回答・設計方針 |
|---|---|---|---|
| 1 | 発注有無 | SKU別の発注数量を販売集約単位で合算し、正であれば発注ありとしてよいか？ | はい。事業・販売集約・発注作成週単位の合算値で判定する。 |
| 3 | 発注明細 | 同一発注番号・同一SKUで明細番号が異なる場合、数量を合算してよいか？ | 合算してよい。複数明細の発生理由は未確定だが、今回は発注有無の判定が目的。 |
| 4 | 発注の仕組み | 国別事業ごとの発注か、ブランド単位の一括発注か？ | 原則として国別事業単位。欧州は一つの事業として扱う。 |
| 5 | 事業との紐付け | 発注データから国別事業を特定できるか？ | 事業コード（bu_cd）を利用できる。ブランド単位ではない。 |
| — | SKUの特定 | SKUをどの情報で特定するか？ | 事業・単品コード・色・サイズ・レングスの5項目を使用する。 |
| — | 販売集約への変換 | SKUから販売集約へどのように変換するか？ | 販売集約・SKU紐付けマスタを使用し、直接変換する。計画集約は経由しない。 |

### 1.2 計画側

| 確認事項 | 設計方針 | 状況 |
|---|---|---|
| 計画情報の取得 | 販売集約別計画履歴TVFから直接取得する。 | 使用カラム提示済み |
| 意思入れ判定 | 意思入れ指数・限定情報・売変率から週別に判定する。 | 原資料の条件を使用。集約判定の閾値は暫定 |
| 集計粒度 | 事業・販売集約・計画断面単位に集計する。 | 設計方針 |
| 計画数量 | sls_qtyを対象販売週で合算する。 | 正式計画数量との同義性は要確認 |
| 対象範囲 | CPP連携対象・対象販売期間をTVFの取得条件で制御する。 | 取得条件は要確認 |

### 1.3 計画と発注の紐付け

| No. | 確認事項 | 質問 | 回答・設計方針 |
|---|---|---|---|
| 2 | 発注作成日と断面 | 発注作成日が属する週（月曜日）の計画断面と紐付けてよいか？ | はい。発注作成日を週初に変換する。 |
| — | 紐付けキー | どの粒度で計画と発注を紐付けるか？ | 事業・販売集約・断面週の3キーを使用する。 |
| — | 結合方法 | 発注がない計画も分析対象に残すか？ | 計画を母集団とするLEFT JOINを採用する設計。取得・対応の完全性確認後に未結合を発注なしとする。 |

No.は当初のヒアリング質問番号。番号なしの項目は追加の設計方針であり、ヒアリング回答とは区別する。実データでの一意性・完全性は未検証。

## 2. データフロー

```mermaid
flowchart TD
  subgraph P[計画側]
    A[販売集約別計画履歴TVF] --> B[週別意思入れ判定]
    B --> C[事業・販売集約・断面別計画]
  end
  subgraph O[発注側]
    D[発注ヘッダー] --> H[SKU別発注明細]
    E[発注明細] --> H
    G["SKU構成マスタ<br/>単品 *_itm・色 *_cl・サイズ *_sz・レングス *_le"] --> H
    H --> I[SKUから販売集約へ変換]
    M["販売集約・SKU紐付けマスタ<br/>*_skus_in_sls_sku"] --> I
    I --> J[事業・販売集約・発注作成週別集計]
  end
  C --> K[事業・販売集約・断面週でLEFT JOIN]
  J --> K
  K --> L[活用率算出用データ]
  L --> R1[全体・件数]
  L --> R2[全体・数量]
  L --> R3[発注あり・件数]
  L --> R4[発注あり・数量]
```

## 3. 入力テーブル・カラム

物理テーブル名はマスクし、SQLでは正規化済みの論理名を使用する。

| SQL名 | 取得元・意味 | 粒度 |
|---|---|---|
| plan_weekly | 販売集約別計画履歴TVF（対象断面・対象シーズン抽出済み） | 事業・販売集約・断面・販売週 |
| order_lines | *_hdr、*_dtlc、*_itm、色・サイズ・レングスマスタから生成した有効発注明細 | 事業・発注番号・明細番号 |
| sku_bridge | SKU・販売集約対応履歴 | 事業・SKU構成・対応週 |

### 計画側

| カラム | 意味 |
|---|---|
| bu_cd | 事業 |
| sls_sum_id | 販売集約ID |
| if_mt_oprn_date | 計画断面日 |
| frst_dy_of_wk | 販売対象週 |
| adjst_val | 意思入れ指数 |
| sls_qty | 週別計画数量 |
| prom_perd | 限定期間指標 |
| mkdn_rtio | 売変率 |

### 発注側

| カラム | 意味・取得元 |
|---|---|
| bu_cd | 事業 |
| ord_num | 発注番号（ヘッダー・明細結合） |
| ord_dtlc_num | 明細番号 |
| item_cd | 単品コード（*_itm、仮の列名） |
| color_cd | 色コード（仮名） |
| size_cd | サイズコード（仮名） |
| length_cd | レングスコード（仮名） |
| ord_create_date | 発注作成日 |
| ord_qty_pcs | 発注数量 |

ヘッダーと明細の実際の複合キー、各マスタとの物理結合キー、有効発注抽出条件は原SQL・実スキーマで確認する。仮の物理キーを断定しない。order_lines はその結合後の入力で、明細を数量で重複排除しない。

sku_bridge は bu_cd、item_cd、color_cd、size_cd、length_cd、link_week（対応週）、sls_sum_id を持つ想定。発注週時点の対応を使う設計案。

## 4. ER図（論理モデル）

```mermaid
erDiagram
    PLAN_WEEKLY["週別販売計画"]
    PLAN_AGG["断面別販売計画"]
    SKU_BRIDGE["販売集約SKU対応マスタ"]
    ORDER_LINES["SKU別発注明細"]
    ORDER_AGG["週別販売集約発注"]
    USAGE_PANEL["活用率算出用データ"]
    PLAN_WEEKLY }|--|| PLAN_AGG : "販売週を集計"
    SKU_BRIDGE ||--o{ ORDER_LINES : "事業・SKU・対応週"
    ORDER_LINES }|--|| ORDER_AGG : "販売集約・週へ集計"
    PLAN_AGG |o..o| ORDER_AGG : "共通3キーで結合"
    PLAN_AGG ||--|| USAGE_PANEL : "計画を基準に保持"
    PLAN_AGG {
      string bu_cd PK
      string sls_sum_id PK
      date snapshot_date PK
      bool used
      numeric plan_qty
    }
    ORDER_AGG {
      string bu_cd PK
      string sls_sum_id PK
      date order_week PK
      numeric order_qty
      bool has_order
    }
    USAGE_PANEL {
      string bu_cd PK
      string sls_sum_id PK
      date snapshot_date PK
      bool used
      bool has_order
      numeric plan_qty
    }
```

PKは複合論理キー。対応履歴の一意性と対象範囲を検証した場合の関係。計画なしの発注は別途監査し、活用率の母集団には加えない。

### ER図の読み方

- `||`：必ず1行（1対1）
- `o|`：0または1行
- `o{`：0行以上（0対多）
- `|{`：1行以上（1対多）
- `PK`：主キー。複数のPK列を組み合わせて1行を特定する。

例えば、断面別販売計画1行には複数の販売週が対応する。一方、集計後の発注は同じ事業・販売集約・断面週に最大1行だけ対応する。

図の日本語名はSQLの論理名に対応する。週別販売計画 = plan_weekly、断面別販売計画 = plan_agg、販売集約SKU対応マスタ = sku_bridge、SKU別発注明細 = order_lines、週別販売集約発注 = order_agg、活用率算出用データ = usage_panel。

計画と発注は集計後に共通3キーで最大1対1。計画のみ、発注のみのキーも存在し得る。計画を母集団とするためLEFT JOINを採用する。INNER JOINでは発注情報のない計画が消え、全体活用率の母集団が変わる。発注取得・対応の完全性確認後に限り未結合を発注なしとする。

マスタ名は公開用に部分マスク。レングスマスタの接尾辞は今回提示された表記を使用し、物理名は実装時に確認する。

## 5. ダミーデータと一連のSQL

以下のSQLブロックを同じBigQueryスクリプトで順番に実行する想定。合成例では全行CPP連携済み、販売期間は4週、対象シーズンは一つ、正式計画数量と計画数量は同じと仮定する。実際のTVF引数・型・対象抽出は未確認。

### 5.1 入力を作成

計画断面は2027-01-04、販売週は2027-02-01から4週。全て架空の事業・商品コード。

| 集約 | 週別指数 | 週別数量 | 限定・売変 |
|---|---|---|---|
| A | 1.00, 1.25, 1.25, 1.25 | 50,50,50,50 | なし |
| B | 1.00, 1.30, 1.00, 1.00 | 100,100,100,100 | なし |
| C | 1.00, 1.30, 1.00, 1.00 | 25,25,25,25 | 第2週限定 |
| D | 1.00, 0.80, 1.00, 1.00 | 75,75,75,75 | なし |

```sql
CREATE TEMP TABLE plan_weekly AS
SELECT
  'B01' AS bu_cd,
  g.id AS sls_sum_id,
  DATE '2027-01-04' AS if_mt_oprn_date,
  DATE_ADD(DATE '2027-02-01', INTERVAL w WEEK) AS frst_dy_of_wk,
  g.idx[OFFSET(w)] AS adjst_val,
  g.qty AS sls_qty,
  IF(g.id = 'C' AND w = 1, 1, 0) AS prom_perd,
  0 AS mkdn_rtio
FROM UNNEST([
  STRUCT('A' AS id, [NUMERIC '1',1.25,1.25,1.25] AS idx, 50 AS qty),
  STRUCT('B', [NUMERIC '1',1.30,1,1], 100),
  STRUCT('C', [NUMERIC '1',1.30,1,1], 25),
  STRUCT('D', [NUMERIC '1',0.80,1,1], 75)
]) AS g
CROSS JOIN UNNEST(GENERATE_ARRAY(0,3)) AS w;

-- ヘッダー・明細・商品マスタ結合後の合成入力
CREATE TEMP TABLE order_lines AS
SELECT 'B01' AS bu_cd, x.*,
  'RED' AS color_cd, 'M' AS size_cd, 'STD' AS length_cd
FROM UNNEST([
  STRUCT('O1' AS ord_num, 1 AS ord_dtlc_num, 'I1' AS item_cd,
         DATE '2027-01-05' AS ord_create_date, 100 AS ord_qty_pcs),
  STRUCT('O1', 2, 'I1', DATE '2027-01-05', 100),
  STRUCT('O1', 3, 'I1', DATE '2027-01-05', 50),
  STRUCT('O2', 1, 'I2', DATE '2027-01-06', 20),
  STRUCT('O3', 1, 'I3', DATE '2027-01-06', 80),
  STRUCT('O4', 1, 'I4', DATE '2027-01-07', 0)
]) AS x;

CREATE TEMP TABLE sku_bridge AS
SELECT 'B01' AS bu_cd, x.*,
  'RED' AS color_cd, 'M' AS size_cd, 'STD' AS length_cd,
  DATE '2027-01-04' AS link_week
FROM UNNEST([
  STRUCT('I1' AS item_cd, 'A' AS sls_sum_id),
  STRUCT('I2', 'A'), STRUCT('I3', 'B'), STRUCT('I4', 'C')
]) AS x;
```

### 5.2 計画：週別意思入れ判定

入力 plan_weekly → 出力 weekly_adjustment（同じ週別粒度）。

以下のいずれかに該当する週は意思入れなし（OR条件）。
1. 0.9 < adjst_val < 1.1（境界を含まない）。
2. 同じ指数が3週以上連続。
3. 限定期間指標または売変率が正。

```sql
ASSERT NOT EXISTS (
  SELECT 1 FROM plan_weekly GROUP BY 1,2,3,4 HAVING COUNT(*) > 1
) AS 'Duplicate plan week';
ASSERT NOT EXISTS (
  SELECT 1 FROM plan_weekly
  WHERE bu_cd IS NULL OR sls_sum_id IS NULL
    OR if_mt_oprn_date IS NULL OR frst_dy_of_wk IS NULL
    OR adjst_val IS NULL OR sls_qty IS NULL OR sls_qty < 0
    OR prom_perd IS NULL OR mkdn_rtio IS NULL
    OR if_mt_oprn_date != DATE_TRUNC(if_mt_oprn_date,WEEK(MONDAY))
    OR frst_dy_of_wk != DATE_TRUNC(frst_dy_of_wk,WEEK(MONDAY))
) AS 'Invalid plan input';

CREATE TEMP TABLE weekly_adjustment AS
WITH previous_week AS (
  SELECT *,
    LAG(adjst_val) OVER w AS prev_index,
    LAG(frst_dy_of_wk) OVER w AS prev_week
  FROM plan_weekly
  WINDOW w AS (
    PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date
    ORDER BY frst_dy_of_wk
  )
),
run_ids AS (
  SELECT *,
    SUM(IF(adjst_val = prev_index
      AND DATE_DIFF(frst_dy_of_wk,prev_week,DAY)=7,0,1))
    OVER (
      PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date
      ORDER BY frst_dy_of_wk ROWS UNBOUNDED PRECEDING
    ) AS run_id
  FROM previous_week
),
run_lengths AS (
  SELECT *,
    COUNT(*) OVER (
      PARTITION BY bu_cd,sls_sum_id,if_mt_oprn_date,run_id
    ) AS run_length
  FROM run_ids
)
SELECT *,
  NOT (
    (adjst_val > NUMERIC '0.9' AND adjst_val < NUMERIC '1.1')
    OR run_length >= 3
    OR prom_perd > 0 OR mkdn_rtio > 0
  ) AS has_manual_adjustment
FROM run_lengths;
```

| 集約 | W1 | W2 | W3 | W4 | 理由 |
|---|---|---|---|---|---|
| A | なし | なし | なし | なし | 許容範囲・3週連続 |
| B | なし | あり | なし | なし | W2のみ条件外 |
| C | なし | なし | なし | なし | W2限定 |
| D | なし | あり | なし | なし | W2のみ条件外 |

### 5.3 計画：販売集約・断面単位へ集計

意思入れ率 = 意思入れあり週数 / 全対象週数。0%なら活用あり、0%超なら活用なし（既存設計の暫定閾値。原資料の「0%以上」は要確認）。

```sql
CREATE TEMP TABLE plan_agg AS
SELECT bu_cd, sls_sum_id, if_mt_oprn_date AS snapshot_date,
  COUNT(*) AS target_weeks,
  COUNTIF(has_manual_adjustment) AS adjusted_weeks,
  SAFE_DIVIDE(COUNTIF(has_manual_adjustment),COUNT(*)) AS adjustment_rate,
  COUNTIF(has_manual_adjustment)=0 AS used,
  SUM(sls_qty) AS plan_qty
FROM weekly_adjustment
GROUP BY bu_cd,sls_sum_id,snapshot_date;
```

| 集約 | 意思入れ週数 | 意思入れ率 | 活用 | 計画数量 |
|---|---:|---:|---|---:|
| A | 0/4 | 0% | あり | 200 |
| B | 1/4 | 25% | なし | 400 |
| C | 0/4 | 0% | あり | 100 |
| D | 1/4 | 25% | なし | 300 |

### 5.4 発注：SKUから販売集約へ変換

入力 order_lines、sku_bridge → 出力 mapped_orders（明細粒度）。明細を維持し、同一SKUの異なる明細も合算対象とする。

```sql
ASSERT NOT EXISTS (
  SELECT 1 FROM order_lines
  GROUP BY bu_cd,ord_num,ord_dtlc_num HAVING COUNT(*) > 1
) AS 'Duplicate order line';
ASSERT NOT EXISTS (
  SELECT 1 FROM order_lines
  WHERE bu_cd IS NULL OR ord_num IS NULL OR ord_dtlc_num IS NULL
    OR ord_create_date IS NULL OR ord_qty_pcs IS NULL
) AS 'Invalid order input';

CREATE TEMP TABLE mapped_orders AS
SELECT o.*, b.sls_sum_id,
  DATE_TRUNC(o.ord_create_date,WEEK(MONDAY)) AS order_week
FROM order_lines AS o
LEFT JOIN sku_bridge AS b
  ON o.bu_cd=b.bu_cd
  AND o.item_cd=b.item_cd
  AND o.color_cd=b.color_cd
  AND o.size_cd=b.size_cd
  AND o.length_cd=b.length_cd
  AND DATE_TRUNC(o.ord_create_date,WEEK(MONDAY))=b.link_week;

ASSERT NOT EXISTS (
  SELECT 1 FROM mapped_orders
  GROUP BY bu_cd,ord_num,ord_dtlc_num
  HAVING COUNT(*) != 1 OR COUNTIF(sls_sum_id IS NULL)>0
) AS 'Missing or ambiguous SKU mapping';
```

| 発注番号 | 明細 | SKUの単品部分 | 集約 | 作成日 | 数量 |
|---|---:|---|---|---|---:|
| O1 | 1 | I1 | A | 1/5 | 100 |
| O1 | 2 | I1 | A | 1/5 | 100 |
| O1 | 3 | I1 | A | 1/5 | 50 |
| O2 | 1 | I2 | A | 1/6 | 20 |
| O3 | 1 | I3 | B | 1/6 | 80 |
| O4 | 1 | I4 | C | 1/7 | 0 |

### 5.5 発注：販売集約・週単位へ集計

```sql
CREATE TEMP TABLE order_agg AS
SELECT bu_cd,sls_sum_id,order_week,
  SUM(ord_qty_pcs) AS order_qty,
  SUM(ord_qty_pcs)>0 AS has_order
FROM mapped_orders
GROUP BY bu_cd,sls_sum_id,order_week;
```

| 集約 | 発注作成週 | 合算数量 | 発注あり |
|---|---|---:|---|
| A | 1/4 | 270 | TRUE |
| B | 1/4 | 80 | TRUE |
| C | 1/4 | 0 | FALSE |

Dは発注明細なし。発注取得が完全なら結合時にFALSEとなる。

### 5.6 計画と発注の結合

共通キーは bu_cd、sls_sum_id、snapshot_date = order_week。販売対象週と発注作成週を直接結合しない。

```sql
CREATE TEMP TABLE usage_panel AS
SELECT p.*,
  COALESCE(o.has_order,FALSE) AS has_order,
  COALESCE(o.order_qty,0) AS order_qty
FROM plan_agg AS p
LEFT JOIN order_agg AS o
  ON p.bu_cd=o.bu_cd
  AND p.sls_sum_id=o.sls_sum_id
  AND p.snapshot_date=o.order_week;

ASSERT (SELECT COUNT(*) FROM usage_panel)
     = (SELECT COUNT(*) FROM plan_agg) AS 'Join fanout';
```

全行事業B01・断面1/4。

| 集約 | 活用あり | 発注あり | 計画数量 | 発注数量 |
|---|---|---|---:|---:|
| A | TRUE | TRUE | 200 | 270 |
| B | FALSE | TRUE | 400 | 80 |
| C | TRUE | FALSE | 100 | 0 |
| D | FALSE | FALSE | 300 | 0 |

## 6. 活用率の計算

原資料の4指標を維持する。発注数量は発注有無判定専用であり数量ベース活用率の重みではない。

| 指標 | 計算式（分子 / 分母） | 合成例 |
|---|---|---|
| 全体・件数 | 活用あり集約数 / 全対象集約数 | 2/4 = 50% |
| 全体・数量 | 活用あり計画数量 / 全対象計画数量 | 300/1000 = 30% |
| 発注あり・件数 | 発注ありかつ活用あり集約数 / 発注あり集約数 | 1/2 = 50% |
| 発注あり・数量 | 発注ありかつ活用あり正式計画数量 / 発注あり正式計画数量 | 200/600 = 33.33% |

正式計画数量と sls_qty の合計が同じという合成例の仮定で④を計算。異なる場合は正式計画数量の取得が必要。

補足指標（原資料4指標とは別）：発注ありかつ活用あり / 全対象 = 1/4 = 25%。全対象のうち実際に発注もあった割合を把握する場合に使用。採用は別途合意。

```sql
-- 入力 usage_panel、出力 usage_summary
-- 正式計画数量 = plan_qty と仮定した合成例
CREATE TEMP TABLE usage_summary AS
WITH totals AS (
  SELECT bu_cd,snapshot_date,
    COUNT(*) AS total_n,
    COUNTIF(used) AS used_n,
    SUM(plan_qty) AS total_qty,
    SUM(IF(used,plan_qty,0)) AS used_qty,
    COUNTIF(has_order) AS ordered_n,
    COUNTIF(has_order AND used) AS ordered_used_n,
    SUM(IF(has_order,plan_qty,0)) AS ordered_plan_qty,
    SUM(IF(has_order AND used,plan_qty,0)) AS ordered_used_plan_qty
  FROM usage_panel
  GROUP BY bu_cd,snapshot_date
)
SELECT *,
  SAFE_DIVIDE(used_n,total_n) AS count_rate,
  SAFE_DIVIDE(used_qty,total_qty) AS qty_rate,
  SAFE_DIVIDE(ordered_used_n,ordered_n) AS ordered_count_rate,
  SAFE_DIVIDE(ordered_used_plan_qty,ordered_plan_qty) AS ordered_qty_rate
FROM totals;

SELECT * FROM usage_summary ORDER BY bu_cd,snapshot_date;
```

分母0はNULL（算出対象なし）。事業横断の集計は分子・分母を合算して再計算し、率の単純平均はしない。

```mermaid
flowchart TD
  P[全対象4集約] --> U[活用あり A・C]
  P --> O[発注あり A・B]
  O --> OU[発注ありかつ活用あり A]
  U --> R1[件数 50%・数量 30%]
  OU --> R2[発注件数 50%・正式計画数量重み 33.33%]
```

図の正式計画数量重みは「発注あり集約の正式計画数量による重み」を意味し、実発注数量ではない。

## 7. 実装前の確認・合意

| 確認 | 判定基準 |
|---|---|
| 計画の一意性 | 事業・販売集約・断面・販売週で重複なし |
| 対象母集団 | TVF取得条件でCPP連携済み・対象年シーズンを抽出可能か |
| 対象販売期間 | TVFが開始〜終了週を欠測なく返すか。内部の週欠損だけでなく両端も確認 |
| 正式計画数量 | sls_qty の合計と同義か |
| 事業・販売集約ID | 両系統で同じコード体系か。年・シーズンでIDが再利用されるならキーを追加 |
| SKU対応 | 発注週の1SKUが1販売集約に対応し、未対応・多重対応がない |
| 発注の完全性 | 有効状態、取消、取得期間、週の締めを確認。未取得を発注なしにしない |
| 物理結合 | ヘッダー・明細・各マスタのキーとコード型、NULLレングスの扱いを確認 |
| 意思入れ閾値 | 0%超を意思入れありとする暫定案を合意 |
| 断面 | 月曜の日付で一致すること |

構造上は共通3キーで結合可能。実データでの一意性・完全性は未検証。上記の前提が成立すれば追加の計画集約経由処理は不要。旧設計は履歴として残し、本資料の発注仕様を新しい実装案とする。
