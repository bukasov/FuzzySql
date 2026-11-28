-- Equivalence check of the benchmark queries (repository scripts 3-6): EAV/C vs FLAT_TABLE (FP_TRAPEZOID) vs FLAT_TABLE_INLINE
BEGIN
  FOR t IN (SELECT table_name FROM user_tables WHERE table_name IN
            ('TBL_CARS','TBL_POSSIBILITY','MF','LVV','VALUE','ENTITY','ATTRIBUTE','CLASS')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE "' || t.table_name || '" CASCADE CONSTRAINTS PURGE';
  END LOOP;
  FOR o IN (SELECT object_name, object_type FROM user_objects
            WHERE object_name IN ('FP_TRAPEZOID','GEN_DATA','SYNC_CAR_VALUES','V_COMB_EAV','V_COMB_FN','V_COMB_INL',
                                  'V_DEG_EAV','V_PAR_EAV','V_PAR_EAV03','V_PAR_FN','V_PAR_INL','V_CHECKS')
              AND object_type IN ('PROCEDURE','FUNCTION','VIEW')) LOOP
    EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' "' || o.object_name || '"';
  END LOOP;
END;
/
CREATE TABLE class (class_id NUMBER PRIMARY KEY, class_name VARCHAR2(50));
CREATE TABLE attribute (attribute_id NUMBER PRIMARY KEY, class_id NUMBER, attribute_name VARCHAR2(50), attribute_type VARCHAR2(10));
CREATE TABLE entity (entity_id NUMBER PRIMARY KEY, class_id NUMBER, entity_name VARCHAR2(50));
CREATE TABLE value (value_id NUMBER PRIMARY KEY, entity_id NUMBER, attribute_id NUMBER, text_value VARCHAR2(100), number_value NUMBER);
CREATE TABLE lvv (lvv_id NUMBER PRIMARY KEY, attribute_id NUMBER, lvv VARCHAR2(30), bnd_min NUMBER, bnd_max NUMBER);
CREATE TABLE mf (mf_id NUMBER PRIMARY KEY, lvv_id NUMBER, x1 NUMBER, y1 NUMBER, x2 NUMBER, y2 NUMBER);
CREATE TABLE tbl_cars (id_sam NUMBER PRIMARY KEY, model VARCHAR2(50), type VARCHAR2(30),
  prod_year NUMBER(4), engine_capacity NUMBER(3,1), price NUMBER(10,2));
CREATE TABLE tbl_possibility (column_name VARCHAR2(50), linguistic_variable_value VARCHAR2(50),
  a NUMBER(6,2), b NUMBER(6,2), c NUMBER(6,2), d NUMBER(6,2));
CREATE INDEX value_attr_num_idx ON value (attribute_id, number_value);
CREATE INDEX value_entity_idx ON value (entity_id);

CREATE OR REPLACE FUNCTION FP_TRAPEZOID(x IN NUMBER, a IN NUMBER, b IN NUMBER, c IN NUMBER, d IN NUMBER)
RETURN NUMBER IS y number(6,5);
BEGIN
IF (x <= a) THEN y:= 0.0;
ELSIF (x > a AND x <= b) THEN y:= (x - a)/(b - a);
ELSIF (x > b AND x <= c) THEN y:= 1.0;
ELSIF (x > c AND x <= d) THEN y:= (d - x)/(d - c);
ELSE y:= 0.0;
END IF;
RETURN y;
END FP_TRAPEZOID;
/
INSERT INTO tbl_possibility VALUES ('prod_year','NEW',2010,2015,2050,2050);
INSERT INTO tbl_possibility VALUES ('prod_year','AVERAGE',1995,2000,2010,2015);
INSERT INTO tbl_possibility VALUES ('prod_year','OLD',0,0,1995,2000);
INSERT INTO tbl_possibility VALUES ('engine_capacity','SMALL',0,0.33,0.66,1);
INSERT INTO tbl_possibility VALUES ('engine_capacity','MIDDLE',0,1,1.6,2.5);
INSERT INTO tbl_possibility VALUES ('engine_capacity','HIGH',1.6,2.5,5,8);
INSERT INTO class VALUES (1,'CAR');
INSERT INTO attribute VALUES (1,1,'TYPE','TEXT');
INSERT INTO attribute VALUES (2,1,'PROD_YEAR','NUMBER');
INSERT INTO attribute VALUES (3,1,'ENGINE_CAPACITY','NUMBER');
INSERT INTO attribute VALUES (4,1,'PRICE','NUMBER');
INSERT INTO attribute VALUES (5,1,'MILEAGE','NUMBER');
INSERT INTO attribute VALUES (6,1,'POWER','NUMBER');
INSERT INTO attribute VALUES (7,1,'DOORS','NUMBER');
INSERT INTO attribute VALUES (8,1,'FUEL_CONSUMPTION','NUMBER');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (1,2,'NEW');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (2,2,'AVERAGE');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (3,2,'OLD');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (4,3,'SMALL');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (5,3,'MIDDLE');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (6,3,'HIGH');
INSERT INTO mf VALUES (1,1,2010,0,2015,1);
INSERT INTO mf VALUES (2,1,2015,1,2050,1);
INSERT INTO mf VALUES (3,2,1995,0,2000,1);
INSERT INTO mf VALUES (4,2,2000,1,2010,1);
INSERT INTO mf VALUES (5,2,2010,1,2015,0);
INSERT INTO mf VALUES (6,3,0,1,1995,1);
INSERT INTO mf VALUES (7,3,1995,1,2000,0);
INSERT INTO mf VALUES (8,4,0,0,0.33,1);
INSERT INTO mf VALUES (9,4,0.33,1,0.66,1);
INSERT INTO mf VALUES (10,4,0.66,1,1,0);
INSERT INTO mf VALUES (11,5,0,0,1,1);
INSERT INTO mf VALUES (12,5,1,1,1.6,1);
INSERT INTO mf VALUES (13,5,1.6,1,2.5,0);
INSERT INTO mf VALUES (14,6,1.6,0,2.5,1);
INSERT INTO mf VALUES (15,6,2.5,1,5,1);
INSERT INTO mf VALUES (16,6,5,1,8,0);
UPDATE lvv l SET bnd_min = (SELECT MIN(x1) FROM mf WHERE mf.lvv_id = l.lvv_id),
                 bnd_max = (SELECT MAX(x2) FROM mf WHERE mf.lvv_id = l.lvv_id);
COMMIT;

-- data generators copied from 2_Create_procedure_for_prepare_test.sql (80%) and ..._02pct.sql (2%)
CREATE OR REPLACE PROCEDURE gen_data(p_n IN NUMBER, p_scen IN VARCHAR2) IS
BEGIN
  EXECUTE IMMEDIATE 'TRUNCATE TABLE value';
  EXECUTE IMMEDIATE 'TRUNCATE TABLE entity';
  EXECUTE IMMEDIATE 'TRUNCATE TABLE tbl_cars';
  IF p_scen = '80' THEN
    INSERT INTO tbl_cars (id_sam, model, type, prod_year, engine_capacity, price)
    SELECT LEVEL, 'CAR_' || LEVEL,
      CASE MOD(LEVEL, 4) WHEN 0 THEN 'SEDAN' WHEN 1 THEN 'COUPE' WHEN 2 THEN 'CABRIO' ELSE 'COMBI' END,
      CASE WHEN MOD(LEVEL, 10) < 6 THEN ROUND(2013 + DBMS_RANDOM.NORMAL * 1.5)
           WHEN MOD(LEVEL, 10) < 8 THEN ROUND(2017 + DBMS_RANDOM.VALUE(0, 5))
           ELSE ROUND(1995 + DBMS_RANDOM.VALUE(0, 12)) END,
      CASE WHEN MOD(LEVEL, 10) < 6 THEN ROUND(2.1 + DBMS_RANDOM.VALUE(0, 1.2), 1)
           WHEN MOD(LEVEL, 10) < 8 THEN ROUND(3.5 + DBMS_RANDOM.VALUE(0, 2.5), 1)
           ELSE ROUND(1.0 + DBMS_RANDOM.VALUE(0, 0.6), 1) END,
      ROUND(DBMS_RANDOM.VALUE(2000, 80000), -2)
    FROM dual CONNECT BY LEVEL <= p_n;
  ELSE
    INSERT INTO tbl_cars (id_sam, model, type, prod_year, engine_capacity, price)
    SELECT LEVEL, 'CAR_' || LEVEL,
      CASE MOD(LEVEL, 4) WHEN 0 THEN 'SEDAN' WHEN 1 THEN 'COUPE' WHEN 2 THEN 'CABRIO' ELSE 'COMBI' END,
      CASE WHEN DBMS_RANDOM.VALUE(0, 1) < 0.02 THEN TRUNC(DBMS_RANDOM.VALUE(2012, 2022))
           ELSE TRUNC(DBMS_RANDOM.VALUE(1990, 2009)) END,
      CASE WHEN DBMS_RANDOM.VALUE(0, 1) < 0.02 THEN ROUND(DBMS_RANDOM.VALUE(2.0, 5.0), 1)
           ELSE ROUND(DBMS_RANDOM.VALUE(1.0, 1.5), 1) END,
      ROUND(DBMS_RANDOM.VALUE(2000, 80000), -2)
    FROM dual CONNECT BY LEVEL <= p_n;
  END IF;
  INSERT INTO entity SELECT id_sam, 1, model FROM tbl_cars;
  INSERT INTO value
  SELECT (id_sam - 1) * 8 + 1, id_sam, 1, type, NULL FROM tbl_cars UNION ALL
  SELECT (id_sam - 1) * 8 + 2, id_sam, 2, NULL, prod_year FROM tbl_cars UNION ALL
  SELECT (id_sam - 1) * 8 + 3, id_sam, 3, NULL, engine_capacity FROM tbl_cars UNION ALL
  SELECT (id_sam - 1) * 8 + 4, id_sam, 4, NULL, price FROM tbl_cars;
  COMMIT;
  DBMS_STATS.GATHER_SCHEMA_STATS(ownname => USER);
END;
/

-- COMBINED_SEARCH exactly as measured (script 5), result columns reduced to (model, degree)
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
WITH raw AS (
  SELECT c.id_sam, c.model,
    CASE WHEN c.prod_year <= 2010 THEN 0.0 WHEN c.prod_year <= 2015 THEN (c.prod_year - 2010) / 5 ELSE 1.0 END AS d1,
    CASE WHEN c.engine_capacity <= 1.6 THEN 0.0 WHEN c.engine_capacity <= 2.5 THEN (c.engine_capacity - 1.6) / 0.9
         WHEN c.engine_capacity <= 5 THEN 1.0 WHEN c.engine_capacity <= 8 THEN (8 - c.engine_capacity) / 3 ELSE 0.0 END AS d2
  FROM tbl_cars c
  WHERE c.prod_year > 2010 AND c.prod_year < 2050 AND c.engine_capacity > 1.6 AND c.engine_capacity < 8),
cars AS (SELECT * FROM raw WHERE d1 >= 0.3 AND d2 >= 0.3)
SELECT e1.model FROM cars e1 LEFT JOIN cars e2
  ON e2.d1 >= e1.d1 AND e2.d2 >= e1.d2 AND (e2.d1 > e1.d1 OR e2.d2 > e1.d2)
WHERE e2.id_sam IS NULL;

CREATE OR REPLACE VIEW v_checks AS
SELECT 'C1 FUZZY_COUNT HIGH: eav(>bnd) | eav(>=bnd) | flat_fn | flat_inline' AS chk,
  TO_CHAR((SELECT ROUND(SUM(y1 + (number_value - x1) * (y2 - y1) / (x2 - x1)), 4)
           FROM lvv JOIN value USING (attribute_id) JOIN mf USING (lvv_id)
           WHERE attribute_id = 3 AND lvv = 'HIGH' AND number_value > lvv.bnd_min AND number_value < lvv.bnd_max
             AND number_value >= mf.x1 AND number_value < mf.x2)) AS r1,
  TO_CHAR((SELECT ROUND(SUM(y1 + (number_value - x1) * (y2 - y1) / (x2 - x1)), 4)
           FROM lvv JOIN value USING (attribute_id) JOIN mf USING (lvv_id)
           WHERE attribute_id = 3 AND lvv = 'HIGH' AND number_value >= lvv.bnd_min AND number_value < lvv.bnd_max
             AND number_value >= mf.x1 AND number_value < mf.x2)) AS r2,
  TO_CHAR((SELECT ROUND(SUM(FP_TRAPEZOID(c.engine_capacity, p.a, p.b, p.c, p.d)), 4)
           FROM tbl_cars c, tbl_possibility p
           WHERE p.column_name = 'engine_capacity' AND p.linguistic_variable_value = 'HIGH'
             AND c.engine_capacity > p.a AND c.engine_capacity < p.d)) AS r3,
  TO_CHAR((SELECT ROUND(SUM(CASE WHEN c.engine_capacity <= p.a THEN 0.0
                    WHEN c.engine_capacity <= p.b THEN (c.engine_capacity - p.a) / (p.b - p.a)
                    WHEN c.engine_capacity <= p.c THEN 1.0
                    WHEN c.engine_capacity <= p.d THEN (p.d - c.engine_capacity) / (p.d - p.c) ELSE 0.0 END), 4)
           FROM tbl_cars c, tbl_possibility p
           WHERE p.column_name = 'engine_capacity' AND p.linguistic_variable_value = 'HIGH'
             AND c.engine_capacity > p.a AND c.engine_capacity < p.d)) AS r4
FROM dual
UNION ALL
SELECT 'C2 FUZZY_AVG price NEW: eav | - | flat_fn | flat_inline',
  TO_CHAR((SELECT ROUND(SUM(w.weight * pr.val) / SUM(w.weight), 4)
           FROM (SELECT entity_id, y1 + (number_value - x1) * (y2 - y1) / (x2 - x1) AS weight
                 FROM lvv JOIN value USING (attribute_id) JOIN mf USING (lvv_id)
                 WHERE attribute_id = 2 AND lvv = 'NEW' AND number_value > lvv.bnd_min AND number_value < lvv.bnd_max
                   AND number_value >= mf.x1 AND number_value < mf.x2) w
           JOIN (SELECT entity_id, number_value AS val FROM value WHERE attribute_id = 4) pr
             ON pr.entity_id = w.entity_id)),
  NULL,
  TO_CHAR((SELECT ROUND(SUM(FP_TRAPEZOID(c.prod_year, p.a, p.b, p.c, p.d) * c.price) /
                        SUM(FP_TRAPEZOID(c.prod_year, p.a, p.b, p.c, p.d)), 4)
           FROM tbl_cars c, tbl_possibility p
           WHERE p.column_name = 'prod_year' AND p.linguistic_variable_value = 'NEW'
             AND c.prod_year > p.a AND c.prod_year < p.d)),
  TO_CHAR((SELECT ROUND(SUM(wt * price) / SUM(wt), 4) FROM (
             SELECT c.price, CASE WHEN c.prod_year <= p.a THEN 0.0
                    WHEN c.prod_year <= p.b THEN (c.prod_year - p.a) / (p.b - p.a)
                    WHEN c.prod_year <= p.c THEN 1.0
                    WHEN c.prod_year <= p.d THEN (p.d - c.prod_year) / (p.d - p.c) ELSE 0.0 END AS wt
             FROM tbl_cars c JOIN tbl_possibility p ON p.column_name = 'prod_year'
             WHERE p.linguistic_variable_value = 'NEW' AND c.prod_year > p.a AND c.prod_year < p.d)))
FROM dual
UNION ALL
SELECT 'C3 COMBINED rows: eav | - | flat_fn | flat_inline',
  TO_CHAR((SELECT COUNT(*) FROM v_comb_eav)), NULL,
  TO_CHAR((SELECT COUNT(*) FROM v_comb_fn)), TO_CHAR((SELECT COUNT(*) FROM v_comb_inl))
FROM dual
UNION ALL
SELECT 'C3 COMBINED set diff (model, degree 4dp): eav-inl | inl-eav | fn-inl (models) | inl-fn (models)',
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model, ROUND(deg, 4) FROM v_comb_eav MINUS SELECT model, ROUND(deg, 4) FROM v_comb_inl))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model, ROUND(deg, 4) FROM v_comb_inl MINUS SELECT model, ROUND(deg, 4) FROM v_comb_eav))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_comb_fn MINUS SELECT model FROM v_comb_inl))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_comb_inl MINUS SELECT model FROM v_comb_fn)))
FROM dual
UNION ALL
SELECT 'C3 flat_fn rows satisfying only ONE criterion (prod_year<=2010 or engine<=1.6)', NULL, NULL,
  TO_CHAR((SELECT COUNT(*) FROM v_comb_fn f JOIN tbl_cars c ON c.model = f.model
           WHERE c.prod_year <= 2010 OR c.engine_capacity <= 1.6)), NULL
FROM dual
UNION ALL
SELECT 'C4 PARETO rows: eav(>0, as measured) | eav(>=0.3) | flat_fn(>=0.3) | flat_inline(>=0.3)',
  TO_CHAR((SELECT COUNT(*) FROM v_par_eav)), TO_CHAR((SELECT COUNT(*) FROM v_par_eav03)),
  TO_CHAR((SELECT COUNT(*) FROM v_par_fn)), TO_CHAR((SELECT COUNT(*) FROM v_par_inl))
FROM dual
UNION ALL
SELECT 'C4 PARETO set diff: eav-inl | inl-eav | eav03-inl | inl-eav03',
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_par_eav MINUS SELECT model FROM v_par_inl))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_par_inl MINUS SELECT model FROM v_par_eav))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_par_eav03 MINUS SELECT model FROM v_par_inl))),
  TO_CHAR((SELECT COUNT(*) FROM (SELECT model FROM v_par_inl MINUS SELECT model FROM v_par_eav03)))
FROM dual
UNION ALL
SELECT 'C4 PARETO candidates compared: eav(>0) | eav(>=0.3) | - | -',
  TO_CHAR((SELECT COUNT(*) FROM v_deg_eav WHERE d1 > 0 AND d2 > 0)),
  TO_CHAR((SELECT COUNT(*) FROM v_deg_eav WHERE d1 >= 0.3 AND d2 >= 0.3)), NULL, NULL
FROM dual
UNION ALL
SELECT 'C5 entities | single-criterion NEW>0 | HIGH>0 | both>0',
  TO_CHAR((SELECT COUNT(*) FROM tbl_cars)),
  TO_CHAR((SELECT COUNT(*) FROM tbl_cars WHERE prod_year > 2010)),
  TO_CHAR((SELECT COUNT(*) FROM tbl_cars WHERE engine_capacity > 1.6 AND engine_capacity < 8)),
  TO_CHAR((SELECT COUNT(*) FROM tbl_cars WHERE prod_year > 2010 AND engine_capacity > 1.6 AND engine_capacity < 8))
FROM dual;

EXEC gen_data(5000, '80');
SELECT '80% n=5000' AS scenario, chk, r1, r2, r3, r4 FROM v_checks;
EXEC gen_data(50000, '02');
SELECT '2% n=50000' AS scenario, chk, r1, r2, r3, r4 FROM v_checks;
