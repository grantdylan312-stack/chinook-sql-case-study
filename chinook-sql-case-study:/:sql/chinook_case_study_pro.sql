/* ==========================================================
   SQL Case Study (Pro): Chinook Digital Music Store
   Author: Dylan Grant
   DB: Chinook (SQLite)
   Goal: Deep-dive revenue, growth, customers, product mix,
         geography, staff performance, and behavior patterns.
   ========================================================== */

/* ==========================================================
   0) QUICK SCHEMA CHECK
   ----------------------------------------------------------
   Confirm core tables exist (case-sensitive in SQLite).
   ========================================================== */
SELECT name FROM sqlite_master
WHERE type='table'
ORDER BY name;

/* ==========================================================
   1) REVENUE SNAPSHOT & GROWTH
   ----------------------------------------------------------
   What is total revenue, total orders?
   Then: yearly revenue + YoY growth.
   ========================================================== */

-- 1.1 Overall revenue & order count
SELECT
  ROUND(SUM(Total), 2) AS total_revenue,
  COUNT(*)             AS order_count
FROM Invoice;

-- 1.2 Revenue by year with YoY growth
WITH rev AS (
  SELECT
    strftime('%Y', InvoiceDate) AS year,
    ROUND(SUM(Total), 2)        AS revenue,
    COUNT(*)                    AS orders
  FROM Invoice
  GROUP BY strftime('%Y', InvoiceDate)
)
SELECT
  year,
  revenue,
  orders,
  ROUND(revenue - LAG(revenue) OVER (ORDER BY year), 2) AS revenue_abs_change,
  ROUND(
    100.0 * (revenue - LAG(revenue) OVER (ORDER BY year))
      / NULLIF(LAG(revenue) OVER (ORDER BY year), 0), 2
  ) AS revenue_yoy_pct
FROM rev
ORDER BY year;

-- 1.3 Monthly revenue (for seasonality)
SELECT
  strftime('%Y-%m', InvoiceDate) AS year_month,
  ROUND(SUM(Total), 2)           AS revenue,
  COUNT(*)                       AS orders
FROM Invoice
GROUP BY strftime('%Y-%m', InvoiceDate)
ORDER BY year_month;

/* ==========================================================
   2) CUSTOMER LIFETIME VALUE (LTV), ARPU, AOV
   ----------------------------------------------------------
   Who are our best customers? What do typical orders look like?
   ARPU: avg revenue per unique customer (by country too).
   AOV: avg order value at invoice level.
   ========================================================== */

-- 2.1 Top 15 customers by lifetime revenue
SELECT
  c.CustomerId,
  c.FirstName || ' ' || c.LastName AS customer_name,
  c.Country,
  ROUND(SUM(i.Total), 2)           AS lifetime_revenue,
  COUNT(i.InvoiceId)               AS orders
FROM Customer c
JOIN Invoice  i ON i.CustomerId = c.CustomerId
GROUP BY c.CustomerId
ORDER BY lifetime_revenue DESC
LIMIT 15;

-- 2.2 ARPU by country (Average revenue per unique customer)
WITH spend AS (
  SELECT CustomerId, SUM(Total) AS revenue
  FROM Invoice
  GROUP BY CustomerId
)
SELECT
  c.Country,
  ROUND(AVG(s.revenue), 2) AS arpu,
  COUNT(*)                 AS unique_customers
FROM Customer c
JOIN spend    s ON s.CustomerId = c.CustomerId
GROUP BY c.Country
ORDER BY arpu DESC, unique_customers DESC;

-- 2.3 Basket depth & AOV (items per order and avg order value)
WITH order_lines AS (
  SELECT
    il.InvoiceId,
    SUM(il.Quantity)                    AS items_in_order,
    ROUND(SUM(il.UnitPrice*il.Quantity), 2) AS order_gross
  FROM InvoiceLine il
  GROUP BY il.InvoiceId
)
SELECT
  ROUND(AVG(order_gross), 2)    AS avg_order_value,
  ROUND(AVG(items_in_order), 2) AS avg_items_per_order
FROM order_lines;

/* ==========================================================
   3) GEOGRAPHY & ACCOUNT OWNERSHIP
   ----------------------------------------------------------
   Which countries drive revenue? Which support reps manage the
   most revenue via their customer portfolios?
   ========================================================== */

-- 3.1 Revenue by billing country
SELECT
  BillingCountry AS country,
  ROUND(SUM(Total), 2) AS revenue,
  COUNT(*)             AS orders
FROM Invoice
GROUP BY BillingCountry
ORDER BY revenue DESC;

-- 3.2 Revenue managed by Sales Support Agents (via their customers)
WITH cust_rev AS (
  SELECT CustomerId, SUM(Total) AS revenue
  FROM Invoice
  GROUP BY CustomerId
)
SELECT
  e.EmployeeId,
  e.FirstName || ' ' || e.LastName AS rep_name,
  ROUND(SUM(cr.revenue), 2)        AS managed_revenue,
  COUNT(DISTINCT c.CustomerId)     AS customers_managed
FROM Employee e
JOIN Customer c ON c.SupportRepId = e.EmployeeId
JOIN cust_rev  cr ON cr.CustomerId = c.CustomerId
WHERE e.Title LIKE '%Sales Support Agent%'
GROUP BY e.EmployeeId
ORDER BY managed_revenue DESC;

/* ==========================================================
   4) PRODUCT MIX: GENRES, ARTISTS, PRICING
   ----------------------------------------------------------
   What sells? Which genres/artists dominate? Price dispersion?
   ========================================================== */

-- 4.1 Top genres by revenue and units
SELECT
  g.Name AS genre,
  ROUND(SUM(il.UnitPrice * il.Quantity), 2) AS revenue,
  SUM(il.Quantity)                           AS units_sold
FROM InvoiceLine il
JOIN Track t  ON t.TrackId  = il.TrackId
JOIN Genre g  ON g.GenreId  = t.GenreId
GROUP BY g.GenreId
ORDER BY revenue DESC;

-- 4.2 Top 15 artists by revenue
SELECT
  ar.Name                                    AS artist,
  ROUND(SUM(il.UnitPrice * il.Quantity), 2)  AS revenue,
  SUM(il.Quantity)                            AS units_sold
FROM InvoiceLine il
JOIN Track t   ON t.TrackId  = il.TrackId
JOIN Album al  ON al.AlbumId = t.AlbumId
JOIN Artist ar ON ar.ArtistId = al.ArtistId
GROUP BY ar.ArtistId
ORDER BY revenue DESC
LIMIT 15;

-- 4.3 Track pricing distribution (min/max/avg by genre)
SELECT
  g.Name AS genre,
  ROUND(MIN(t.UnitPrice), 2) AS min_price,
  ROUND(MAX(t.UnitPrice), 2) AS max_price,
  ROUND(AVG(t.UnitPrice), 2) AS avg_price,
  COUNT(*)                   AS track_count
FROM Track t
JOIN Genre g ON g.GenreId = t.GenreId
GROUP BY g.GenreId
ORDER BY avg_price DESC, track_count DESC;

/* ==========================================================
   5) TEMPORAL PATTERNS: WEEKDAY & HOUR
   ----------------------------------------------------------
   When do purchases occur? By weekday/hour.
   (InvoiceDate in Chinook has timestamps; SQLite strftime helps.)
   ========================================================== */

-- 5.1 Orders & revenue by weekday (0=Sunday … 6=Saturday)
SELECT
  CAST(strftime('%w', InvoiceDate) AS INT)   AS weekday_num,
  CASE CAST(strftime('%w', InvoiceDate) AS INT)
    WHEN 0 THEN 'Sun' WHEN 1 THEN 'Mon' WHEN 2 THEN 'Tue'
    WHEN 3 THEN 'Wed' WHEN 4 THEN 'Thu' WHEN 5 THEN 'Fri'
    ELSE 'Sat' END                            AS weekday_label,
  COUNT(*)                                    AS orders,
  ROUND(SUM(Total), 2)                        AS revenue
FROM Invoice
GROUP BY CAST(strftime('%w', InvoiceDate) AS INT)
ORDER BY weekday_num;

-- 5.2 Orders by hour (0–23) — if time component exists
SELECT
  CAST(strftime('%H', InvoiceDate) AS INT) AS hour_of_day,
  COUNT(*)                                AS orders
FROM Invoice
GROUP BY CAST(strftime('%H', InvoiceDate) AS INT)
ORDER BY hour_of_day;

/* ==========================================================
   6) COHORT SIGNALS (LIGHT): FIRST ORDER MONTH & REPEATERS
   ----------------------------------------------------------
   Identify a cohort by first purchase month; flag customers who
   made repeat purchases later (simple retention indicator).
   ========================================================== */

-- 6.1 Each customer's first purchase (cohort) and total orders
WITH first_order AS (
  SELECT
    CustomerId,
    MIN(date(InvoiceDate))                    AS first_date,
    strftime('%Y-%m', MIN(InvoiceDate))       AS cohort_ym
  FROM Invoice
  GROUP BY CustomerId
),
order_counts AS (
  SELECT CustomerId, COUNT(*) AS total_orders
  FROM Invoice
  GROUP BY CustomerId
)
SELECT
  c.CustomerId,
  c.FirstName || ' ' || c.LastName AS customer_name,
  f.cohort_ym,
  o.total_orders,
  CASE WHEN o.total_orders > 1 THEN 1 ELSE 0 END AS is_repeater
FROM Customer c
JOIN first_order  f USING (CustomerId)
JOIN order_counts o USING (CustomerId)
ORDER BY o.total_orders DESC, f.cohort_ym;

-- 6.2 Cohort grid: cohort month vs. active month count (customers with activity)
WITH first_order AS (
  SELECT
    CustomerId,
    strftime('%Y-%m', MIN(InvoiceDate)) AS cohort
  FROM Invoice
  GROUP BY CustomerId
),
activity AS (
  SELECT
    CustomerId,
    strftime('%Y-%m', InvoiceDate) AS ym
  FROM Invoice
  GROUP BY CustomerId, ym
),
cohort_matrix AS (
  SELECT
    f.cohort,
    a.ym,
    CAST((julianday(a.ym||'-01') - julianday(f.cohort||'-01'))/30.0 AS INT) AS month_index
  FROM first_order f
  JOIN activity   a USING (CustomerId)
)
SELECT
  cohort,
  month_index,
  COUNT(*) AS active_customers_in_cohort_month
FROM cohort_matrix
GROUP BY cohort, month_index
HAVING month_index >= 0
ORDER BY cohort, month_index;

/* ==========================================================
   7) RFM-LITE (NO SCORING): RECENCY, FREQUENCY, MONETARY
   ----------------------------------------------------------
   Compute days since last purchase (recency), total orders,
   and total revenue for each customer. (Scoring can be added
   later; here we keep numeric signals.)
   ========================================================== */

WITH recency AS (
  SELECT
    CustomerId,
    MAX(date(InvoiceDate)) AS last_date,
    CAST(julianday('2013-12-31') - julianday(MAX(date(InvoiceDate))) AS INT) AS recency_days
  FROM Invoice
  GROUP BY CustomerId
),
frequency AS (
  SELECT CustomerId, COUNT(*) AS orders
  FROM Invoice
  GROUP BY CustomerId
),
monetary AS (
  SELECT CustomerId, ROUND(SUM(Total), 2) AS revenue
  FROM Invoice
  GROUP BY CustomerId
)
SELECT
  c.CustomerId,
  c.FirstName || ' ' || c.LastName AS customer_name,
  r.recency_days,
  f.orders,
  m.revenue
FROM Customer c
JOIN recency  r USING (CustomerId)
JOIN frequency f USING (CustomerId)
JOIN monetary  m USING (CustomerId)
ORDER BY m.revenue DESC, r.recency_days ASC;

/* ==========================================================
   8) CROSS-SELL / BUNDLE HINTS (PAIR FREQUENCY)
   ----------------------------------------------------------
   Tracks co-purchased on the same invoice: simple pair counts.
   (Useful to hint “people who bought X also bought Y.”)
   ========================================================== */

WITH pairs AS (
  SELECT
    a.TrackId AS track_a,
    b.TrackId AS track_b,
    a.InvoiceId
  FROM InvoiceLine a
  JOIN InvoiceLine b
    ON a.InvoiceId = b.InvoiceId
   AND a.TrackId   < b.TrackId   -- avoid duplicates and self-joins
)
SELECT
  ta.Name AS track_a_name,
  tb.Name AS track_b_name,
  COUNT(*) AS co_purchase_count
FROM pairs p
JOIN Track ta ON ta.TrackId = p.track_a
JOIN Track tb ON tb.TrackId = p.track_b
GROUP BY p.track_a, p.track_b
HAVING co_purchase_count >= 2
ORDER BY co_purchase_count DESC, track_a_name, track_b_name
LIMIT 25;

/* ==========================================================
   9) CUSTOMER TIERS BY LIFETIME REVENUE (WINDOW FUNCTIONS)
   ----------------------------------------------------------
   Rank customers by revenue, assign tiers (Top, Mid, Long Tail).
   ========================================================== */

WITH cust_rev AS (
  SELECT
    c.CustomerId,
    c.FirstName || ' ' || c.LastName AS customer_name,
    ROUND(SUM(i.Total), 2)           AS revenue
  FROM Customer c
  JOIN Invoice  i ON i.CustomerId = c.CustomerId
  GROUP BY c.CustomerId
),
ranked AS (
  SELECT
    *,
    DENSE_RANK() OVER (ORDER BY revenue DESC) AS rnk,
    COUNT(*)     OVER ()                       AS total_customers
  FROM cust_rev
),
with_pct AS (
  SELECT
    *,
    ROUND(100.0 * (rnk - 0.5) / total_customers, 1) AS approx_percentile
  FROM ranked
)
SELECT
  CustomerId,
  customer_name,
  revenue,
  approx_percentile,
  CASE
    WHEN approx_percentile <= 10 THEN 'Top 10%'
    WHEN approx_percentile <= 40 THEN 'Mid 40%'
    ELSE 'Long Tail'
  END AS tier
FROM with_pct
ORDER BY revenue DESC;

/* ==========================================================
   10) DATA QUALITY QUICK CHECKS
   ----------------------------------------------------------
   Are there nulls or anomalies in core fields?
   ========================================================== */

-- 10.1 Nulls in Invoice key fields
SELECT
  SUM(CASE WHEN InvoiceId   IS NULL THEN 1 ELSE 0 END) AS null_invoiceid,
  SUM(CASE WHEN CustomerId  IS NULL THEN 1 ELSE 0 END) AS null_customerid,
  SUM(CASE WHEN InvoiceDate IS NULL THEN 1 ELSE 0 END) AS null_invoicedate,
  SUM(CASE WHEN Total       IS NULL THEN 1 ELSE 0 END) AS null_total
FROM Invoice;

-- 10.2 Negative or zero totals (should be none)
SELECT *
FROM Invoice
WHERE Total <= 0
LIMIT 10;

/* ==========================================================
   END — Chinook Case Study (Pro)
   ========================================================== */
