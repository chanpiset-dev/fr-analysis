# CPP活用状況分析 — GitHub Copilot 引き継ぎプロンプト

## 1. 依頼と作業境界
あなたは案件側の GitHub Copilot として、既存 Streamlit プロトタイプを業務環境へ移行する支援を行う。まず読み取り専用で案件リポジトリ、GCP構成、正式仕様、権限、既存CIを確認し、差分・設計・検証計画・費用・残課題を提示すること。ユーザー合意前にアプリ、SQL、インフラ、権限、デプロイを変更しない。顧客データや認証情報を外部・個人リポジトリへ転送しない。

## 1.1 確定した担当分担（他の記述に優先）
- ユーザー担当: sql/01_create_usage_panel.sql までを案件側で作成する。粒度は事業×販売集約ID×断面。イヤーシーズン（例26Su）、部門、件数・数量・活用判定に必要な値を含む。Copilotは01を読み取り、出力契約を確認するが変更しない。不足はユーザーに相談する。
- Copilot担当: 同じsql/フォルダの02_calculate_usage_rate.sqlを作成・改訂し、Streamlit用集計をBigQuery側で実施する。基本粒度は事業×イヤーシーズン×部門×断面を候補とし、加算可能な分子・分母と4分類別計画数量を保持する。必要な集計粒度を設計し、重複集計を防ぐ。
- Copilot担当: 02の集計結果を入力として既存dashboard/を本番化し、UI/UXを維持する。Streamlitではフィルターに応じた再集計・率の再計算・可視化を行う。原始パネルの読み込みを既定案としない。
- Copilot担当: GCPデプロイ設計・検証。すべての実装はユーザー合意後。

## 2. 起点と現状
- 参照元: chanpiset-dev/fr-analysis / analysis/2026-10-cpp-retrospective
- UI最終確認済みコミット: ac4efedcbfd404532f29bfc18064a9e992ee4cea
- パス: analyses/2026-10_cpp-retrospective/tasks/task-01-usage-analysis/dashboard/
- UI開発は一旦終了。ダミーデータでの旧版のユーザー画面確認あり。最終コミットのブラウザ・テスト実行、本番接続、デプロイは未確認。
- READMEは現行UIより古い。コードを優先して確認する。
- SQLは暫定・未承認。正式仕様と突合し、無断で変更しない。

## 3. Streamlit設計
| ファイル | 責務 |
|---|---|
| app.py | ページ切替、フィルター、KPI、Plotly、表・CSV、CSS |
| data_logic.py | generate(seed=42)、summarize、aggregate、METRICS |
| requirements.txt | Streamlit >=1.40,<2、pandas >=2.2,<3、numpy >=1.26,<3、Plotly >=5.24,<7、pytest >=8,<10 |
| .streamlit/config.toml | テーマ設定（移行時に現物確認） |
| tests/ | 集計テスト（実行結果を新たに取得する） |

現行フロー: generate → summarize(by_department=True) → st.cache_data の load → 共通フィルター → ページ別 aggregate → 可視化。Page 1 は部門集計を事業×シーズン×断面へ再集計。Page 2 は部門別集計。設定駆動型への移行は保留。既存構成を尊重し、必要最小限の分離を提案する。

### Page 1 事業別分析
全対象断面の活用率（4 KPI）、4指標の事業別時系列、対象規模（個数/数量）、4分類の100%積み上げ（個数/計画数量）、事業×断面ヒートマップ（4指標）、事業・シーズン比較（左右に個数/数量、発注あり/全体切替）、集計明細・CSV。

### Page 2 部門別分析
最高活用率の2 KPI（部門名・分子分母）、個数/数量ランキング左右並列、個別順位/共通順序、4指標集計表、部門×断面ヒートマップ（ランキングの集計対象に連動して2指標を選択）、集計明細・CSV。

### UI受入条件
Analyticsダークテーマ（背景 #111b2c、パネル #1c293c、主要文字 #edf3fb、KPI #73b6f4）。KPI太字、部門名準太字、分子分母を同一カードに配置。ページメニューと目次、事業・シーズン・対象断面、全選択/全解除/初期化、ページ間フィルター保持。ヒートマップは0%薄色、100%濃色、欠損灰色、数値表示は自動/表示/非表示。自動は26列以下かつ260セル以下。積み上げの数値は5%未満非表示。割合軸0〜100%、日本語定義はスラッシュ表記、不要な注釈を避ける。サンプル表示は実データ接続を検証してから削除。CSSによるDeployボタン非表示はセキュリティ対策ではない。

## 4. データ契約と正式仕様確認
原始パネルの論理キー: bu_cd × sls_sum_id × if_mt_oprn_date。必須入力: bu_cd, sls_sum_id, if_mt_oprn_date, yr_ssn, department_cd, plan_used, has_order, is_utilized, plan_qty, order_qty。
plan_used=true は意思入れあり。is_utilized = NOT plan_used AND has_order。発注ありは現行SQLでは同一販売集約・発注週のSKU別純発注数量が正のSKUが1つ以上。計画基準LEFT JOIN。断面週と発注作成週は月曜起点。週別意思入れなしは指数0.9超1.1未満、同一指数3週以上連続、限定または売変のOR。断面判定は現行SQLではLOGICAL_OR(plan_used)。正式閾値、対象販売期間、発注取消、負数量、マスタ時点、JOIN完全性を確認する。

現行SQL 01_create_usage_panel.sql は yr_ssn と department_cd を出力しない。02_calculate_usage_rate.sql は事業×断面のみ。したがって既存出力をそのまま全ページに接続できない。ユーザーが案件側の01で属性を付与する。Copilotは出力契約・一意性を確認し、不足や多重JOINの懸念はユーザーに報告する。複数属性に属する販売集約の扱いは合意必須。物理名を推測しない。

### 現行4指標（暫定）
| 指標 | 分子 / 分母 |
|---|---|
| 発注あり（個数ベース） | utilized_count / ordered_count |
| 発注あり（数量ベース） | utilized_order_qty / ordered_qty |
| 全体（個数ベース） | utilized_count / total_count |
| 全体（数量ベース） | utilized_plan_qty / total_plan_qty |

分母0はNULL/NaN。複数断面は延べ販売集約観測数でありユニーク商品数ではない。率の平均ではなく分子・分母を合算して再計算。既存SQLのTODOにある usage-rate-design.md 第6章との差異（全体指標の発注条件、発注あり数量の正式計画数量重み）を正式資料・担当者と照合し、承認前に定義を変えない。

集計済み入力の候補粒度: bu_cd × yr_ssn × department_cd × if_mt_oprn_date。加算可能な9列: total_count, ordered_count, utilized_count, unadjusted_count, total_plan_qty, unadjusted_plan_qty, utilized_plan_qty, ordered_qty, utilized_order_qty。加えて4分類別計画数量を保持すること。現行 app.py の数量内訳は generate() を直接再呼出ししており、load() だけ本番化するとダミーと実績が混在する重大な問題がある。全グラフを同一の本番データ契約に統一する。4分類は活用、意思入れあり・発注あり、意思入れなし・発注なし、意思入れあり・発注なし。数量内訳の分母は全計画数量。

## 5. BigQuery接続設計（提案段階）
案件の正式なテーブル/ビュー/TVF、更新頻度、データ量、アクセス制約を調査。確定方針: ユーザー作成の01出力を入力に、Copilotが02でBigQuery側の集計を実装し、Streamlitはその結果を読み込み再集計・可視化する。物理化方式、更新方法、必要な追加集計粒度は費用・転送量・再現性・権限を踏まえて提案する。google-cloud-bigquery等の追加依存は承認後。ADCと専用サービスアカウントを優先し、鍵ファイルをコミットしない。パラメータ化クエリ、必要列・期間のみ、パーティション絞り込み、dry run/maximum_bytes_billed、キャッシュTTLと更新時点を検討。ユーザー別権限がある場合は共有キャッシュによる漏えいを防ぐ。ローカル・検証・本番設定を分離する。

## 6. GCPデプロイ設計（提案段階）
社内標準が最優先。Cloud Run + Artifact Registry + 承認済みCIを候補とし、既存基盤があれば再利用する。Streamlitは0.0.0.0と環境変数PORT（通常8080）で起動するコンテナを検討。認証済み社内ユーザーのみアクセスできる構成（組織のSSO/IAP等の対応方式を確認）。匿名公開を既定にしない。実行SAに必要最小限のBigQueryジョブ実行権限と対象データ読取権限を付与する案をレビュー。WebSocket、タイムアウト、同時接続、セッション状態、メモリ、コールドスタート、ログ、費用上限、ロールバックを検証。CSV出力もデータ持出しポリシーに従う。実際のプロジェクトID・リージョン・権限・公開先は未確定。

## 7. 残課題と受入検証
- [ ] 正式な4指標・対象母集団・マスタ属性・発注定義の承認
- [ ] 本番データ契約と一意性、NULL、負数量、未紐付け、日付型の検証
- [ ] ダミー直接参照の除去と4分類数量の整合
- [ ] SQLとPythonの分子分母・率の突合、部門合計と事業合計の一致、分母0、欠損週、4分類合計100%（分母正の場合）
- [ ] pytestを実行し件数・失敗・ログを記録。Streamlitバージョンを固定し segmented_control、column_config、anchor の互換性を確認
- [ ] 両ページ、全フィルター、目次、順位、数値表示、CSV、空データ、狭い画面、文字コントラストを実ブラウザで検証
- [ ] サンプル表示・開発UIを本番接続後に整理
- [ ] GCP認証・認可、権限外アクセス拒否、キャッシュ、負荷・費用、ログ、デプロイ・ロールバック確認
- [ ] READMEと運用手順を更新。設定駆動化は別フェーズ

ローカル確認: dashboard ディレクトリで python -m pip install -r requirements.txt、python -m pytest tests -q、streamlit run app.py。現行の実行結果を推測しない。

## 8. Copilotの最初の回答
案件側の現物確認結果、既存資産との差分、未確定仕様、接続方式の比較、推奨構成、変更予定ファイル、工数・リスク、受入基準を簡潔に提示する。実装済み・検証済み・未確認を区別する。合意を待ってから実装し、コミット・CI・デプロイの証拠を記録する。
