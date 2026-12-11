# CPP Usage Analytics

Synthetic Streamlit prototype. Existing SQL unchanged. Four approved usage metrics are recomputed from summed numerators and denominators. Seasons: 25Su, 25Wi, 26Su, 26Wi; business codes and season windows are illustrative. Weekly snapshots 2025-04-28 to 2026-09-28.

```bash
cd dashboard
pip install -r requirements.txt
python generate_dummy_data.py
python -m pytest tests -q
streamlit run app.py
```

CSV generation is optional: app generates seeded data on startup. Includes 2×2 trend charts, season-dependent date bounds, population trends, exclusive four-category breakdown, and BU × snapshot heatmap. KPI totals count snapshot observations, not unique products across time. Multiple seasons are pooled by summing denominators and numerators. Nine tests reconstructed; execution of this reconstructed version and browser verification pending. Original ZIP is not copied byte-for-byte.

## Department analysis
Sidebar switches between business and department pages. Both use the same synthetic panel; department assignments are illustrative and stable by sales aggregation ID. Page 1 rolls up department-level components. Page 2 shows department × snapshot heatmap and period ranking with the selected metric. Existing season windows are unchanged. Browser execution not verified.

## 承認済み修正設計（2026-12-11）

元資料3-2を採用。意思入れなしを共通基準とし、発注有無は母集団の条件とする。01の `plan_used` はTRUEの意味を維持して `is_adjusted` に改名し、共通判定としての `is_utilized` は削除する。01はユーザー担当。週別OR条件・断面LOGICAL_OR・発注判定は今回変更しない。計画基準LEFT JOINと事業×販売集約×断面の一意性を維持する。yr_ssn、department_cdを保持し、数量指標はすべてplan_qtyを使用する。別の計画数量カラムは設けない。

02の候補粒度は事業×イヤーシーズン×部門×断面。以下の加算可能な分子分母を保持する。

| 指標 | 分子 | 分母 | 率カラム（維持） |
|---|---|---|---|
| 全体・個数 | unadjusted_count | total_count | overall_count_usage_rate |
| 発注あり・個数 | ordered_unadjusted_count | ordered_count | ordered_count_usage_rate |
| 全体・数量 | unadjusted_plan_qty | total_plan_qty | overall_qty_usage_rate |
| 発注あり・数量 | ordered_unadjusted_plan_qty | ordered_plan_qty | ordered_qty_usage_rate |

分母0はNULL/NaN。率の平均は禁止。発注数量は発注判定・診断用であり率の重みではない。4分類（意思入れなし/あり×発注あり/なし）の個数と計画数量を保持し、全体との一致を検証する。内訳と数量指標はplan_qtyで統一する。StreamlitはMETRICS、集計・KPI・推移・比較・ランキング・ヒートマップ・明細CSVを同期し、内訳を「意思入れ・発注状況の内訳」とする。内訳グラフのダミー直接再生成は除去済み。本番接続は未実施。既存UI/UXを維持する。

合成例 A/B/C/D（意思入れなし・発注あり／意思入れあり・発注あり／意思入れなし・発注なし／意思入れあり・発注なし）、計画数量200/400/100/300、発注数量270/80/0/0。期待値は全体個数50%、発注あり個数50%、全体数量30%、発注あり数量33.33%。SQL/Python突合、分母0、4分類合計、再集計、一意性を検証する。

段階別承認を維持：Phase 1 ユーザー作成01の契約確認 → Phase 2 設定化 → Phase 3 02の集計・実行結果レビュー → Phase 4 Streamlit → Phase 5 GCP。各完了時に停止し明示承認を待つ。デプロイ前にも承認を得る。01・02は新指標へ修正済み（事業×断面の集計）。Streamlitの合成データ版も新定義に修正済み。

### 2026-12-11 追加合意
数量指標は全体・発注ありとも既存の `plan_qty` を使用する。別の数量カラムは不要。01・02のSQLは修正済み、Streamlitの合成データ版は修正済み。SQLのCTE別目的・入力・粒度、日本語コメント、インデントを維持する。段階別レビューを継続し、案件側01の属性付与後に02の集計粒度を拡張する。

画面上の個数の単位・説明は「集約数」に統一。4分類はSQL 02と同じ加算カラムを使用。合成データ版のコード・テストを更新済み。実行検証・案件側接続・デプロイは別途確認する。
