use food_ordering;
select * from delivery_partners;  
show tables;
-- =====================================================================
-- Q1. Top 10 customers by total spend (delivered orders only)
-- =====================================================================
select full_name, sum(total_amount) total_spent
from customers c join orders o
on c.customer_id = o.customer_id
where status = 'delivered'
group by full_name
order by 2 desc
limit 10;

-- =====================================================================
-- Q2. Best-selling menu items and the restaurant that sells them
-- =====================================================================
Select item_name,restaurant_name, sum(quantity) as total_quantity_sold
From menu_items mi Join order_items oi
on mi.item_id = oi.item_id
join orders o
on oi.order_id = o.order_id
join restaurants r
on o.restaurant_id = r.restaurant_id
group by item_name,restaurant_name
order by total_quantity_sold   desc
LIMIT 10;

-- =====================================================================
-- Q3. Top 5 cities by average order value (delivered orders)
-- =====================================================================
select city, round(avg(total_amount), 2) avg_order_value
from customers c join orders o
on c.customer_id = o.customer_id
where status = 'delivered'
group by city
order by 2 desc
limit 5;

-- =====================================================================
-- Q4. Popular restaurants (more than 30 delivered orders)
-- =====================================================================
SELECT r.restaurant_name, r.cuisine,
       COUNT(o.order_id) AS delivered_orders
FROM restaurants r
JOIN orders o ON o.restaurant_id = r.restaurant_id
WHERE o.status = 'Delivered'
GROUP BY r.restaurant_id, r.restaurant_name, r.cuisine
HAVING COUNT(o.order_id) > 30
ORDER BY delivered_orders DESC;

-- =====================================================================
-- Q5. Fastest delivery partners (at least 20 deliveries)
-- =====================================================================
SELECT p.full_name,
       COUNT(o.order_id) AS deliveries,
       ROUND(AVG(TIMESTAMPDIFF(MINUTE, o.order_datetime,
                 o.delivered_at)), 1) AS avg_minutes
FROM delivery_partners p
JOIN orders o ON o.partner_id = p.partner_id
WHERE o.status = 'Delivered'
GROUP BY p.partner_id, p.full_name
HAVING COUNT(o.order_id) >= 20
ORDER BY avg_minutes ASC
LIMIT 10;



-- =====================================================================
-- Q6. Customers with delivered orders who never left a review
-- =====================================================================
SELECT c.customer_id, c.full_name, c.city
FROM customers c
WHERE EXISTS (SELECT 1 FROM orders o
              WHERE o.customer_id = c.customer_id
                AND o.status = 'Delivered')
  AND NOT EXISTS (SELECT 1 FROM reviews rv
                  WHERE rv.customer_id = c.customer_id)
ORDER BY c.customer_id;

-- =====================================================================
-- Q7. Coupon impact: orders, discount given and revenue per coupon
-- =====================================================================
SELECT
    c.code,
    COUNT(o.order_id)      AS orders,
    SUM(o.discount_amount) AS total_discount,
    SUM(o.total_amount)    AS revenue
FROM coupons c
LEFT JOIN orders o
       ON o.coupon_id = c.coupon_id
      AND o.status = 'Delivered'
GROUP BY c.code
ORDER BY revenue DESC;



-- =====================================================================
-- Q8. Busiest hours and days of the week
-- =====================================================================
-- Q8a. By hour of day
SELECT
    HOUR(order_datetime) AS order_hour,
    COUNT(*)             AS orders
FROM orders
GROUP BY order_hour
ORDER BY orders DESC;


-- Q8b. By day of week (Mon-Sun order shown via WEEKDAY: 0 = Monday)
SELECT
    DAYNAME(order_datetime) AS day_name,
    COUNT(*)                AS orders
FROM orders
GROUP BY day_name
ORDER BY orders DESC;

-- Q8c. Busiest day + hour combination (top 10 slots)
SELECT
    DAYNAME(order_datetime) AS day_of_week,
    HOUR(order_datetime)    AS order_hour,
    COUNT(*)                AS orders
FROM orders
GROUP BY DAYNAME(order_datetime), HOUR(order_datetime)
ORDER BY orders DESC
LIMIT 10;


-- =====================================================================
-- Q9. Customers who have never placed an order
-- =====================================================================
SELECT c.customer_id, c.full_name, c.city
FROM customers c
LEFT JOIN orders o ON o.customer_id = c.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id;
-- =====================================================================
-- Q10. Cancellation rate by city + most common cancel reasons
-- =====================================================================
-- Q10a. Cancellation (and refund) rate per city
SELECT r.city,
    COUNT(*) AS total_orders,
    SUM(CASE WHEN o.status = 'Cancelled'
             THEN 1 ELSE 0 END) AS cancelled,
    ROUND(100 * SUM(CASE WHEN o.status = 'Cancelled'
          THEN 1 ELSE 0 END) / COUNT(*), 2)
          AS cancel_rate_pct
FROM orders o
JOIN restaurants r ON r.restaurant_id = o.restaurant_id
GROUP BY r.city
ORDER BY cancel_rate_pct DESC;


-- Q10b. Most common cancel reasons
SELECT
    cancel_reason,
    COUNT(*) AS cancelled_orders,
    ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_cancellations
FROM orders
WHERE status = 'Cancelled'
GROUP BY cancel_reason
ORDER BY cancelled_orders DESC;

-- Q10c. Cancel reasons by payment method (is "Payment failed" tied to a method?)
SELECT cancel_reason,
       COUNT(*) AS orders
FROM orders
WHERE status = 'Cancelled'
GROUP BY cancel_reason
ORDER BY orders DESC;


-- =====================================================================
-- BONUS CHALLENGES
-- =====================================================================

-- B1. Find the percentage of customers who have placed more than one order.
-- This query counts all customers who have ordered at least once
-- and identifies how many of them are repeat customers.

WITH per_customer AS (
    SELECT customer_id, COUNT(*) AS total_orders
    FROM orders
    GROUP BY customer_id
)
SELECT
    COUNT(*) AS total_customers,
    SUM(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END) AS repeat_customers,
    ROUND(
        100 * SUM(CASE WHEN total_orders > 1 THEN 1 ELSE 0 END) / COUNT(*),
        2
    ) AS repeat_rate_pct
FROM per_customer;


-- B2. Compare the average order value of customers who used a coupon
-- with those who placed orders without using a coupon.
-- Only delivered orders are considered.

SELECT
    CASE
        WHEN coupon_id IS NULL THEN 'No coupon'
        ELSE 'With coupon'
    END AS coupon_flag,
    COUNT(*) AS total_delivered_orders,
    ROUND(AVG(subtotal), 2) AS avg_subtotal,
    ROUND(AVG(discount_amount), 2) AS avg_discount,
    ROUND(AVG(total_amount), 2) AS avg_order_value
FROM orders
WHERE status = 'Delivered'
GROUP BY
    CASE
        WHEN coupon_id IS NULL THEN 'No coupon'
        ELSE 'With coupon'
    END;


-- B3. Find the highest-revenue restaurant in each city.
-- The RANK() function is used to rank restaurants based on their
-- total revenue within each city.
-- Only successfully delivered orders are included.

WITH rest_rev AS (
    SELECT
        r.city,
        r.restaurant_name,
        r.cuisine,
        COUNT(o.order_id) AS delivered_orders,
        SUM(o.total_amount) AS revenue,
        RANK() OVER (
            PARTITION BY r.city
            ORDER BY SUM(o.total_amount) DESC
        ) AS city_rank
    FROM restaurants r
    JOIN orders o
        ON o.restaurant_id = r.restaurant_id
    WHERE o.status = 'Delivered'
    GROUP BY
        r.city,
        r.restaurant_id,
        r.restaurant_name,
        r.cuisine
)
SELECT
    city,
    restaurant_name,
    cuisine,
    delivered_orders,
    revenue
FROM rest_rev
WHERE city_rank = 1
ORDER BY revenue DESC;


-- B4. Compare restaurant cuisines based on their revenue and customer ratings.
-- Revenue and review details are calculated separately to avoid
-- duplicate records when joining orders and reviews.
-- Both rankings help identify the best-performing cuisines.

WITH cuisine_rev AS (
    SELECT
        r.cuisine,
        COUNT(o.order_id) AS delivered_orders,
        SUM(o.total_amount) AS revenue,
        ROUND(AVG(o.total_amount), 2) AS avg_order_value
    FROM orders o
    JOIN restaurants r
        ON r.restaurant_id = o.restaurant_id
    WHERE o.status = 'Delivered'
    GROUP BY r.cuisine
),
cuisine_rating AS (
    SELECT
        r.cuisine,
        COUNT(rv.review_id) AS total_reviews,
        ROUND(AVG(rv.rating), 2) AS avg_review_rating
    FROM reviews rv
    JOIN restaurants r
        ON r.restaurant_id = rv.restaurant_id
    GROUP BY r.cuisine
)
SELECT
    RANK() OVER (ORDER BY cr.revenue DESC) AS revenue_rank,
    cr.cuisine,
    cr.delivered_orders,
    cr.revenue,
    cr.avg_order_value,
    rt.total_reviews,
    rt.avg_review_rating,
    RANK() OVER (
        ORDER BY rt.avg_review_rating DESC
    ) AS rating_rank
FROM cuisine_rev cr
LEFT JOIN cuisine_rating rt
    ON cr.cuisine = rt.cuisine
ORDER BY revenue_rank;


-- B5. Study whether delivery time has any relationship with customer ratings.


-- B5a. Calculate the average delivery time for each customer rating.
-- This helps understand whether longer delivery times are associated
-- with lower customer ratings.

SELECT
    rv.rating,
    COUNT(*) AS total_reviews,
    ROUND(
        AVG(TIMESTAMPDIFF(
            MINUTE,
            o.order_datetime,
            o.delivered_at
        )), 1
    ) AS avg_delivery_min
FROM reviews rv
JOIN orders o
    ON o.order_id = rv.order_id
GROUP BY rv.rating
ORDER BY rv.rating;


-- B5b. Group deliveries into different time ranges and compare
-- the average customer rating for each group.
-- Also calculate the percentage of customers who gave low ratings
-- (2 stars or below).

SELECT
    CASE
        WHEN TIMESTAMPDIFF(MINUTE, o.order_datetime, o.delivered_at) < 30
            THEN '1. Under 30 min'
        WHEN TIMESTAMPDIFF(MINUTE, o.order_datetime, o.delivered_at) < 45
            THEN '2. 30-44 min'
        WHEN TIMESTAMPDIFF(MINUTE, o.order_datetime, o.delivered_at) < 60
            THEN '3. 45-59 min'
        ELSE '4. 60+ min'
    END AS delivery_bucket,
    COUNT(*) AS total_reviews,
    ROUND(AVG(rv.rating), 2) AS avg_rating,
    ROUND(
        100 * SUM(CASE WHEN rv.rating <= 2 THEN 1 ELSE 0 END) / COUNT(*),
        1
    ) AS pct_low_ratings
FROM reviews rv
JOIN orders o
    ON o.order_id = rv.order_id
GROUP BY delivery_bucket
ORDER BY delivery_bucket;


-- B5c. Calculate the Pearson correlation between delivery time
-- and customer ratings.
-- This helps measure whether delivery time and ratings are related.

SELECT
    ROUND(
        (AVG(x * y) - AVG(x) * AVG(y))
        / (STDDEV_POP(x) * STDDEV_POP(y)),
        3
    ) AS corr_delivery_min_vs_rating
FROM (
    SELECT
        TIMESTAMPDIFF(
            MINUTE,
            o.order_datetime,
            o.delivered_at
        ) AS x,
        rv.rating AS y
    FROM reviews rv
    JOIN orders o
        ON o.order_id = rv.order_id
) t;


-- =====================================================================
-- Optimization notes (suggested indexes for these query patterns)
-- InnoDB already indexes PKs, UNIQUE keys and FK columns. These composite
-- indexes help the status-filtered aggregations used above:
-- =====================================================================
-- CREATE INDEX idx_orders_status_customer   ON orders (status, customer_id, total_amount);
-- CREATE INDEX idx_orders_status_restaurant ON orders (status, restaurant_id, total_amount);
-- CREATE INDEX idx_orders_datetime          ON orders (order_datetime);
