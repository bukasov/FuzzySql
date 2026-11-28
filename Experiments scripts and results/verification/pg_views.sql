CREATE OR REPLACE VIEW v_comb_eav AS
SELECT e.entity_name AS model,
       MIN(mf.y1 + (v.number_value - mf.x1) * (mf.y2 - mf.y1) / (mf.x2 - mf.x1)) AS deg
FROM lvv l JOIN value v ON l.attribute_id = v.attribute_id
JOIN entity e ON v.entity_id = e.entity_id
JOIN mf ON l.lvv_id = mf.lvv_id
WHERE ((l.attribute_id = 2 AND l.lvv = 'NEW') OR (l.attribute_id = 3 AND l.lvv = 'HIGH'))
  AND v.number_value >= l.bnd_min AND v.number_value < l.bnd_max
  AND v.number_value >= mf.x1 AND v.number_value < mf.x2
GROUP BY e.entity_id, e.entity_name
HAVING COUNT(*) = 2;

CREATE OR REPLACE VIEW v_comb_fn AS
SELECT model, fuzzy_degree AS deg FROM (
  SELECT c.model, c.type, c.prod_year, c.engine_capacity,
    MIN(CASE p.column_name
        WHEN 'prod_year' THEN FP_TRAPEZOID(c.prod_year, p.a, p.b, p.c, p.d)
        WHEN 'engine_capacity' THEN FP_TRAPEZOID(c.engine_capacity, p.a, p.b, p.c, p.d) END) AS fuzzy_degree
  FROM tbl_cars c, tbl_possibility p
  WHERE (p.linguistic_variable_value = 'NEW' OR p.linguistic_variable_value = 'HIGH')
    AND ((p.column_name = 'prod_year' AND c.prod_year > p.a AND c.prod_year < p.d)
      OR (p.column_name = 'engine_capacity' AND c.engine_capacity > p.a AND c.engine_capacity < p.d))
  GROUP BY c.model, c.type, c.prod_year, c.engine_capacity)
WHERE fuzzy_degree > 0;

CREATE OR REPLACE VIEW v_comb_inl AS
SELECT c.model,
  LEAST(CASE WHEN c.prod_year <= p1.a THEN 0.0
             WHEN c.prod_year > p1.a AND c.prod_year <= p1.b THEN (c.prod_year - p1.a) / (p1.b - p1.a)
             WHEN c.prod_year > p1.b AND c.prod_year <= p1.c THEN 1.0
             WHEN c.prod_year > p1.c AND c.prod_year <= p1.d THEN (p1.d - c.prod_year) / (p1.d - p1.c)
             ELSE 0.0 END,
        CASE WHEN c.engine_capacity <= p2.a THEN 0.0
             WHEN c.engine_capacity > p2.a AND c.engine_capacity <= p2.b THEN (c.engine_capacity - p2.a) / (p2.b - p2.a)
             WHEN c.engine_capacity > p2.b AND c.engine_capacity <= p2.c THEN 1.0
             WHEN c.engine_capacity > p2.c AND c.engine_capacity <= p2.d THEN (p2.d - c.engine_capacity) / (p2.d - p2.c)
             ELSE 0.0 END) AS deg
FROM tbl_cars c CROSS JOIN tbl_possibility p1 CROSS JOIN tbl_possibility p2
WHERE p1.column_name = 'prod_year' AND p1.linguistic_variable_value = 'NEW'
  AND p2.column_name = 'engine_capacity' AND p2.linguistic_variable_value = 'HIGH'
  AND c.prod_year > p1.a AND c.prod_year < p1.d
  AND c.engine_capacity > p2.a AND c.engine_capacity < p2.d;

-- PARETO_SEARCH exactly as measured (script 6): EAV threshold > 0, flat threshold >= 0.3
CREATE OR REPLACE VIEW v_deg_eav AS
SELECT c1.entity_id, c1.entity_name, c1.degree AS d1, c2.degree AS d2
FROM (SELECT entity_id, entity.entity_name, y1 + (number_value - x1) * (y2 - y1) / (x2 - x1) AS degree
      FROM lvv JOIN value USING (attribute_id) JOIN entity USING (entity_id) JOIN mf USING (lvv_id)
      WHERE attribute_id = 2 AND lvv = 'NEW'
        AND number_value > lvv.bnd_min AND number_value < lvv.bnd_max
        AND number_value >= mf.x1 AND number_value < mf.x2) c1
JOIN (SELECT entity_id, y1 + (number_value - x1) * (y2 - y1) / (x2 - x1) AS degree
      FROM lvv JOIN value USING (attribute_id) JOIN mf USING (lvv_id)
      WHERE attribute_id = 3 AND lvv = 'HIGH'
        AND number_value > lvv.bnd_min AND number_value < lvv.bnd_max
        AND number_value >= mf.x1 AND number_value < mf.x2) c2
ON c1.entity_id = c2.entity_id;

CREATE OR REPLACE VIEW v_par_eav AS
WITH en AS (SELECT * FROM v_deg_eav WHERE d1 > 0 AND d2 > 0)
SELECT e1.entity_name AS model FROM en e1 LEFT JOIN en e2
  ON e2.d1 >= e1.d1 AND e2.d2 >= e1.d2 AND (e2.d1 > e1.d1 OR e2.d2 > e1.d2)
WHERE e2.entity_id IS NULL;

CREATE OR REPLACE VIEW v_par_eav03 AS
WITH en AS (SELECT * FROM v_deg_eav WHERE d1 >= 0.3 AND d2 >= 0.3)
SELECT e1.entity_name AS model FROM en e1 LEFT JOIN en e2
  ON e2.d1 >= e1.d1 AND e2.d2 >= e1.d2 AND (e2.d1 > e1.d1 OR e2.d2 > e1.d2)
WHERE e2.entity_id IS NULL;

CREATE OR REPLACE VIEW v_par_fn AS
WITH cd AS (
  SELECT c.id_sam, c.model,
         FP_TRAPEZOID(c.prod_year, 2010, 2015, 2050, 2050) AS d1,
         FP_TRAPEZOID(c.engine_capacity, 1.6, 2.5, 5, 8) AS d2
  FROM tbl_cars c
  WHERE FP_TRAPEZOID(c.prod_year, 2010, 2015, 2050, 2050) >= 0.3
    AND FP_TRAPEZOID(c.engine_capacity, 1.6, 2.5, 5, 8) >= 0.3
    AND c.prod_year > 2010 AND c.prod_year < 2050
    AND c.engine_capacity > 1.6 AND c.engine_capacity < 8)
SELECT e1.model FROM cd e1 LEFT JOIN cd e2
  ON e2.d1 >= e1.d1 AND e2.d2 >= e1.d2 AND (e2.d1 > e1.d1 OR e2.d2 > e1.d2)
WHERE e2.id_sam IS NULL;

CREATE OR REPLACE VIEW v_par_inl AS
WITH rd AS (
  SELECT c.id_sam, c.model,
    CASE WHEN c.prod_year <= 2010 THEN 0.0 WHEN c.prod_year <= 2015 THEN (c.prod_year - 2010) / 5 ELSE 1.0 END AS d1,
    CASE WHEN c.engine_capacity <= 1.6 THEN 0.0 WHEN c.engine_capacity <= 2.5 THEN (c.engine_capacity - 1.6) / 0.9
         WHEN c.engine_capacity <= 5 THEN 1.0 WHEN c.engine_capacity <= 8 THEN (8 - c.engine_capacity) / 3 ELSE 0.0 END AS d2
  FROM tbl_cars c
  WHERE c.prod_year > 2010 AND c.prod_year < 2050 AND c.engine_capacity > 1.6 AND c.engine_capacity < 8),
cars AS (SELECT * FROM rd WHERE d1 >= 0.3 AND d2 >= 0.3)
SELECT e1.model FROM cars e1 LEFT JOIN cars e2
  ON e2.d1 >= e1.d1 AND e2.d2 >= e1.d2 AND (e2.d1 > e1.d1 OR e2.d2 > e1.d2)
WHERE e2.id_sam IS NULL;

