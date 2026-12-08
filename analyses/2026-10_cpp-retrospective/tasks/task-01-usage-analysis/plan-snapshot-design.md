# TVF計画履歴の断面蓄積設計

## 1. 目的・設計思想

販売集約別計画履歴TVF（`*_pln_hist_wk_sls_sum_cdi`）を週次断面ごとに呼び出し、活用率分析の入力として保存する。判定・集計は [活用率設計](usage-rate-design.md) に分離する。

| 原則 | 理由 |
|---|---|
| 断面単位で取得 | TVFの取得時点を明示する |
| 週別粒度を維持 | 後続の意思入れ判定に必要 |
| 保存前に検査 | 空結果や重複による既存データの破壊を防ぐ |
| 断面単位で置換 | 再実行による重複蓄積を防ぐ |
| 取得と分析を分離 | TVFを毎回呼び出さず分析を再実行できる |

## 2. テーブル作成フロー

```mermaid
flowchart TD
    A[開始日・終了日] --> B[月曜断面一覧]
    B --> C[断面を1件取得]
    C --> D["計画履歴TVF<br/>*_pln_hist_wk_sls_sum_cdi"]
    D --> E["stage<br/>断面別一時テーブル"]
    E --> F{空・NULLキー・重複検査}
    F -->|異常| X[停止・既存断面を保持]
    F -->|正常| G[トランザクション開始]
    G --> H[対象断面DELETE]
    H --> I[stageからINSERT]
    I --> J[COMMIT]
    J --> K["plan_snapshot<br/>永続中間テーブル"]
    J --> L[stage削除]
    L --> M{次の断面}
    M -->|あり| C
    M -->|なし| N[終了]
    K --> P[活用率分析]
```

## 3. テーブル設計

| テーブル | 種別 | 粒度 |
|---|---|---|
| `*_pln_hist_wk_sls_sum_cdi` | 既存TVF | 実スキーマ要確認 |
| stage | 一時テーブル | 事業・年・シーズン・販売集約・断面・販売週 |
| plan_snapshot | 永続中間テーブル（新規案） | stageと同じ |

以下は論理スキーマ案。元の提示SQLの英語名を維持し、確認済みの業務カラムとの対応を明記する。

| 保存カラム | 型案 | TVF取得元・生成方法 |
|---|---|---|
| snapshot_date | DATE | TVF引数の断面日。実際の if_mt_oprn_date と一致確認 |
| business_id | STRING | bu_cd |
| season_year | INT64 | 元カラム未確認 |
| season_id | STRING | 元カラム未確認 |
| sales_group_id | STRING | sls_sum_id |
| target_week | DATE | frst_dy_of_wk |
| adjustment_index | NUMERIC | adjst_val |
| promo_flag | BOOL | prom_perd から変換（条件・型要確認） |
| markdown_flag | BOOL | mkdn_rtio から変換（条件・型要確認） |
| plan_qty | NUMERIC | sls_qty |

キーは最初の6項目（断面、事業、年、シーズン、販売集約、販売週）。実データで一意性を検証する。限定・売変の原値を保持する必要があれば prom_perd、mkdn_rtio を追加する。CPP連携対象・販売期間の抽出は別途確定し、後続分析との契約を合わせる。

## 4. クエリ実装

### 4.1 初回のみ：保存先作成

```sql
CREATE TABLE IF NOT EXISTS `project.dataset.plan_snapshot` (
    snapshot_date DATE NOT NULL,
    business_id STRING NOT NULL,
    season_year INT64 NOT NULL,
    season_id STRING NOT NULL,
    sales_group_id STRING NOT NULL,
    target_week DATE NOT NULL,
    adjustment_index NUMERIC,
    promo_flag BOOL,
    markdown_flag BOOL,
    plan_qty NUMERIC
)
PARTITION BY snapshot_date
CLUSTER BY business_id, sales_group_id;
```

既存テーブルがある場合はスキーマを確認する。IF NOT EXISTS は既存スキーマを修正しない。

### 4.2 断面蓄積スクリプト

提示された動的SQL方式を維持する。TVF名・引数型・SELECT列は仮のインターフェースであり、実行前に第5章に従って置換する。USINGで断面日を渡し、文字列連結を避ける。以下はTVFがSTRING引数を受け取る仮定。

```sql
DECLARE start_date DATE DEFAULT DATE '2027-01-04';
DECLARE end_date DATE DEFAULT DATE '2027-03-29';

-- 01. 実行範囲を検査（月曜から月曜）
ASSERT start_date <= end_date AS 'Invalid date range';
ASSERT EXTRACT(DAYOFWEEK FROM start_date) = 2
   AND EXTRACT(DAYOFWEEK FROM end_date) = 2
AS 'Snapshot dates must be Mondays';

-- 02. 断面を古い順に処理
FOR s IN (
    SELECT d
    FROM UNNEST(
        GENERATE_DATE_ARRAY(start_date, end_date, INTERVAL 7 DAY)
    ) AS d
    ORDER BY d
) DO

    -- 03. TVF取得：実環境への置換箇所
    EXECUTE IMMEDIATE """
        CREATE TEMP TABLE stage AS
        SELECT
            @snapshot_date AS snapshot_date,
            business_id,
            season_year,
            season_id,
            sales_group_id,
            target_week,
            adjustment_index,
            promo_flag,
            markdown_flag,
            plan_qty
        FROM `project.dataset.plan_history_tvf`(@tvf_date)
    """
    USING s.d AS snapshot_date,
          CAST(s.d AS STRING) AS tvf_date;

    -- 04. 保存前の品質検査
    ASSERT (SELECT COUNT(*) FROM stage) > 0
        AS 'Check empty snapshot';

    ASSERT NOT EXISTS (
        SELECT 1
        FROM stage
        WHERE snapshot_date IS NULL
           OR business_id IS NULL
           OR season_year IS NULL
           OR season_id IS NULL
           OR sales_group_id IS NULL
           OR target_week IS NULL
    ) AS 'NULL key';

    ASSERT NOT EXISTS (
        SELECT 1
        FROM stage
        GROUP BY
            snapshot_date,
            business_id,
            season_year,
            season_id,
            sales_group_id,
            target_week
        HAVING COUNT(*) > 1
    ) AS 'Duplicate key';

    -- 05. 断面単位で既存データを安全に置換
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

    -- 06. 次の断面に備える
    DROP TABLE stage;
END FOR;
```

重要：上記DELETEは全事業・全シーズンを取得する前提。対象を絞る場合は取得条件とDELETE範囲を一致させる。空でないことだけでは全件取得を保証できないため、事業・シーズン別の期待件数や取得完了を確認してから更新する。TVFの断面が正しいことも元の断面列で検証する。本番実行前の必須事項とする。

### 4.3 動的SQLを省略できる場合

TVF名が固定でDATE型変数を受け取れる場合は、03を静的SQLに置換できる。

```sql
CREATE TEMP TABLE stage AS
SELECT
    s.d AS snapshot_date,
    t.business_id,
    t.season_year,
    t.season_id,
    t.sales_group_id,
    t.target_week,
    t.adjustment_index,
    t.promo_flag,
    t.markdown_flag,
    t.plan_qty
FROM `project.dataset.plan_history_tvf`(s.d) AS t;
```

列名は仮。STRING引数なら適切にCASTする。実TVFで動作確認後、可能なら簡潔な静的SQLを採用する。

## 5. 実環境への置換一覧

| 箇所 | 仮の記述 | 実環境での対応 |
|---|---|---|
| 4.1、4.2 DELETE/INSERT | project.dataset.plan_snapshot | 社内の新規保存先を指定 |
| 4.2 取得、4.3 | project.dataset.plan_history_tvf | 部分マスク名 `*_pln_hist_wk_sls_sum_cdi` に対応する実TVF |
| 4.2 USING | CAST(s.d AS STRING) | TVFの実引数型・引数数を確認 |
| 4.2 SELECT | business_id 等 | 第3章の対応表に従い実カラムをASで正規化 |
| 4.2 SELECT | promo_flag、markdown_flag | 元の限定・売変条件を確認し変換 |
| 4.2 取得条件 | 全事業・全シーズンの仮定 | 対象範囲・断面一致・取得完了条件を確定 |
| 4.2 DELETE | snapshot_dateのみ | 取得範囲を限定する場合は同じ条件を追加 |
| 4.2 DECLARE | 2027年の例示日付 | 実分析期間に変更 |

stageはダミーデータではなくTVF取得結果を保存する一時テーブルなので、物理名への置換不要。plan_snapshotは既存元テーブルではなく新規作成する保存先。今回のSQLにはUNNESTによる架空の販売計画行は含めない。

## 6. SQL文法と採用理由

| 文法 | 意味 | 今回の採用理由 |
|---|---|---|
| DECLARE / DEFAULT | 変数宣言・初期値 | 実行期間を一箇所で管理 |
| GENERATE_DATE_ARRAY | 日付配列生成 | 7日間隔の断面を列挙 |
| UNNEST | 配列を行に展開 | FORで処理可能にする |
| FOR / DO / END FOR | 行ごとの反復 | TVFを断面単位で呼ぶ |
| ORDER BY | 並び順指定 | 古い断面から処理 |
| EXECUTE IMMEDIATE | SQL文字列を実行 | 動的SQLが必要な場合に使用。固定TVFなら省略候補 |
| FORMAT / %s | 文字列への値埋め込み | 元SQLの方式。今回は値の埋め込みをUSINGに変更 |
| USING / @変数 | 動的SQLへ値を渡す | 日付型を保持し引用符の手作業を減らす |
| CAST | 型変換 | TVFの引数型に合わせる |
| CREATE TEMP TABLE AS | 一時テーブルに結果を保存 | 更新前の品質検査 |
| ASSERT | 条件が偽またはNULLなら停止 | 不正データを保存しない |
| NOT EXISTS / SELECT 1 | 該当行がないことを確認 | NULLキー・重複検出 |
| GROUP BY / HAVING | グループ集計・集計条件 | 複合キー重複検出 |
| BEGIN TRANSACTION | 一連の更新を開始 | DELETEとINSERTを一体化 |
| DELETE | 条件に一致する行を削除 | 古い断面を残さない |
| INSERT INTO / SELECT | 結果を追加 | 検査済み断面を保存 |
| COMMIT TRANSACTION | 更新確定 | 両更新が成功した時点で確定 |
| DROP TABLE | テーブル削除 | 次の断面でstageを再作成 |
| PARTITION BY | 日付で物理分割 | 断面単位の検索・更新を効率化 |
| CLUSTER BY | 指定列でデータを整理 | 事業・販売集約での検索効率化 |

## 7. 実行・検証

```sql
SELECT
    snapshot_date,
    business_id,
    season_year,
    season_id,
    COUNT(*) AS row_count,
    COUNT(DISTINCT sales_group_id) AS group_count,
    SUM(plan_qty) AS total_plan_qty
FROM `project.dataset.plan_snapshot`
GROUP BY 1, 2, 3, 4
ORDER BY 1, 2, 3, 4;
```

| ケース | 期待結果 |
|---|---|
| 初回 | 13断面（例示期間）を取得・保存 |
| 同じ断面を再実行 | 重複なし、同一入力なら同一結果 |
| 空結果・NULLキー・重複 | 更新前に停止 |
| INSERT失敗 | 未確定トランザクションをロールバック |
| 途中断面で失敗 | 以前にCOMMITした断面は保持 |
| 部分取得 | 期待範囲との突合で検出し更新停止（検査実装要） |

BigQueryでの実行は未検証。実TVFの引数・型、取得範囲、元断面の一致、正式な限定・売変条件、保存先権限を確認してから実行する。既存の活用率設計書は変更しない。
