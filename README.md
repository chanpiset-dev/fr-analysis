# FR Analysis

個別の分析タスクの方法論、評価設計、検証手順を整理する公開用リポジトリです。実データや社内資料は掲載しません。

## Analysis index

| Task | Scope | Status |
|---|---|---|
| [Forecast retrospective](https://github.com/chanpiset-dev/fr-analysis/tree/analysis/2026-10-cpp-retrospective/analyses/2026-10_cpp-retrospective) | 予測活用・波形評価・改善候補の一般的な分析設計 | 設計案 |

## Structure

- `main`: 共通基盤と分析タスクの索引のみ
- `analysis/YYYY-MM-task-name`: mainから作成するタスク専用ブランチ
- `analyses/YYYY-MM_task-name/`: 専用ブランチ内の独立した記録
- 個別分析は原則mainにマージせず、索引から専用ブランチへリンクする
- `README.md`: 各タスクの目的、状態、成果物への入口
- `docs/`: 分析設計、検証方法、公開可能な知見

必要になった段階で共通方法論やコードのフォルダを追加します。

## Publication policy

公開前に機密情報、内部識別子、実データ、個人情報、非公開資料、認証情報が含まれないことを確認します。公開許可のない業務資料は保存しません。設計案と実証結果は区別します。
