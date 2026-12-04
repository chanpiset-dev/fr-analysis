# CPP振り返り分析 設計（原資料準拠・公開用）

原資料の0〜7章を維持。内部名称・対象時期・コード・SQL物理名は公開用にマスク。原SQL全文は非公開の添付原本に保持する。追加内容は「補足」「SQL案」「合成例」と明記。実データ・BigQuery実行未検証。

## 目次
- [0. 背景と目的](#source-0)
- [1. 分析方針の再整理](#source-1)
- [2. 共通項目](#source-2)
- [3. タスク1：活用状況の可視化](#source-3)
- [4. タスク2の分析前提](#source-4)
- [5. タスク2：異常波形が発生するケースの特定](#source-5)
- [6. タスク3：改善策（アクションプラン）](#source-6)
- [7. スケジュール（案）](#source-7)

<a name="source-0"></a>

## 0. 背景と目的

26SSから集約波形がプレシーズン計画で使われ始めた。<br>
利用は始まっているが、下記の2点が把握できていない。
1. 集約波形が、どの程度使われているか（活用状況）がモニタリングされていない。
2. 明らかにおかしい波形が出ているケースがあるか、あるならどの程度か。

| 目的 | 確認したいこと | 完了条件 |
|---|---|---|
| ① 波形の活用率の推移を可視化 | 事業・年・シーズンごとに、プレ〜インにかけて活用率がどう推移しているか | 活用率の推移を継続的に把握できる状態になっていること |
| ② 異常波形が発生するケースの特定 | 異常パターンを定義し、影響範囲（件数・数量・金額）を特定する | 異常パターンごとの影響範囲と、改善策（アクションプラン）が示されていること |

<a name="source-1"></a>

## 1. 分析方針の再整理

### 1-1. 知りたいこと

1. **そもそも波形が使われているのか**
   - 意思入れの有無は、一定のルールで判定できる（2-2）。
     - **「意思入れ無し ＝ 波形が活用されている」と定義する。**
2. **明らかにおかしい波形が発生しているケース**
   - 26SSから波形が使われており、予測提供側として異常な波形は事前に把握しておく。

### 1-2. 分析の全体像

```
【タスク1】活用状況の可視化
  ・意思入れの有無で集約を分類し、活用率の推移を見る
    │
    │ 意思入れアリ集約を、タスク2-iの入力にする
    ▼
【タスク2】異常波形ケースの特定
  ・i)   意思入れケースから、違和感がある箇所を特定する
  ・ii)  異常な実績波形を除いたうえで、予測誤差が大きいケースを特定する
    │
    │ i、iiの結果をまとめる
    ▼
  ・iii) 異常パターンを定義し、影響範囲を特定する
    │
    ▼
【タスク3】改善策（アクションプラン）
```

```mermaid
flowchart TD
 A[断面別の計画取得] --> B[Task 1 活用率]
 B -->|意思入れあり集約| C[Task 2-i 意思入れ箇所・業務違和感]
 D[Task 2-ii 異常実績除外・CPP予実誤差] --> E[Task 2-iii 異常分類・影響範囲]
 C --> E
 E --> F[Task 3 要因検証・改善策]
```

タスク2-iiはタスク1の結果を待たずに着手できるため、並行して進める。

### （補足1）欠品・過剰在庫を起点にしない理由

- 波形以外にも総量のずれなどの課題があり、波形改善の効果を語るのは難しい。
- 総量のずれだけを除いても、欠品・過剰在庫の原因から逆算して波形の課題に行き着かなければ納得感が薄い。

### （補足2）自動調整設定のY/Nを活用率に使わない理由

- BigQueryから設定の断面履歴を取得できない。
- Nでも意思入れ無しでそのまま流れるケースがある。

<a name="source-2"></a>

## 2. 共通項目

### 2-1. 計画値の取得

断面を指定して販売集約の計画履歴TVFを取得する。計画集約の方は使わない（ユーザが実際に見ている画面と数値が異なるため）。

以下のSQLに登場する英語のテーブル名・カラム名は公開用の仮称。実在する物理名ではない。分析用データはCTE・View・Tableのいずれで保持するか実装時に決める。各SQLは未検証のテンプレートであり、単独で実行できる完成版ではない。

#### TVF取得（SQL案）

- 原資料：販売集約の計画履歴TVFを使用。計画集約の計画値は利用者画面と異なるため代用しない。
- SQL案：TVF（引数付きテーブル関数）に各月曜を渡し、断面日を付与して保存。

日付は設定値。保存先は事前作成し、明示列・型を合わせる。空結果の妥当性、重複、取得失敗を確認後、断面単位で置換する。

```sql
-- 断面ごとに計画履歴を取得・保存する（物理名・引数は未確認）
DECLARE start_date DATE DEFAULT DATE '2027-01-04';
DECLARE end_date DATE DEFAULT DATE '2027-03-29';

FOR s IN (
    SELECT d
    FROM UNNEST(
        GENERATE_DATE_ARRAY(start_date, end_date, INTERVAL 7 DAY)
    ) AS d
) DO
    -- 断面日を付与して一時テーブルに保存
    EXECUTE IMMEDIATE FORMAT("""
        CREATE TEMP TABLE stage AS
        SELECT
            DATE '%s' AS snapshot_date,
            business_id,
            season_year,
            season_id,
            sales_group_id,
            target_week,
            adjustment_index,
            promo_flag,
            markdown_flag,
            plan_qty
        FROM `project.dataset.plan_history_tvf`('%s')
    """, CAST(s.d AS STRING), CAST(s.d AS STRING));

    -- 空結果・重複を検査
    ASSERT (SELECT COUNT(*) FROM stage) > 0 AS 'Check empty snapshot';
    ASSERT NOT EXISTS (
        SELECT 1
        FROM stage
        GROUP BY
            business_id,
            season_year,
            season_id,
            sales_group_id,
            snapshot_date,
            target_week
        HAVING COUNT(*) > 1
    ) AS 'Duplicate key';

    -- 同じ断面の既存データを置換
    BEGIN TRANSACTION;
    DELETE FROM `project.dataset.plan_snapshot`
    WHERE snapshot_date = s.d;

    INSERT INTO `project.dataset.plan_snapshot` (
        snapshot_date,
        business_id,
        season_year,
        season_id,
        sales_group_id,
        target_week,
        adjustment_index,
        promo_flag,
        markdown_flag,
        plan_qty
    )
    SELECT
        snapshot_date,
        business_id,
        season_year,
        season_id,
        sales_group_id,
        target_week,
        adjustment_index,
        promo_flag,
        markdown_flag,
        plan_qty
    FROM stage;
    COMMIT TRANSACTION;
    DROP TABLE stage;
END FOR;
```

集約単位の数量・属性は別途 eligible_groups に同断面で取得する。週別計画数量は plan_snapshot に保存する。取得監査には日付・件数・状態・取得版を残す。

#### 対象集約の生成（SQL案）

入力：CPP連携履歴と販売期間・属性・数量の断面情報。物理名・連携条件・数量定義は要確認。以下の `source_cpp_links` と `source_group_attributes` は必要な項目を揃えた仮の入力であり、実在テーブルではない。

出力：`eligible_groups`（販売集約×断面で1行）。両入力のキー一意性と未対応を事前確認する。販売開始・終了週は月曜に統一済みと仮定する。

```sql
SELECT
    c.business_id,
    c.season_year,
    c.season_id,
    c.sales_group_id,
    c.snapshot_date,
    a.sales_start_week,
    a.sales_end_week,
    a.plan_qty,
    a.official_qty
FROM source_cpp_links AS c
LEFT JOIN source_group_attributes AS a
    USING (
        business_id,
        season_year,
        season_id,
        sales_group_id,
        snapshot_date
    )
WHERE c.cpp_linked = TRUE;
```

例：集約AがCPP連携済みなら対象に含める。属性が欠損していても行を残し、品質確認で修復する。

#### 対象週の生成（SQL案）

入力：`eligible_groups` と `plan_snapshot`。販売期間の各月曜を生成して計画履歴を左結合する。出力：`expected_weeks`（販売集約×断面×対象週）。例：3週間の販売期間に計画が2週分しかなければ、欠損週を含め3行を保持する。

```sql
WITH target_weeks AS (
    SELECT
        g.business_id,
        g.season_year,
        g.season_id,
        g.sales_group_id,
        g.snapshot_date,
        target_week
    FROM eligible_groups AS g
    CROSS JOIN UNNEST(
        GENERATE_DATE_ARRAY(
            g.sales_start_week,
            g.sales_end_week,
            INTERVAL 7 DAY
        )
    ) AS target_week
)
SELECT
    t.*,
    p.adjustment_index,
    p.promo_flag,
    p.markdown_flag,
    p.plan_qty
FROM target_weeks AS t
LEFT JOIN plan_snapshot AS p
    USING (
        business_id,
        season_year,
        season_id,
        sales_group_id,
        snapshot_date,
        target_week
    );
```

販売期間の欠損・逆転・キー重複は週生成前に確認する。

### 2-2. 意思入れアリ集約の判定方法（案）

ここでいう意思入れアリとは、限定・売変以外での意思入れを指す。

**Step 1：以下のいずれかに該当する週は意思入れ無しと判定する。**

- 意思入れ指数が0.9より大きく、1.1より小さい週。
- 意思入れ指数が3週以上同じ値で連続している週（システム側で自動で意思入れされているケース）。
- 限定・売変プロモ（限定期間指標 > 0 OR 値引率 > 0）の週。意思入れ指数が必ず入るため、この週の意思入れは無視する。

（補足）限定・売変週以外にもシステム側で自動で入る意思入れがある。

- 例①：自動調整ONの場合、標準計画数量に総量が合うよう対象期間の高さが自動調整される。
- 例②：店舗調整係数を一度変更すると、止めない限り未来週にも指数が入り続ける。

```mermaid
flowchart TD
 A[販売集約の対象週] --> B{条件1 OR 条件2 OR 条件3}
 B -->|1つでも該当| C[意思入れなし]
 B -->|すべて非該当| D[意思入れあり]
```

#### 3条件の具体例（合成例・補足図）

![意思入れ判定の3条件](figures/v2-rule-examples.svg)

- 緑：意思入れなし。橙：意思入れあり。薄緑帯：指数の許容範囲（境界は含まない）。
- 条件1：W1〜3、W5〜6は許容範囲内。W4は意思入れあり。
- 条件2：W2〜4は同一指数3週連続。W5は意思入れあり。
- 条件3：W2は限定、W4は売変。W5は意思入れあり。
- いずれも6週中1週が意思入れあり。集約としては活用なし。

| 例 | W1 | W2 | W3 | W4 | W5 | W6 | 限定・売変 |
|---|---:|---:|---:|---:|---:|---:|---|
| 条件1 | 1.02 | 0.95 | 1.08 | 1.2 | 1 | 1.04 | なし |
| 条件2 | 1 | 1.25 | 1.25 | 1.25 | 0.8 | 1 | なし |
| 条件3 | 1 | 1.3 | 1 | 0.75 | 1.2 | 1 | W2限定、W4売変 |

**Step 2：販売集約ごとの意思入れ率を計算する。**

原資料の暫定案は「意思入れ率が0%以上」の集約を意思入れアリとする。これは0%も含むため、活用の定義と矛盾する。確定前の確認事項として残す。以下の補足SQL案・合成例では従来V2の0%超を仮採用する。

意思入れ率 = 意思入れあり週数 ÷ 全対象週数。

- 0%：活用あり。
- 0%超：活用なし（暫定案）。

計算の流れ：前週の指数と日付を取得し（prev）、同じ指数が7日間隔で続く区間にIDを付け（islands）、区間の行数を数える（runs）。最後に3条件で判定する。出力は weekly_adjustment。

| 週 | 指数 | 前週指数 | 区間ID | 連続週数 | 判定 |
|---|---:|---:|---:|---:|---|
| W1 | 1.00 | NULL | 1 | 1 | なし |
| W2 | 1.25 | 1.00 | 2 | 3 | なし |
| W3 | 1.25 | 1.25 | 2 | 3 | なし |
| W4 | 1.25 | 1.25 | 2 | 3 | なし |
| W5 | 0.80 | 1.25 | 3 | 1 | あり |

限定・売変なしの合成例。

#### 週別判定（SQL案）

eligible_groups から販売期間の全月曜を生成し、plan_snapshot を左結合した expected_weeks を前提とする。欠測行を落とさず、品質確認で検出する。指数は正確な比較が可能な型に統一する。以下は品質確認済みデータに対するSQL案。

```sql
WITH prev AS (
    -- 前週の指数と日付を取得
    SELECT
        *,
        LAG(adjustment_index) OVER w AS prev_index,
        LAG(target_week) OVER w AS prev_week
    FROM expected_weeks
    WINDOW w AS (
        PARTITION BY
            business_id,
            season_year,
            season_id,
            sales_group_id,
            snapshot_date
        ORDER BY target_week
    )
),
islands AS (
    -- 同じ指数が連続する区間にIDを付与
    SELECT
        *,
        SUM(
            IF(
                adjustment_index IS NOT NULL
                AND adjustment_index = prev_index
                AND DATE_DIFF(target_week, prev_week, DAY) = 7,
                0,
                1
            )
        ) OVER (
            PARTITION BY
                business_id,
                season_year,
                season_id,
                sales_group_id,
                snapshot_date
            ORDER BY target_week
            ROWS UNBOUNDED PRECEDING
        ) AS run_id
    FROM prev
),
runs AS (
    -- 区間ごとの連続週数を計算
    SELECT
        *,
        IF(
            adjustment_index IS NULL,
            NULL,
            COUNT(*) OVER (
                PARTITION BY
                    business_id,
                    season_year,
                    season_id,
                    sales_group_id,
                    snapshot_date,
                    run_id
            )
        ) AS run_length
    FROM islands
)
SELECT
    *,
    CASE
        WHEN adjustment_index > @lower
            AND adjustment_index < @upper THEN 0
        WHEN run_length >= @min_run THEN 0
        WHEN promo_flag OR markdown_flag THEN 0
        ELSE 1
    END AS manual_flag
FROM runs;
```

欠測がある断面は修復・再取得後に判定する。欠測を第3の業務分類にしない。

入力：weekly_adjustment。全対象週数と意思入れあり週数を数え、意思入れ率を計算する。出力：aggregate_usage（販売集約×断面）。例：5週中1週なら20%、暫定ルールでは活用なし。

#### 集約判定（SQL案）

```sql
WITH counts AS (
    -- 販売集約・断面ごとの対象週数と意思入れ週数
    SELECT
        business_id,
        season_year,
        season_id,
        sales_group_id,
        snapshot_date,
        COUNT(*) AS n,
        COUNTIF(manual_flag = 1) AS a
    FROM weekly_adjustment
    GROUP BY 1, 2, 3, 4, 5
)
SELECT
    *,
    SAFE_DIVIDE(a, n) AS adjustment_rate,
    a = 0 AS used
FROM counts;
```

対象週数が正であり、全対象集約が counts に存在することを集計前に確認する。

### 2-3. 実績の限定・売変・欠品の扱い（タスク2-ii向け）

モデルは限定・売変・欠品なしを前提に予測している。実績をそのまま正解にすると次の歪みが出るため、実績と予測を比べる際は考慮する。

- 限定・売変の週はモデルの誤差が実際より大きく見える。
- 欠品した週は実績が需要より少なく出るため、誤差が小さく見えたり、総量が下振れして見えたりする。

### 2-4. （参考クエリ）紐づけ

原資料の参考SQLは3本。以下は処理構造を保持した公開用マスク版であり、原SQLそのものではない。コード変換表・フィルタ値・物理名は原本参照。

1. REP販売集約コードと計画集約の紐づけ。
2. REP販売集約コードと計画システム販売集約の紐づけ。
3. 計画システム販売集約と計画集約の紐づけ。

```mermaid
flowchart LR
 A[REP販売集約コード] --> B[REP計画集約]
 A --> C[計画システム販売集約]
 C --> D[計画システム計画集約]
```

#### 参考SQL 1（マスク版・処理構造）

REP販売集約ごとに計画集約コードを取得する。地域変換と週単位の集計を行う。

```sql
SELECT
    CASE
        /* 原資料の地域コード変換表：非公開 */
        WHEN area_id IN UNNEST(@area_codes) THEN @business_code
        ELSE @other_code
    END AS business_id,
    DATE_TRUNC(
        DATE_ADD(partition_date, INTERVAL 6 DAY),
        WEEK(SUNDAY)
    ) AS week_start,
    rep_sales_group_id,
    MAX(planning_group_code) AS planning_group_code
FROM `project.dataset.rep_mapping`
WHERE chain_id = @chain
    AND brand_id = @brand
    AND area_id NOT IN UNNEST(@excluded_areas)
    AND deleted_flag = @active_flag
    AND partition_date BETWEEN @start_date AND @end_date
GROUP BY 1, 2, 3;
```

地域コード変換は原SQLの複数分岐を省略しているため、このまま実行しない。原資料では開始月曜・終了日曜を指定。

#### 参考SQL 2（マスク版）

指定断面の販売集約マスタからREP販売集約との対応を取得する。

```sql
SELECT DISTINCT
    business_id,
    sales_group_id,
    CONCAT(display_code, group_type) AS sales_group_code,
    sales_group_name,
    rep_sales_group_id
FROM `project.dataset.sales_group_master`(@snapshot)
WHERE deleted_flag = @active_flag;
```

#### 参考SQL 3（マスク版）

指定断面の販売集約と計画集約の対応を取得し、暫定ルールで最大IDを選ぶ。

```sql
SELECT DISTINCT
    business_id,
    sales_group_id,
    season_year,
    season_id,
    planning_group_id
FROM `project.dataset.planning_sales_link`(@snapshot)
WHERE deleted_flag = @active_flag
    AND business_id = @business
    AND season_year = @year
    AND season_id IN UNNEST(@seasons)
QUALIFY ROW_NUMBER() OVER (
    PARTITION BY
        business_id,
        season_year,
        season_id,
        sales_group_id
    ORDER BY planning_group_id DESC
) = 1;
```

最大IDを最新とみなすのは原資料の暫定案。対応の多重度・有効期間は別途確認する。

<a name="source-3"></a>

## 3. タスク1：活用状況の可視化（目的①）

### 3-1. やること

各週断面で集約ごとに意思入れアリ・無し、発注実施有無を分類し、プレ〜インの週次複数断面で活用率推移を可視化する。

| ステップ | 内容 |
|---|---|
| 1 | 各断面週で対象集約ごとに意思入れ・発注の有無を判定（2-2） |
| 2 | 断面週ごとに活用率を算出 |
| 3 | プレ〜インの推移を可視化 |

#### 発注明細と紐付け参照の生成（SQL案）

入力名はすべて仮称。実際の発注キー、SKU生成方法、有効状態、対応履歴の取得元は要確認。以下は必要な項目を正規化済みと仮定した処理例。未対応や重複は別途監査し、解決前に発注なしと判定しない。

`order_events`：ヘッダーと明細を事業・発注キーで結合し、属性からSKUを取得する。出力は発注明細1行につき1行。

```sql
SELECT
    h.business_id,
    d.order_line_id,
    h.order_date,
    a.sku_id,
    d.order_qty,
    h.order_status
FROM source_order_header AS h
JOIN source_order_detail AS d
    USING (business_id, order_id)
LEFT JOIN source_sku_attributes AS a
    ON d.business_id = a.business_id
    AND d.item_key = a.item_key
WHERE h.is_valid_order = TRUE
    AND d.is_valid_line = TRUE;
```

有効フラグは業務承認済みの条件から生成する想定。item_key は色・サイズ・レングスを含む正規化済みキーの仮称。属性の時点整合性も確認する。order_qty と order_status は正規化済みの仮の列名。

`sku_sales_bridge`：発注週時点のSKUと販売集約の対応候補を保持する。複数候補を勝手に1件に絞らない。

```sql
SELECT DISTINCT
    business_id,
    link_week,
    sku_id,
    season_year,
    season_id,
    sales_group_id
FROM source_sku_sales_history;
```

例：SKU-Aが発注週に集約Aに対応する場合、その発注明細を集約Aに紐付ける。直接対応なしの代替経路は業務仕様確認後に追加する。

#### 発注紐付け（SQL案）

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
-- 発注明細とSKU対応履歴から直接対応を取得
WITH candidates AS (
    SELECT
        o.order_line_id,
        o.business_id,
        DATE_TRUNC(o.order_date, WEEK(MONDAY)) AS order_week,
        b.season_year,
        b.season_id,
        b.sales_group_id
    FROM order_events AS o
    LEFT JOIN sku_sales_bridge AS b
        ON o.business_id = b.business_id
        AND o.sku_id = b.sku_id
        AND DATE_TRUNC(o.order_date, WEEK(MONDAY)) = b.link_week
),
distinct_links AS (
    SELECT DISTINCT *
    FROM candidates
    WHERE sales_group_id IS NOT NULL
),
resolved AS (
    -- 対応が一意な明細のみ（未対応・多重対応は別途監査）
    SELECT *
    FROM distinct_links
    QUALIFY COUNT(*) OVER (
        PARTITION BY business_id, order_line_id
    ) = 1
)
SELECT
    business_id,
    season_year,
    season_id,
    sales_group_id,
    order_week,
    TRUE AS has_order
FROM resolved
GROUP BY 1, 2, 3, 4, 5;
```

直接対応なしは別途代替経路で検証。複数対応・未対応の明細を監査台帳に残す。発注データが完全で紐付けが解決済みの場合のみ、対応なしを発注なしとする。週次断面との結合は同一事業・年・シーズン・販売集約・月曜。事後分析であり、予測入力に未来の発注を使わない。

### 3-2. 指標の定義

| 指標 | 分子 | 分母 |
|---|---|---|
| 活用率（個数） | 活用あり集約数 | CPP連携集約数 |
| 活用率（数量） | 活用あり集約の計画数量 | 全CPP連携集約の計画数量 |
| 活用率（個数・発注アリ） | 当週発注ありかつ活用あり集約数 | 当週発注あり集約数 |
| 活用率（数量・発注アリ） | 当週発注ありかつ活用あり集約のオフィシャル計画数量 | 当週発注あり集約のオフィシャル計画数量 |

発注ありの母集団もCPP連携集約に限定。数量は発注数量ではない。計画数量とオフィシャル計画数量は別列で保持し、取得元・期間を確認する。

活用率 = 活用あり集約の件数または数量 ÷ 対象集約の件数または数量。分母が正の場合のみ算出する。発注あり指標では当週発注ありのCPP連携集約に限定する。

数量指標は重要度の高い集約で使われているかを見るためのもの。

#### 合成計算例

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

#### 活用率計算用データの生成（SQL案）

入力：eligible_groups、aggregate_usage、aggregate_orders。対象集約を基準に活用判定と当週発注を結合する。出力：usage_panel（販売集約×断面）。例：集約Aの活用なし、当週発注あり、計画数量300を1行にまとめる。

```sql
SELECT
    g.*,
    u.used,
    COALESCE(o.has_order, FALSE) AS has_order
FROM eligible_groups AS g
LEFT JOIN aggregate_usage AS u
    USING (
        business_id,
        season_year,
        season_id,
        sales_group_id,
        snapshot_date
    )
LEFT JOIN aggregate_orders AS o
    ON g.business_id = o.business_id
    AND g.season_year = o.season_year
    AND g.season_id = o.season_id
    AND g.sales_group_id = o.sales_group_id
    AND g.snapshot_date = o.order_week;
```

発注なしへの変換は発注取得・紐付けの完全性が確認済みの場合のみ使用する。活用判定の欠損は修復してから集計する。

4指標の集計では、件数・数量それぞれの分子と分母を保持する。出力は usage_summary。

#### 4指標の集計（SQL案）

usage_panel はCPP連携対象のみ、キー一意。発注状態・数量の完全性を先に確認する。

```sql
SELECT
    business_id,
    season_year,
    season_id,
    snapshot_date,

    -- 全対象の件数・数量
    COUNT(*) AS n,
    COUNTIF(used) AS used_n,
    SUM(plan_qty) AS total_qty,
    SUM(IF(used, plan_qty, 0)) AS used_qty,

    -- 当週発注ありの件数・数量
    COUNTIF(has_order) AS order_n,
    COUNTIF(has_order AND used) AS order_used_n,
    SUM(IF(has_order, official_qty, 0)) AS order_qty,
    SUM(IF(has_order AND used, official_qty, 0)) AS order_used_qty,

    -- 4種類の活用率
    SAFE_DIVIDE(COUNTIF(used), COUNT(*)) AS count_rate,
    SAFE_DIVIDE(
        SUM(IF(used, plan_qty, 0)),
        SUM(plan_qty)
    ) AS qty_rate,
    SAFE_DIVIDE(
        COUNTIF(has_order AND used),
        COUNTIF(has_order)
    ) AS order_count_rate,
    SAFE_DIVIDE(
        SUM(IF(has_order AND used, official_qty, 0)),
        SUM(IF(has_order, official_qty, 0))
    ) AS order_qty_rate
FROM usage_panel
GROUP BY 1, 2, 3, 4;
```

### 3-3. 切り口

- 全事業 × 対象年のSp・Su × 断面週（プレ〜イン）。
- 必要に応じて部門・コアカテゴリ別にブレイクダウンし、活用率が低い領域を特定する。

### 3-4. アウトプット

- 活用率推移グラフ（Nice to have：ダッシュボード）。
- 活用率が低い事業・部門の一覧（タスク2-iの入力）。

#### 断面別推移（合成例）

- 3-2の5集約を全断面で使用。数量・発注有無は説明用に固定。
- D1は全週指数1。D2はAのみ3-2と同じ週別指数・限定条件。D3は3-2と同じ全集約のデータ。
- 横軸は週次断面であり、販売開始からの経過週ではない。

| 集約 | 部門（仮） | D1 | D2 | D3 |
|---|---|---|---|---|
| A | X | 活用あり | 活用なし | 活用なし |
| B | X | 活用あり | 活用あり | 活用あり |
| C | Y | 活用あり | 活用あり | 活用あり |
| D | Y | 活用あり | 活用あり | 活用あり |
| E | Y | 活用あり | 活用あり | 活用なし |

| 断面 | 全件数 | 全数量 | 発注件数 | 発注数量 |
|---|---:|---:|---:|---:|
| D1 | 5/5 (100.0%) | 1000/1000 (100.0%) | 3/3 (100.0%) | 600/600 (100.0%) |
| D2 | 4/5 (80.0%) | 700/1000 (70.0%) | 2/3 (66.7%) | 300/600 (50.0%) |
| D3 | 3/5 (60.0%) | 400/1000 (40.0%) | 2/3 (66.7%) | 300/600 (50.0%) |

![断面別の4活用率](figures/v2-usage-trend-consistent.svg)

- D3では件数60%、数量40%。大きい集約の活用状況を確認する例。
- 実測傾向ではない。

#### 部門別の低活用領域（補足可視化案）

![部門別件数活用率](figures/v2-usage-department.svg)

- 各セルは活用あり集約数／対象集約数。濃色ほど高い。
- D3の部門Xは1/2、部門Yは2/3。母数が小さいため一般化しない。
- 原資料の出力：低活用事業・部門一覧をTask 2-iに渡す。ダッシュボードは任意。
- 低活用の閾値は未定。図は件数指標の例であり、他の3指標にも展開可能。

#### 補足：処理フロー・データ品質

```mermaid
flowchart TD
 A[計画履歴TVF] --> B[plan_snapshot]
 C[CPP連携対象・販売期間] --> D[expected_weeks]
 B --> Q[入力データ品質確認]
 D --> Q
 Q -->|品質確認済み| E[weekly_adjustment]
 E --> F[aggregate_usage]
 G[発注ヘッダー] --> I[order_events]
 H[発注明細・SKU属性] --> I
 J[発注週SKU対応履歴] --> K[aggregate_orders]
 I --> K
 F --> L[usage_panel]
 K --> L
 L --> M[usage_summary]
```

| テーブル（仮称） | キー（論理） | 主な列 | 取得元・生成方法 |
|---|---|---|---|
| plan_snapshot | 事業・年・シーズン・販売集約・断面・週 | 指数、限定、売変、計画数量 | 計画履歴TVF（2-1） |
| eligible_groups | 同上（週なし） | CPP連携、販売開始終了週、属性、両数量 | CPP連携・属性情報（2-1、取得元要確認） |
| expected_weeks | 同 plan_snapshot | 全対象週 | eligible_groups と plan_snapshot（2-1） |
| weekly_adjustment | 同 plan_snapshot | 連続週数、各条件、判定 | expected_weeks（2-2） |
| aggregate_usage | 事業・年・シーズン・販売集約・断面 | 意思入れ率、活用有無 | weekly_adjustment（2-2） |
| order_events | 発注明細の一意キー | SKU、事業、発注日、数量、状態 | 発注ヘッダー・明細・属性（3-1） |
| sku_sales_bridge | 事業・発注週・SKU・販売集約 | 対応履歴 | SKU対応履歴（3-1、取得元要確認） |
| aggregate_orders | 事業・年・シーズン・販売集約・発注週 | 発注有無、紐付け品質 | order_events と sku_sales_bridge（3-1） |
| usage_panel | 同 eligible_groups | 活用判定、発注有無、数量 | eligible_groups、aggregate_usage、aggregate_orders（3-2） |
| usage_summary | 事業・年・シーズン・断面・属性 | 分子、分母、率 | usage_panel（3-2） |

##### カラム定義・取得元（補足）

以下は現行SQL案に対応する分析用カラムの一覧。物理カラム名は未確認であり、`source_` で始まる入力も仮称。元カラム欄に中間テーブル名がある場合は論理名であり、物理名ではない。現SQLにない項目は未出力と明記する。同名の plan_qty でも週別と集約単位では粒度が異なる。実際の型・取得条件は実装前に確認する。

**`plan_snapshot`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `season_year` | 対象年 | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `season_id` | シーズン | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `sales_group_id` | 販売集約ID | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `snapshot_date` | 計画取得断面日 | ―（新規生成） | TVF呼出し時の指定日を付与 |
| `target_week` | 計画対象週 | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `adjustment_index` | 意思入れ指数 | 要確認 | 販売集約の計画履歴TVFから取得（仮称） |
| `promo_flag` | 限定有無 | 要確認 | TVFの限定期間指標が正かを判定する想定。既存フラグ有無・変換方法要確認 |
| `markdown_flag` | 売変有無 | 要確認 | TVFの値引率が正かを判定する想定。既存フラグ有無・変換方法要確認 |
| `plan_qty` | 週別計画数量 | 要確認 | TVFから取得する案。列の存在・数量定義要確認 |

**`eligible_groups`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | 要確認 | source_cpp_linksから取得（仮称） |
| `season_year` | 対象年 | 要確認 | source_cpp_linksから取得（仮称） |
| `season_id` | シーズン | 要確認 | source_cpp_linksから取得（仮称） |
| `sales_group_id` | 販売集約ID | 要確認 | source_cpp_linksから取得（仮称） |
| `snapshot_date` | 計画取得断面日 | 要確認 | source_cpp_linksから取得（仮称） |
| `sales_start_week` | 販売開始週 | 要確認 | source_group_attributesから取得（仮称） |
| `sales_end_week` | 販売終了週 | 要確認 | source_group_attributesから取得（仮称） |
| `plan_qty` | 集約単位の計画数量 | 要確認 | source_group_attributesから取得（仮称） |
| `official_qty` | 集約単位のオフィシャル計画数量 | 要確認 | source_group_attributesから取得（仮称） |
| `cpp_linked` | CPP連携有無 | 要確認 | source_cpp_links の抽出条件。現SQLでは出力しない |
| `未定（部門・コアカテゴリ等）` | 分析用属性 | 要確認 | 属性情報から取得予定。現SQLでは未出力 |

**`expected_weeks`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | eligible_groups.business_id | 引き継ぎ |
| `season_year` | 対象年 | eligible_groups.season_year | 引き継ぎ |
| `season_id` | シーズン | eligible_groups.season_id | 引き継ぎ |
| `sales_group_id` | 販売集約ID | eligible_groups.sales_group_id | 引き継ぎ |
| `snapshot_date` | 計画取得断面日 | eligible_groups.snapshot_date | 引き継ぎ |
| `target_week` | 計画対象週 | ―（新規生成） | 販売開始週から終了週まで7日間隔で生成 |
| `adjustment_index` | 意思入れ指数 | plan_snapshot.adjustment_index | 引き継ぎ |
| `promo_flag` | 限定有無 | plan_snapshot.promo_flag | 引き継ぎ |
| `markdown_flag` | 売変有無 | plan_snapshot.markdown_flag | 引き継ぎ |
| `plan_qty` | 週別計画数量 | plan_snapshot.plan_qty | 引き継ぎ |

**`weekly_adjustment`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | expected_weeks.business_id | 引き継ぎ |
| `season_year` | 対象年 | expected_weeks.season_year | 引き継ぎ |
| `season_id` | シーズン | expected_weeks.season_id | 引き継ぎ |
| `sales_group_id` | 販売集約ID | expected_weeks.sales_group_id | 引き継ぎ |
| `snapshot_date` | 計画取得断面日 | expected_weeks.snapshot_date | 引き継ぎ |
| `target_week` | 計画対象週 | expected_weeks.target_week | 引き継ぎ |
| `adjustment_index` | 意思入れ指数 | expected_weeks.adjustment_index | 引き継ぎ |
| `promo_flag` | 限定有無 | expected_weeks.promo_flag | 引き継ぎ |
| `markdown_flag` | 売変有無 | expected_weeks.markdown_flag | 引き継ぎ |
| `plan_qty` | 週別計画数量 | expected_weeks.plan_qty | 引き継ぎ |
| `prev_index` | 前週の指数 | ―（新規生成） | LAG(adjustment_index) |
| `prev_week` | 前週の日付 | ―（新規生成） | LAG(target_week) |
| `run_id` | 連続区間ID | ―（新規生成） | 指数変化または週の非連続で区間を更新し累積 |
| `run_length` | 同一指数の連続週数 | ―（新規生成） | 区間内の行数。指数NULLならNULL |
| `manual_flag` | 意思入れ有無 | ―（新規生成） | 3条件のいずれかに該当すれば0、それ以外1（品質確認済み入力） |
| `未定（各条件の個別フラグ）` | 判定理由 | ―（新規生成予定） | 現SQLでは個別列を出力しない |

**`aggregate_usage`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | weekly_adjustment.business_id | 引き継ぎ |
| `season_year` | 対象年 | weekly_adjustment.season_year | 引き継ぎ |
| `season_id` | シーズン | weekly_adjustment.season_id | 引き継ぎ |
| `sales_group_id` | 販売集約ID | weekly_adjustment.sales_group_id | 引き継ぎ |
| `snapshot_date` | 計画取得断面日 | weekly_adjustment.snapshot_date | 引き継ぎ |
| `n` | 全対象週数 | ―（新規生成） | COUNT(*) |
| `a` | 意思入れあり週数 | ―（新規生成） | COUNTIF(manual_flag = 1) |
| `adjustment_rate` | 意思入れ率 | ―（新規生成） | a ÷ n |
| `used` | 活用有無 | ―（新規生成） | a = 0（暫定案） |

**`order_events`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | 要確認 | source_order_headerから取得（仮称） |
| `order_date` | 発注日 | 要確認 | source_order_headerから取得（仮称） |
| `order_status` | 発注状態 | 要確認 | source_order_headerから取得（仮称） |
| `order_line_id` | 発注明細ID | 要確認 | source_order_detailから取得（仮称） |
| `order_qty` | 発注数量 | 要確認 | source_order_detailから取得（仮称） |
| `sku_id` | SKU識別子 | 要確認 | source_sku_attributesから取得（仮称） |
| `order_id` | 発注キー | 要確認 | ヘッダー・明細の結合用。出力しない |
| `item_key` | 商品属性結合キー | 要確認 | 明細と属性の結合用。構成・生成方法要確認。出力しない |
| `is_valid_order / is_valid_line` | 有効発注・明細フラグ | 要確認 | 承認済み業務条件から生成する想定。出力しない |

**`sku_sales_bridge`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | 要確認 | source_sku_sales_historyから取得（仮称） |
| `link_week` | 対応履歴の対象週 | 要確認 | source_sku_sales_historyから取得（仮称） |
| `sku_id` | SKU識別子 | 要確認 | source_sku_sales_historyから取得（仮称） |
| `season_year` | 対象年 | 要確認 | source_sku_sales_historyから取得（仮称） |
| `season_id` | シーズン | 要確認 | source_sku_sales_historyから取得（仮称） |
| `sales_group_id` | 販売集約ID | 要確認 | source_sku_sales_historyから取得（仮称） |

**`aggregate_orders`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | order_events.business_id | 引き継ぎ |
| `season_year` | 対象年 | sku_sales_bridge.season_year | 引き継ぎ |
| `season_id` | シーズン | sku_sales_bridge.season_id | 引き継ぎ |
| `sales_group_id` | 販売集約ID | sku_sales_bridge.sales_group_id | 引き継ぎ |
| `order_week` | 発注週 | ―（新規生成） | order_events.order_date を月曜始まりの週に変換 |
| `has_order` | 発注有無 | ―（新規生成） | 一意に紐付いた発注明細が存在する集約・週にTRUEを付与 |
| `未定（紐付け品質）` | 未対応・多重対応等 | ―（新規生成予定） | 監査台帳で管理する想定。現SQLでは未出力 |

**`usage_panel`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | eligible_groups.business_id | 引き継ぎ |
| `season_year` | 対象年 | eligible_groups.season_year | 引き継ぎ |
| `season_id` | シーズン | eligible_groups.season_id | 引き継ぎ |
| `sales_group_id` | 販売集約ID | eligible_groups.sales_group_id | 引き継ぎ |
| `snapshot_date` | 計画取得断面日 | eligible_groups.snapshot_date | 引き継ぎ |
| `sales_start_week` | 販売開始週 | eligible_groups.sales_start_week | 引き継ぎ |
| `sales_end_week` | 販売終了週 | eligible_groups.sales_end_week | 引き継ぎ |
| `plan_qty` | 集約単位の計画数量 | eligible_groups.plan_qty | 引き継ぎ |
| `official_qty` | 集約単位のオフィシャル計画数量 | eligible_groups.official_qty | 引き継ぎ |
| `used` | 活用有無 | aggregate_usage.used | 引き継ぎ |
| `has_order` | 当週発注有無 | aggregate_orders.has_order | 同一集約・断面週で左結合。完全性確認済みの場合のみNULLをFALSEに変換 |

**`usage_summary`**

| 分析用カラム | 業務上の意味 | 元カラム名・参照列 | 取得・生成方法 |
|---|---|---|---|
| `business_id` | 事業 | usage_panel.business_id | 引き継ぎ |
| `season_year` | 対象年 | usage_panel.season_year | 引き継ぎ |
| `season_id` | シーズン | usage_panel.season_id | 引き継ぎ |
| `snapshot_date` | 計画取得断面日 | usage_panel.snapshot_date | 引き継ぎ |
| `n` | 対象集約数 | ―（新規生成） | COUNT(*) |
| `used_n` | 活用あり集約数 | ―（新規生成） | COUNTIF(used) |
| `total_qty` | 全対象計画数量 | ―（新規生成） | SUM(plan_qty) |
| `used_qty` | 活用あり計画数量 | ―（新規生成） | used がTRUEの plan_qty を合計 |
| `order_n` | 当週発注あり集約数 | ―（新規生成） | COUNTIF(has_order) |
| `order_used_n` | 当週発注ありかつ活用あり集約数 | ―（新規生成） | COUNTIF(has_order AND used) |
| `order_qty` | 当週発注ありオフィシャル計画数量 | ―（新規生成） | has_order がTRUEの official_qty を合計。発注数量ではない |
| `order_used_qty` | 当週発注ありかつ活用ありオフィシャル計画数量 | ―（新規生成） | has_order と used がTRUEの official_qty を合計 |
| `count_rate` | 件数活用率 | ―（新規生成） | used_n ÷ n |
| `qty_rate` | 数量活用率 | ―（新規生成） | used_qty ÷ total_qty |
| `order_count_rate` | 発注あり件数活用率 | ―（新規生成） | order_used_n ÷ order_n |
| `order_qty_rate` | 発注あり数量活用率 | ―（新規生成） | order_used_qty ÷ order_qty |
| `未定（部門・コアカテゴリ等）` | 追加集計軸 | 要確認 | 現SQLのGROUP BYには未追加 |

##### データ品質管理（業務判定とは別）

- 対象週の欠落、指数・限定・売変フラグのNULL、キー重複、販売期間不明・対象週ゼロを検出する。
- 欠損のある断面は再取得・修復し、完全性を確認してから集計する。対象を黙って除外しない。
- 発注紐付けの完全性、数量の欠損・負値も指標算出前に確認する。
- 分母ゼロの指標は算出対象外（業務分類とは別）。

<a name="source-4"></a>

## 4. タスク2の分析前提

データを取る前に合意しておきたい項目。具体的な業務コード・年月・除外値は公開用にマスク。

| 項目 | 内容 | 備考 |
|---|---|---|
| 対象シーズン | 対象年SS（Sp・Su別） | |
| 対象事業 | 5事業 | 4-1との不一致は要確認 |
| 評価対象 | 販売集約、指定MDカテゴリ以外 | |
| 対象部門 | 指定範囲を除く2桁部門 | |
| 評価断面 | 販売開始前の候補断面 | 4-2 |
| 対象集約（Sp） | 評価断面で波形が存在し、指定のオフィシャル販売開始・終了条件を満たす集約 | 予測なしは対象外、原資料にカバー率の記載あり |
| 評価期間（Sp） | 指定期間 | 終売期でなくプレ発注がカバーする範囲 |
| 対象集約（Su） | 評価断面で波形が存在し、指定のオフィシャル販売開始・終了条件を満たす集約 | 予測なしは対象外、原資料にカバー率の記載あり |
| 評価期間（Su） | 指定期間 | 終売期でなくプレ発注がカバーする範囲 |
| 集約波形・計画波形 | 評価断面の集約波形と同断面の意思入れ後計画 | |

評価期間は現状案。全期間の方がよければ変更可。

### 4-1. 対象事業

比較的事業規模が大きく、地域特性が異なる6事業を対象とする（原資料記載）。事業一覧は非公開。前表の5事業との不一致は未解決。

### 4-2. 評価断面の決め方

ユーザの意思入れが概ね完了しており、かつ販売開始前の断面を候補とする。

<a name="source-5"></a>

## 5. タスク2：異常波形が発生するケースの特定（目的②）

### 5-1. i) 意思入れケースから、ユーザが違和感を持つ箇所を明確にする

限定・売変以外で意思入れされているケースから、ユーザがどの部分に違和感を持って波形を修正しているかを明確にする。

| 観点 | 見ること |
|---|---|
| 時期 | 意思入れが入る週（立ち上がり、実需期、終売前など） |
| 方向 | 予測を上げているか、下げているか |
| 形状 | 意思入れ前後の波形の差（高さ、ピーク位置、傾き） |
| 属性 | 意思入れが多い事業・部門・コアカテゴリ |

### 5-2. ii) 予測に対して、非常に大きな誤差が発生するケースを特定する

**ケース1：初週付近の実需期間と伸び率で、実績と予測が大きくずれるケース**

- 単週のずれではなく、初週付近から実需期への伸び率のずれを見る。
- 例：実績は立ち上がりで伸びているのに予測波形がフラット。
- ずれの判定基準：【未定】

**ケース2：精度に問題があるケースの共通点を見る**

- 実績の波形が異常なケースを除いたうえで、集約の属性・時期の共通点を見る。
- 部門・コアカテゴリで実績波形をグルーピングし、グループ内の異常実績波形を除く。
- 異常の判定基準：【未定】
- 2-3の限定・売変・欠品を考慮する。

**補足指標案（原資料の確定指標ではない）：** 予測と補正実績を共通観測週の各総量で割り、週別構成比を計算する。評価対象週について構成比の差の絶対値を合計する。両系列の総量は正とする。評価対象週だけで構成比を計算する案も感度比較。初期から実需期への伸び、ピーク数・位置も検証する。

![合成波形例](figures/case-1.svg)

左は週別数量、右は各系列総量で規格化した構成比。青＝実績、橙＝CPP。合成例。初週過大とピーク位置の差を確認する。

### 5-3. iii) 異常パターンを定義し、影響範囲を特定する

i、iiの結果から異常パターンを定義し、パターンごとに影響範囲を特定する。

| 異常パターン | 定義 | 該当集約数（発生率） | 主な属性・時期 |
|---|---|---|---|
| （例）フラットな波形 | 【i、iiの結果から定義】 | | |
| … | | | |

補足可視化案（合成例）：件数・数量の影響範囲。金額は定義・データ取得後に追加。

![異常パターン別影響範囲](figures/impact-pattern-rates.svg)

<a name="source-6"></a>

## 6. タスク3：改善策（アクションプラン）

iii)で整理した異常パターンに対し、波形要因で実際に欠品・過剰在庫を引き起こしたケースを特定する。業務効果の大きい順に優先順位をつける。

| 異常パターン | 改善策の候補 | 担当 | 優先度 |
|---|---|---|---|
| 【5-3の結果から記載】 | | | |

- ユーザの意思入れによる解決策も取りえるが、アルゴとしては意思入れなく使える波形を目指すべき。
- 意思入れによる解決は基本改善案として採用しないが、アルゴで解決できない課題の場合は採用する方針。

補足可視化案（合成例）：改善前後の波形比較。実際の業務効果を示すものではない。

![改善前後の波形](figures/improvement-waveform.svg)

<a name="source-7"></a>

## 7. スケジュール（案）

| タスク | 内容 | 期間 |
|---|---|---|
| 前提合意 | 未決定事項を決める | 【未定】 |
| タスク1 | 活用率の算出・可視化 | 【未定】 |
| タスク2 | 異常波形ケースの特定・影響範囲 | 【未定】 |
| タスク3 | 改善策の整理 | 【未定】 |

別添工数見積もりに基づく補足図（確定日程ではない）。

![工数見積もり（所要日数）](figures/v2-effort-schedule.svg)

原資料の参照先「8章」は添付原本に存在しないため要確認。

### 補足：実装前確認



- CPP連携対象の取得元、販売期間、断面範囲、数量の定義。
- 指数の型・NULL・境界、連続週の範囲、限定・売変フラグの意味。
- 発注状態、SKU生成キー、発注週対応、未対応・多重対応。
- TVF権限・スキーマ、断面の完全性、重複・数量保存。
- 合成例とSQLの一致、欠測・ゼロ分母・閾値境界の検証。
- 実データ取得・SQL実行・ブラウザ描画は未実施。

原資料の非公開原本を業務上の正本とする。公開版はマスク済み派生資料。
