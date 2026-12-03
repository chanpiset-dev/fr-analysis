# Forecast retrospective

予測の利用状況と予測波形の品質を別々に評価し、改善候補を特定するための一般化された分析設計です。

- 状態: V2設計案（実データによる検証前）
- 成果物: [分析設計](docs/analysis-design.md)

公開版では組織固有の業務仕様、データソース、実績値、内部資料を省略しています。具体的な評価条件は対象システムの仕様確認後に決定します。

## メイン資料（まずこれだけ読む）

[CPP振り返り分析 — 統合分析設計書](docs/cpp-retrospective.md)

以下は旧版の補足資料。Task 1の定義はV2を優先。

- [統合実行計画](docs/execution-plan.md)

## CPP具体設計
- [具体的な分析設計](docs/cpp-analysis-design.md)
- [使用予定データ・結合要件](docs/data-requirements.md)

- [Task 1 — CPP活用状況の詳細設計](docs/task-01-usage-analysis.md)

- [Task 2 — 異常波形の詳細分析設計](docs/task-02-waveform-analysis.md)

- [Task 3 — 要因検証・改善策の詳細設計](docs/task-03-root-cause-and-improvement.md)

- [統合・批判的レビュー](docs/integrated-review.md)
- [合成波形パターン図](docs/figures/waveform-patterns.svg)

- [波形評価指標の合成データ検証](docs/waveform-metric-validation.md)

文書方針：各Markdown内で使用する記号・指標・表・図の意味をその場で定義し、他文書の参照を必須にしない。


- [指標間関係・多重分類・閾値感度](docs/waveform-metric-validation.md#指標間関係異常分類閾値感度の可視化)


- [自己完結性・可視化レビュー](docs/self-contained-review.md)
