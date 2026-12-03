# CPP振り返り分析 — 統合分析設計書 V2（公開用一般化版）

実データ未検証。計算例は合成データ。判定条件は原資料 §2-2 と会議追記に基づく。物理名・内部資料・実際の対象期間は公開しない。原資料の公開用アーカイブは機密範囲の確認後に作成する。

## 目次
- [1. 背景・スケジュール](#v2-1)
- [2. 全体フロー](#v2-2)
- [3. Task 1：活用率](#v2-3)
- [4. データ処理・SQL](#v2-4)
- [5. 可視化・確認](#v2-5)
- [6. Task 2・3](#v2-6)
- [7. 実装前確認](#v2-7)

<a name="v2-1"></a>

## 1. 背景・スケジュール

予測がそのまま使われる割合を把握し、異常波形の特定と改善につなげる。

![工数見積もり（所要日数）](figures/v2-effort-schedule.svg)

所要日数のみ表示。Task 2の計画値分析では紐づくCPP波形も特定する。異常パターン定義・影響範囲特定の具体的な作業は直前タスクの成果次第。Task 3の要因検証の工数は未定。

<a name="v2-2"></a>

## 2. 全体フロー

```mermaid
flowchart TD
 A[断面別の計画取得] --> B[Task 1 活用率]
 B --> C[Task 2-i 意思入れ箇所・業務違和感]
 D[Task 2-ii CPP予実誤差] --> E[Task 2-iii 異常分類・影響範囲]
 C --> E
 E --> F[Task 3 要因検証・改善策]
```

Task 2-ii は並行着手可能。Task 1 は販売集約、Task 2-ii は計画集約を直接評価する。

<a name="v2-3"></a>

## 3. Task 1：活用率

**意思入れなし＝活用あり（本分析の操作的定義）。** 自動調整・限定売変を除いた人手調整の推定であり、利用ログによる直接測定ではない。

- 対象：CPP波形が連携された販売集約。事業・年・シーズン別。
- 断面：プレ〜インの週次（月曜）計画取得時点。
- 対象週：各集約の販売開始週〜販売終了週（両端含む）。
- 断面日と対象週は異なる。発注週は発注日を月曜始まりに変換。

### 3.1 週別判定（OR）

```mermaid
flowchart TD
 A[販売集約の対象週] --> B{条件1 OR 条件2 OR 条件3}
 B -->|一つでも真| C[意思入れなし]
 B -->|全て偽| D[意思入れあり]
 B -->|真なし・不明あり| E[判定不能]
```

| 条件 | 意味 |
|---|---|
| 1 | $`0.9 < x < 1.1`$（意思入れ指数が許容範囲内） |
| 2 | 同一指数が3週以上連続する週 |
| 3 | 限定期間指標が正、または値引率が正の週 |

原資料 §2-2 の条件を論理名で再記述。$`x`$ は意思入れ指数。条件はORであり、1つでも成立すれば意思入れなし。限定・売変では指数が必ず入るため無視する。限定・売変以外にも、標準計画数量に総量を合わせる自動調整や、店舗調整係数の変更が将来週に継続するケースがある。自動調整設定の履歴は取得できず、設定が無効でも意思入れなしの場合があるため、設定フラグ自体を活用率に使わない。

判定パラメータは設定テーブルで管理。上記の条件を合成例に適用する。境界値は範囲外。連続判定は同一断面・集約の連続する対象週全体に適用し、欠測週で途切れる。

| 週 | 指数 | 限定 | 判定理由 | 意思入れ |
|---|---:|---|---|---|
| 1 | 1.00 | なし | 許容範囲 | なし |
| 2 | 1.04 | なし | 許容範囲 | なし |
| 3〜5 | 1.25 | なし | 同一値3週 | なし |
| 6 | 0.80 | なし | 全条件偽 | あり |
| 7 | 1.35 | あり | 限定 | なし |
| 8 | 1.00 | なし | 許容範囲 | なし |

意思入れ率 = 1/8 = 12.5%。限定・売変週も分母に含む。

### 3.2 集約判定

販売集約 $`i`$ の対象週数 $`N`$、意思入れあり週数 $`a`$、判定不能週数 $`m`$ とする。

```math
r_i=\frac{a}{N},\qquad r_i^{\mathrm{upper}}=\frac{a+m}{N}.
```

閾値を $`h`$ とする（初期案 $`h=0`$）。

- $`\frac{a}{N}>h`$：意思入れあり（活用なし）。
- $`\frac{a+m}{N}\le h`$：意思入れなし（活用あり）。
- その他：判定不能。$`N=0`$ も判定不能。
- 原資料 §2-2 の「0%以上（暫定案）」は、0%の集約も意思入れありになるため、会議追記の0%超を採用する。

### 3.3 4指標

| 指標 | 分子 | 分母 |
|---|---|---|
| 件数 | 活用あり集約数 | CPP連携集約数 |
| 数量 | 活用あり集約の計画数量 | 全CPP連携集約の計画数量 |
| 件数・発注あり | 当週発注ありかつ活用あり集約数 | 当週発注あり集約数 |
| 数量・発注あり | 当週発注ありかつ活用あり集約のオフィシャル計画数量 | 当週発注あり集約のオフィシャル計画数量 |

発注ありの母集団もCPP連携集約に限定。数量は発注数量ではない。計画数量とオフィシャル計画数量は別列で保持し、取得元・期間を確認する。

判定不能を分母から除外しない。対象集合 U、活用あり集合 Y、判定不能集合 M、非負重み w（件数なら1）について：

```math
L=\frac{\sum_{i\in Y}w_i}{\sum_{i\in U}w_i},\quad
H=\frac{\sum_{i\in Y\cup M}w_i}{\sum_{i\in U}w_i}.
```

L,H は活用率の下限・上限。全判定可能なら一致。分母ゼロは未定義。重み欠測や発注対象集合が不確定なら該当指標を保留。

### 3.4 合成計算例

| 集約 | 週別指数（8週） | 計画数量 | オフィシャル数量 | 当週発注 | 活用 |
|---|---|---:|---:|---|---|
| A | 1, 1.04, 1.25, 1.25, 1.25, 0.8, 1.35, 1 | 300 | 300 | あり | なし |
| B | 1, 1, 1, 1, 1, 1, 1, 1 | 200 | 200 | あり | あり |
| C | 1, 1, 1, 1, 1, 1, 1, 1 | 100 | 100 | なし | あり |
| D | 1, 1, 1, 1, 1, 1, 1, 1 | 100 | 100 | あり | あり |
| E | 1, 1, 1, 1, 1, 1.3, 1, 1 | 300 | 300 | なし | なし |

Aの第7週のみ限定、他は全て限定・売変なし。全対象CPP連携済み、欠測なし。数量は合成例で同値とした。

![4指標の合成結果](figures/v2-usage-rates.svg)

件数 3/5=60%、数量 400/1000=40%、発注あり件数 2/3=66.7%、発注あり数量 300/600=50%。数量規模の大きい集約で活用が低い可能性を確認する。

<a name="v2-4"></a>

## 4. データ処理・SQL（論理名）

**出典区分：** 以下のSQLは原資料の参考SQLの逐語引用ではなく、業務条件を実装するための新規テンプレート。実行未検証。原資料の参照クエリは販売集約・計画集約の対応を扱う。

```mermaid
flowchart TD
 A[計画履歴TVF] --> B[plan_snapshot]
 C[CPP連携対象・販売期間] --> D[expected_weeks]
 B --> E[weekly_adjustment]
 D --> E
 E --> F[aggregate_usage]
 G[発注ヘッダー] --> I[order_events]
 H[発注明細・SKU属性] --> I
 J[発注週SKU対応履歴] --> K[aggregate_orders]
 I --> K
 F --> L[usage_panel]
 K --> L
 L --> M[usage_summary]
```

| テーブル | キー（論理） | 主な列 |
|---|---|---|
| plan_snapshot | 事業・年・シーズン・販売集約・断面・週 | 指数、限定、売変、計画数量 |
| eligible_groups | 同上（週なし） | CPP連携、販売開始終了週、属性、両数量 |
| expected_weeks | 同 plan_snapshot | 全対象週 |
| weekly_adjustment | 同 plan_snapshot | 連続週数、各条件、判定 |
| order_events | 発注明細の一意キー | SKU、事業、発注日、数量、状態 |
| sku_sales_bridge | 事業・発注週・SKU・販売集約 | 対応履歴 |
| aggregate_orders | 事業・年・シーズン・販売集約・発注週 | 発注有無、紐付け品質 |
| usage_panel | 同 eligible_groups | 活用判定、発注有無、数量 |
| usage_summary | 事業・年・シーズン・断面・属性 | 分子、分母、率、判定不能数 |

### 4.1 TVF取得

TVF（引数付きテーブル関数）に各月曜を渡し、断面日を付与して保存。日付は設定値。保存先は事前作成し、明示列・型を合わせる。空結果の妥当性、重複、取得失敗を確認後、断面単位で置換する。

```sql
-- BigQuery script template; physical schema and signature unverified.
DECLARE start_date DATE DEFAULT DATE '2027-01-04';
DECLARE end_date DATE DEFAULT DATE '2027-03-29';
FOR s IN (
 SELECT d FROM UNNEST(GENERATE_DATE_ARRAY(
   start_date,end_date,INTERVAL 7 DAY)) d
) DO
 EXECUTE IMMEDIATE FORMAT("""
 CREATE TEMP TABLE stage AS
 SELECT DATE '%s' AS snapshot_date,
   business_id, season_year, season_id, sales_group_id,
   target_week, adjustment_index, promo_flag, markdown_flag
 FROM `project.dataset.plan_history_tvf`('%s')
 """,CAST(s.d AS STRING),CAST(s.d AS STRING));
 ASSERT (SELECT COUNT(*) FROM stage)>0 AS 'Check empty snapshot';
 ASSERT NOT EXISTS (
 SELECT 1 FROM stage GROUP BY business_id,season_year,season_id,
 sales_group_id,snapshot_date,target_week HAVING COUNT(*)>1
 ) AS 'Duplicate key';
 BEGIN TRANSACTION;
 DELETE FROM `project.dataset.plan_snapshot` WHERE snapshot_date=s.d;
 INSERT INTO `project.dataset.plan_snapshot`
 (snapshot_date,business_id,season_year,season_id,sales_group_id,
 target_week,adjustment_index,promo_flag,markdown_flag)
 SELECT snapshot_date,business_id,season_year,season_id,sales_group_id,
 target_week,adjustment_index,promo_flag,markdown_flag FROM stage;
 COMMIT TRANSACTION;
 DROP TABLE stage;
END FOR;
```

数量・属性は別途 eligible_groups に同断面で取得。実装時に原データの数量列も保存する。取得監査には日付・件数・状態・取得版を残す。

### 4.2 週別判定

eligible_groups から販売期間の全月曜を生成し、plan_snapshot を左結合した expected_weeks を前提とする。欠測行を落とさない。指数は正確な比較が可能な型に統一する。

```sql
WITH prev AS (
 SELECT *,
 LAG(adjustment_index) OVER w AS prev_index,
 LAG(target_week) OVER w AS prev_week
 FROM expected_weeks
 WINDOW w AS (PARTITION BY business_id,season_year,season_id,
 sales_group_id,snapshot_date ORDER BY target_week)
), islands AS (
 SELECT *, SUM(IF(adjustment_index IS NOT NULL
   AND adjustment_index=prev_index
   AND DATE_DIFF(target_week,prev_week,DAY)=7,0,1))
 OVER (PARTITION BY business_id,season_year,season_id,
 sales_group_id,snapshot_date ORDER BY target_week
 ROWS UNBOUNDED PRECEDING) AS run_id
 FROM prev
), runs AS (
 SELECT *, IF(adjustment_index IS NULL,NULL,
 COUNT(*) OVER(PARTITION BY business_id,season_year,season_id,
 sales_group_id,snapshot_date,run_id)) AS run_length
 FROM islands
)
SELECT *,
 CASE WHEN (adjustment_index>@lower AND adjustment_index<@upper)
 OR run_length>=@min_run OR promo_flag OR markdown_flag THEN 0
 WHEN adjustment_index IS NULL OR run_length IS NULL
 OR promo_flag IS NULL OR markdown_flag IS NULL THEN NULL
 ELSE 1 END AS manual_flag
FROM runs;
```

欠測が連続判定を左右する場合は、未確定の連続条件をNULLにする追加品質処理が必要。上記は観測された連続週のみを判定するテンプレート。

### 4.3 集約判定

```sql
WITH counts AS (
 SELECT business_id,season_year,season_id,sales_group_id,snapshot_date,
 COUNT(*) AS n, COUNTIF(manual_flag=1) AS a,
 COUNTIF(manual_flag IS NULL) AS m
 FROM weekly_adjustment
 GROUP BY 1,2,3,4,5
)
SELECT *,
 SAFE_DIVIDE(a,n) AS adjustment_rate_lower,
 SAFE_DIVIDE(a+m,n) AS adjustment_rate_upper,
 CASE WHEN n=0 THEN NULL
 WHEN SAFE_DIVIDE(a,n)>@threshold THEN FALSE
 WHEN SAFE_DIVIDE(a+m,n)<=@threshold THEN TRUE
 ELSE NULL END AS used
FROM counts;
```

販売期間不明・ゼロ週の対象は eligible_groups から左結合して判定不能として保持。

### 4.4 発注紐付け

```mermaid
flowchart LR
 A[発注ヘッダー] --> C[発注明細キー・SKU]
 B[明細と属性マスタ] --> C
 C --> D{発注週の直接対応}
 D -->|一意| E[販売集約]
 D -->|対応なし| F[SKUから計画集約経由]
 F -->|一意| E
 D -->|複数| G[紐付け要確認]
 F -->|不明・複数| G
 E --> H[販売集約×発注週で集約]
```

発注ヘッダーと明細を発注キーで結合し、色・サイズ・レングスを含むSKUを確定。削除・発注種別・状態・数量条件は業務承認済みの設定を使う。拒否・取消を無条件に有効としない。

```sql
-- order_events: validated unique order line, sku_id, order_date.
WITH candidates AS (
 SELECT o.order_line_id,o.business_id,
 DATE_TRUNC(o.order_date,WEEK(MONDAY)) AS order_week,
 b.season_year,b.season_id,b.sales_group_id
 FROM order_events o
 LEFT JOIN sku_sales_bridge b
 ON o.business_id=b.business_id AND o.sku_id=b.sku_id
 AND DATE_TRUNC(o.order_date,WEEK(MONDAY))=b.link_week
), distinct_links AS (
 SELECT DISTINCT * FROM candidates WHERE sales_group_id IS NOT NULL
), resolved AS (
 SELECT * FROM distinct_links
 QUALIFY COUNT(*) OVER(PARTITION BY business_id,order_line_id)=1
)
SELECT business_id,season_year,season_id,sales_group_id,order_week,
 TRUE AS has_order
FROM resolved GROUP BY 1,2,3,4,5;
```

直接対応なしは別途代替経路で検証。複数対応・未対応の明細を監査台帳に残す。発注データが完全で紐付けが解決済みの場合のみ、対応なしを発注なしとする。週次断面との結合は同一事業・年・シーズン・販売集約・月曜。事後分析であり、予測入力に未来の発注を使わない。

### 4.5 4指標の集計

usage_panel はCPP連携対象のみ、キー一意。発注状態・数量の完全性を先に確認する。

```sql
SELECT business_id,season_year,season_id,snapshot_date,
 COUNT(*) AS n, COUNTIF(used) AS used_n,
 COUNTIF(used IS NULL) AS unknown_n,
 SAFE_DIVIDE(COUNTIF(used),COUNT(*)) AS count_lower,
 SAFE_DIVIDE(COUNTIF(used OR used IS NULL),COUNT(*)) AS count_upper,
 IF(COUNTIF(plan_qty IS NULL OR plan_qty<0)=0,
 SAFE_DIVIDE(SUM(IF(used,plan_qty,0)),SUM(plan_qty)),NULL) AS qty_lower,
 IF(COUNTIF(plan_qty IS NULL OR plan_qty<0)=0,
 SAFE_DIVIDE(SUM(IF(used OR used IS NULL,plan_qty,0)),SUM(plan_qty)),NULL) AS qty_upper,
 IF(COUNTIF(has_order IS NULL)=0,
 SAFE_DIVIDE(COUNTIF(has_order AND used),COUNTIF(has_order)),NULL) AS order_count_lower,
 IF(COUNTIF(has_order IS NULL)=0,
 SAFE_DIVIDE(COUNTIF(has_order AND (used OR used IS NULL)),COUNTIF(has_order)),NULL) AS order_count_upper,
 IF(COUNTIF(has_order IS NULL OR (has_order AND
 (official_qty IS NULL OR official_qty<0)))=0,
 SAFE_DIVIDE(SUM(IF(has_order AND used,official_qty,0)),
 SUM(IF(has_order,official_qty,0))),NULL) AS order_qty_lower,
 IF(COUNTIF(has_order IS NULL OR (has_order AND
 (official_qty IS NULL OR official_qty<0)))=0,
 SAFE_DIVIDE(SUM(IF(has_order AND (used OR used IS NULL),official_qty,0)),
 SUM(IF(has_order,official_qty,0))),NULL) AS order_qty_upper
FROM usage_panel GROUP BY 1,2,3,4;
```

<a name="v2-5"></a>

## 5. 可視化・確認

**主図（原資料 §3-1〜3-4）：** 断面別の4活用率推移（横軸＝断面、縦軸＝割合）。事業・シーズン・部門・コアカテゴリで分解。各図に分子・分母・判定不能件数を併記。

| 合成断面 | 全件数 | 全数量 | 発注件数 | 発注数量 |
|---|---:|---:|---:|---:|
| D1 | 80% | 75% | 75% | 70% |
| D2 | 70% | 60% | 60% | 55% |
| D3 | 60% | 40% | 66.7% | 50% |

D1,D2は独立した説明用率。横軸のD1〜D3は異なる週次断面であり、販売開始からの経過週ではない。D3は3.4の合成例。実測傾向ではない。

![断面別の合成活用率](figures/v2-usage-trend.svg)

追加図：部門別ヒートマップ、低活用領域、除外条件別週数、閾値感度。重複するOR条件の件数は合算しない。

<a name="v2-6"></a>

## 6. Task 2・3（後続設計）

| タスク | 方法 | 成果物 |
|---|---|---|
| 2-i | 意思入れ箇所の時期・方向・形状・属性を確認 | 違和感台帳 |
| 2-ii | 計画集約で補正実績とCPP比較 | 波形誤差・代表例 |
| 2-iii | 両者の共通粒度を検証し異常分類 | 件数・数量・金額の影響範囲 |
| 3 | 異常の要因・改善候補・業務効果を検証 | 優先順位・対策 |

Task 2の断面は固定候補。評価期間はシーズン別に設定。事業範囲には原資料間で不一致があり要確認。欠品・限定・売変補正、異常実績除外基準も未確定。

共通観測週 W、評価週 E⊆W、予測 f、補正実績 y（非負、W内総量正）として、主候補は全共通週で規格化：

```math
D=\sum_{t\in E}\left|\frac{f(t)}{\sum_{s\in W}f(s)}-\frac{y(t)}{\sum_{s\in W}y(s)}\right|.
```

Eのみで規格化する案も感度比較。初期から実需期への伸び、ピーク数・位置も検証する。

![合成波形例](figures/case-1.svg)

左は週別数量、右は各系列総量で規格化した構成比。青＝実績、橙＝CPP。合成例。初週過大とピーク位置の差を確認する。

| 業務違和感 | 精度良好 | 精度不良 |
|---|---|---|
| なし | 基準例 | 優先確認候補 |
| あり | 業務・周知等の候補 | モデル改善候補 |

多対多の対応を無理に一対一化しない。共通粒度が成立しなければ別報告。意思入れや誤差のみから欠品・過剰在庫の原因を断定しない。

<a name="v2-7"></a>

## 7. 実装前確認

- CPP連携対象の取得元、販売期間、断面範囲、数量の定義。
- 指数の型・NULL・境界、連続週の範囲、限定・売変フラグの意味。
- 発注状態、SKU生成キー、発注週対応、未対応・多重対応。
- TVF権限・スキーマ、断面の完全性、重複・数量保存。
- 合成例とSQLの一致、欠測・ゼロ分母・閾値境界の検証。
- 実データ取得・SQL実行・ブラウザ描画は未実施。

旧版の詳細資料は参考用。Task 1の定義は本V2を優先する。
