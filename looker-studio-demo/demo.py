import argparse
from collections import defaultdict
from datetime import date

def aggregate(rows):
    totals = defaultdict(int)
    for week, category, sales in rows:
        totals[(week, category)] += sales
    return [(w, c, s) for (w, c), s in sorted(totals.items())]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--project")
    args = parser.parse_args()
    if args.project:
        from google.cloud import bigquery
        client = bigquery.Client(project=args.project, location="US")
        rows = [(r.week, r.category, r.sales) for r in client.query(
            f"SELECT week, category, sales FROM `{args.project}.demo.raw_sales`"
        ).result()]
    else:
        rows = [(date(2026, 1, d), c, s) for d, a, b in
                [(5,100,50),(12,120,80),(19,150,100)]
                for c,s in [("A",a),("B",b)]]
    result = aggregate(rows)
    for row in result:
        print(*row)
    print("Total:", sum(r[2] for r in result))
    if args.project:
        config = bigquery.LoadJobConfig(
            schema=[bigquery.SchemaField("week","DATE"),
                    bigquery.SchemaField("category","STRING"),
                    bigquery.SchemaField("sales","INTEGER")],
            write_disposition="WRITE_TRUNCATE")
        client.load_table_from_json(
            [dict(week=w.isoformat(),category=c,sales=s) for w,c,s in result],
            f"{args.project}.demo.weekly_sales", job_config=config).result()
    else:
        assert sum(r[2] for r in result) == 600

if __name__ == "__main__":
    main()
