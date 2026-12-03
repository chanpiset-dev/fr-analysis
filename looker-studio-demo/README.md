# BigQuery → Python → Looker Studio 入門

完全な合成データ。社内データ不要。実際のクラウド接続は自分の権限で行う。課金が発生し得るため個人の練習用プロジェクトを使う。

## 1. BigQueryでデータ作成
[BigQuery](https://console.cloud.google.com/bigquery) で練習用プロジェクトを選択し、USリージョンに demo データセットを作る。create_demo.sql の YOUR_PROJECT を自分のプロジェクトIDに置換して実行。

| week | category | sales |
|---|---|---:|
| 2026-01-05 | A | 100 |
| 2026-01-05 | B | 50 |
| 2026-01-12 | A | 120 |
| 2026-01-12 | B | 80 |
| 2026-01-19 | A | 150 |
| 2026-01-19 | B | 100 |

## 2. Pythonで読み込み・集計
まずクラウドなしで試す：
```bash
cd looker-studio-demo
python demo.py
```
次に実際のBQ接続（Google Cloud CLIをインストール済みとする）：
```bash
python -m pip install -r requirements.txt
gcloud auth application-default login
python demo.py --project YOUR_PROJECT
```
Pythonは週・カテゴリ別に売上を合計し、demo.weekly_sales に保存する。再実行はこの練習用テーブルを上書きする。BQのジョブ実行、元テーブル読み取り、出力テーブル書き込み権限が必要。

期待結果：週別合計 150, 200, 250、全期間600。ローカルモードはBQを模擬するだけで接続しない。

## 3. Looker Studio
[Looker Studio](https://lookerstudio.google.com/) → 作成 → レポート → BigQuery → 自分のプロジェクト → demo → weekly_sales → 追加。
Pythonの接続をLooker Studioに設定する必要はない。両方が同じBQテーブルを使う。

| グラフ | ディメンション | 指標 |
|---|---|---|
| 時系列 | week（日付） | SUM(sales) |
| 棒グラフ | category | SUM(sales) |
| スコアカード | なし | SUM(sales) |
| プルダウン | category | フィルター |

日付範囲は2026-01-05〜2026-01-19に設定。カテゴリAを選ぶと週別100,120,150、合計370になる。Bは合計230。

[完成イメージ（SVG）](preview.svg)

## 4. Pythonなしの方法
aggregate_demo.sql を実行すれば同じ出力テーブルを作成できる。Looker Studioの設定は同じ。

## 5. 後片付け
練習終了後、不要なら demo データセット内の練習用テーブルを削除する。認証情報をGitHubに置かない。実際のBQ・Looker Studio接続は未検証。
