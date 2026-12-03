CREATE OR REPLACE TABLE `YOUR_PROJECT.demo.weekly_sales` AS
SELECT week, category, SUM(sales) AS sales
FROM `YOUR_PROJECT.demo.raw_sales`
GROUP BY week, category;
