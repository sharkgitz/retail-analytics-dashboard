/*
  Business context:
  This is the operational core of the project. The 8% return-rate threshold
  was defined as the point at which a product's returns represent a meaningful
  cost burden — credit note processing, restocking, warehouse handling, and
  customer service time. Below 8%, returns are within normal variance for
  wholesale gifting and homeware. Above it, the product warrants a specific
  conversation with the supplier about description accuracy or quality.

  The key question this query answers is not just "which products have high
  return rates" but "are the same products appearing repeatedly?" — because
  a product that spikes once is noise, but one that appears in this list
  month after month is a systemic issue that needs to be resolved before
  the next buying cycle, not after.

  Run this monthly and compare to the prior month's output.
  If the same StockCode appears 3+ months in a row, escalate to supplier.
*/

WITH sku_totals AS (
  SELECT
    StockCode,
    MAX(Description)                                   AS description,
    SUM(CASE WHEN Quantity > 0 THEN Quantity ELSE 0 END)        AS units_sold,
    SUM(CASE WHEN Quantity < 0 THEN ABS(Quantity) ELSE 0 END)   AS units_returned,
    SUM(CASE WHEN Revenue > 0 THEN Revenue ELSE 0 END)          AS gross_revenue,
    SUM(CASE WHEN Revenue < 0 THEN ABS(Revenue) ELSE 0 END)     AS return_value,
    COUNT(DISTINCT CASE WHEN Quantity > 0 THEN YearMonth END)   AS months_with_sales
  FROM `retail.transactions`
  WHERE Price > 0
  GROUP BY StockCode
  HAVING units_sold >= 50  -- exclude low-volume noise
),

flagged AS (
  SELECT
    StockCode,
    description,
    units_sold,
    units_returned,
    ROUND(SAFE_DIVIDE(units_returned, units_sold) * 100, 2)   AS return_rate_pct,
    ROUND(gross_revenue, 2)                                    AS gross_revenue,
    ROUND(return_value, 2)                                     AS return_value,
    months_with_sales,
    CASE
      WHEN SAFE_DIVIDE(units_returned, units_sold) > 0.08
      THEN 'FLAGGED — above 8% threshold'
      ELSE 'Within normal range'
    END                                                        AS anomaly_status
  FROM sku_totals
)

SELECT *
FROM flagged
WHERE anomaly_status = 'FLAGGED — above 8% threshold'
ORDER BY return_rate_pct DESC;

-- Summary stat: run separately to get the headline figure
-- SELECT
--   COUNT(*) AS flagged_skus,
--   ROUND(COUNT(*) / (SELECT COUNT(*) FROM flagged) * 100, 1) AS pct_of_active_skus
-- FROM flagged
-- WHERE anomaly_status = 'FLAGGED — above 8% threshold';
