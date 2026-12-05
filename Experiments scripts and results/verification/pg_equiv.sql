DROP SCHEMA IF EXISTS q CASCADE; CREATE SCHEMA q; SET search_path=q;
CREATE TABLE class (class_id int PRIMARY KEY, class_name text);
CREATE TABLE attribute (attribute_id int PRIMARY KEY, class_id int, attribute_name text, attribute_type text);
CREATE TABLE entity (entity_id int PRIMARY KEY, class_id int, entity_name text);
CREATE TABLE value (value_id int PRIMARY KEY, entity_id int, attribute_id int, text_value text, number_value numeric);
CREATE TABLE lvv (lvv_id int PRIMARY KEY, attribute_id int, lvv text, bnd_min numeric, bnd_max numeric);
CREATE TABLE mf (mf_id int PRIMARY KEY, lvv_id int, x1 numeric, y1 numeric, x2 numeric, y2 numeric);
CREATE TABLE tbl_cars (id_sam int PRIMARY KEY, model text, type text, prod_year numeric(4), engine_capacity numeric(3,1), price numeric(10,2));
CREATE TABLE tbl_possibility (column_name text, linguistic_variable_value text, a numeric(6,2), b numeric(6,2), c numeric(6,2), d numeric(6,2));
CREATE FUNCTION fp_trapezoid(x numeric, a numeric, b numeric, c numeric, d numeric) RETURNS numeric LANGUAGE sql IMMUTABLE AS $$
 SELECT round(CASE WHEN x <= a THEN 0.0 WHEN x <= b THEN (x-a)/(b-a) WHEN x <= c THEN 1.0 WHEN x <= d THEN (d-x)/(d-c) ELSE 0.0 END, 5) $$;
INSERT INTO tbl_possibility VALUES ('prod_year','NEW',2010,2015,2050,2050),('prod_year','AVERAGE',1995,2000,2010,2015),('prod_year','OLD',0,0,1995,2000),
 ('engine_capacity','SMALL',0,0.33,0.66,1),('engine_capacity','MIDDLE',0,1,1.6,2.5),('engine_capacity','HIGH',1.6,2.5,5,8);
INSERT INTO class VALUES (1,'CAR');
INSERT INTO attribute VALUES (1,1,'TYPE','TEXT'),(2,1,'PROD_YEAR','NUMBER'),(3,1,'ENGINE_CAPACITY','NUMBER'),(4,1,'PRICE','NUMBER');
INSERT INTO lvv (lvv_id, attribute_id, lvv) VALUES (1,2,'NEW'),(2,2,'AVERAGE'),(3,2,'OLD'),(4,3,'SMALL'),(5,3,'MIDDLE'),(6,3,'HIGH');
INSERT INTO mf VALUES (1,1,2010,0,2015,1),(2,1,2015,1,2050,1),(3,2,1995,0,2000,1),(4,2,2000,1,2010,1),(5,2,2010,1,2015,0),
 (6,3,0,1,1995,1),(7,3,1995,1,2000,0),(8,4,0,0,0.33,1),(9,4,0.33,1,0.66,1),(10,4,0.66,1,1,0),(11,5,0,0,1,1),(12,5,1,1,1.6,1),(13,5,1.6,1,2.5,0),
 (14,6,1.6,0,2.5,1),(15,6,2.5,1,5,1),(16,6,5,1,8,0);
UPDATE lvv l SET bnd_min=(SELECT min(x1) FROM mf WHERE mf.lvv_id=l.lvv_id), bnd_max=(SELECT max(x2) FROM mf WHERE mf.lvv_id=l.lvv_id);
CREATE FUNCTION rnorm() RETURNS float8 LANGUAGE sql VOLATILE AS $$ SELECT sqrt(-2*ln(1-random()))*cos(2*pi()*random()) $$;
CREATE PROCEDURE gen_data(p_n int, p_scen text) LANGUAGE plpgsql AS $$
BEGIN
  TRUNCATE value, entity, tbl_cars;
  IF p_scen='80' THEN
    INSERT INTO tbl_cars SELECT i, 'CAR_'||i, (ARRAY['SEDAN','COUPE','CABRIO','COMBI'])[i%4+1],
      CASE WHEN i%10<6 THEN round(2013+rnorm()*1.5) WHEN i%10<8 THEN round(2017+random()*5) ELSE round(1995+random()*12) END,
      CASE WHEN i%10<6 THEN round((2.1+random()*1.2)::numeric,1) WHEN i%10<8 THEN round((3.5+random()*2.5)::numeric,1) ELSE round((1.0+random()*0.6)::numeric,1) END,
      round((2000+random()*78000)::numeric,-2) FROM generate_series(1,p_n) i;
  ELSE
    INSERT INTO tbl_cars SELECT i, 'CAR_'||i, (ARRAY['SEDAN','COUPE','CABRIO','COMBI'])[i%4+1],
      CASE WHEN random()<0.02 THEN trunc(2012+random()*10) ELSE trunc(1990+random()*19) END,
      CASE WHEN random()<0.02 THEN round((2.0+random()*3.0)::numeric,1) ELSE round((1.0+random()*0.5)::numeric,1) END,
      round((2000+random()*78000)::numeric,-2) FROM generate_series(1,p_n) i;
  END IF;
  INSERT INTO entity SELECT id_sam,1,model FROM tbl_cars;
  INSERT INTO value SELECT (id_sam-1)*8+1,id_sam,1,type,NULL FROM tbl_cars UNION ALL SELECT (id_sam-1)*8+2,id_sam,2,NULL,prod_year FROM tbl_cars
    UNION ALL SELECT (id_sam-1)*8+3,id_sam,3,NULL,engine_capacity FROM tbl_cars UNION ALL SELECT (id_sam-1)*8+4,id_sam,4,NULL,price FROM tbl_cars;
END $$;
\i pg_views.sql
CREATE VIEW v_summary AS
SELECT 'C1 COUNT HIGH eav(>) eav(>=) fn inline' chk,
 (SELECT round(sum(y1+(number_value-x1)*(y2-y1)/(x2-x1)),4) FROM lvv JOIN value USING(attribute_id) JOIN mf USING(lvv_id) WHERE attribute_id=3 AND lvv='HIGH' AND number_value>lvv.bnd_min AND number_value<lvv.bnd_max AND number_value>=mf.x1 AND number_value<mf.x2)::text r1,
 (SELECT round(sum(y1+(number_value-x1)*(y2-y1)/(x2-x1)),4) FROM lvv JOIN value USING(attribute_id) JOIN mf USING(lvv_id) WHERE attribute_id=3 AND lvv='HIGH' AND number_value>=lvv.bnd_min AND number_value<lvv.bnd_max AND number_value>=mf.x1 AND number_value<mf.x2)::text r2,
 (SELECT round(sum(fp_trapezoid(c.engine_capacity,p.a,p.b,p.c,p.d)),4) FROM tbl_cars c, tbl_possibility p WHERE p.column_name='engine_capacity' AND p.linguistic_variable_value='HIGH' AND c.engine_capacity>p.a AND c.engine_capacity<p.d)::text r3,
 (SELECT round(sum(CASE WHEN c.engine_capacity<=p.b THEN (c.engine_capacity-p.a)/(p.b-p.a) WHEN c.engine_capacity<=p.c THEN 1.0 ELSE (p.d-c.engine_capacity)/(p.d-p.c) END),4) FROM tbl_cars c, tbl_possibility p WHERE p.column_name='engine_capacity' AND p.linguistic_variable_value='HIGH' AND c.engine_capacity>p.a AND c.engine_capacity<p.d)::text r4
UNION ALL
SELECT 'C2 AVG price NEW eav - fn inline',
 (SELECT round(sum(w.weight*pr.val)/sum(w.weight),4) FROM (SELECT entity_id, y1+(number_value-x1)*(y2-y1)/(x2-x1) weight FROM lvv JOIN value USING(attribute_id) JOIN mf USING(lvv_id) WHERE attribute_id=2 AND lvv='NEW' AND number_value>lvv.bnd_min AND number_value<lvv.bnd_max AND number_value>=mf.x1 AND number_value<mf.x2) w JOIN (SELECT entity_id, number_value val FROM value WHERE attribute_id=4) pr ON pr.entity_id=w.entity_id)::text, NULL,
 (SELECT round(sum(fp_trapezoid(c.prod_year,p.a,p.b,p.c,p.d)*c.price)/sum(fp_trapezoid(c.prod_year,p.a,p.b,p.c,p.d)),4) FROM tbl_cars c, tbl_possibility p WHERE p.column_name='prod_year' AND p.linguistic_variable_value='NEW' AND c.prod_year>p.a AND c.prod_year<p.d)::text,
 (SELECT round(sum(wt*price)/sum(wt),4) FROM (SELECT c.price, CASE WHEN c.prod_year<=p.b THEN (c.prod_year-p.a)/(p.b-p.a) ELSE 1.0 END wt FROM tbl_cars c JOIN tbl_possibility p ON p.column_name='prod_year' WHERE p.linguistic_variable_value='NEW' AND c.prod_year>p.a AND c.prod_year<p.d) z)::text
UNION ALL
SELECT 'C3 COMBINED rows eav - fn inline', (SELECT count(*) FROM v_comb_eav)::text, NULL, (SELECT count(*) FROM v_comb_fn)::text, (SELECT count(*) FROM v_comb_inl)::text
UNION ALL
SELECT 'C3 diff eav-inl inl-eav fn-inl inl-fn',
 (SELECT count(*) FROM (SELECT model, round(deg,4) FROM v_comb_eav EXCEPT SELECT model, round(deg,4) FROM v_comb_inl) z)::text,
 (SELECT count(*) FROM (SELECT model, round(deg,4) FROM v_comb_inl EXCEPT SELECT model, round(deg,4) FROM v_comb_eav) z)::text,
 (SELECT count(*) FROM (SELECT model FROM v_comb_fn EXCEPT SELECT model FROM v_comb_inl) z)::text,
 (SELECT count(*) FROM (SELECT model FROM v_comb_inl EXCEPT SELECT model FROM v_comb_fn) z)::text
UNION ALL
SELECT 'C3 fn rows with only one criterion', NULL, NULL, (SELECT count(*) FROM v_comb_fn f JOIN tbl_cars c ON c.model=f.model WHERE c.prod_year<=2010 OR c.engine_capacity<=1.6)::text, NULL
UNION ALL
SELECT 'C4 PARETO rows eav(>0) eav(>=.3) fn inl', (SELECT count(*) FROM v_par_eav)::text, (SELECT count(*) FROM v_par_eav03)::text, (SELECT count(*) FROM v_par_fn)::text, (SELECT count(*) FROM v_par_inl)::text
UNION ALL
SELECT 'C4 diff eav-inl inl-eav eav03-inl inl-eav03',
 (SELECT count(*) FROM (SELECT model FROM v_par_eav EXCEPT SELECT model FROM v_par_inl) z)::text,
 (SELECT count(*) FROM (SELECT model FROM v_par_inl EXCEPT SELECT model FROM v_par_eav) z)::text,
 (SELECT count(*) FROM (SELECT model FROM v_par_eav03 EXCEPT SELECT model FROM v_par_inl) z)::text,
 (SELECT count(*) FROM (SELECT model FROM v_par_inl EXCEPT SELECT model FROM v_par_eav03) z)::text
UNION ALL
SELECT 'C4 candidates eav(>0) eav(>=.3)', (SELECT count(*) FROM v_deg_eav WHERE d1>0 AND d2>0)::text, (SELECT count(*) FROM v_deg_eav WHERE d1>=0.3 AND d2>=0.3)::text, NULL, NULL
UNION ALL
SELECT 'C5 n, NEW>0, HIGH>0, both', (SELECT count(*) FROM tbl_cars)::text, (SELECT count(*) FROM tbl_cars WHERE prod_year>2010)::text,
 (SELECT count(*) FROM tbl_cars WHERE engine_capacity>1.6 AND engine_capacity<8)::text, (SELECT count(*) FROM tbl_cars WHERE prod_year>2010 AND engine_capacity>1.6 AND engine_capacity<8)::text;
SELECT setseed(0.42);
CALL gen_data(10000,'80'); ANALYZE;
\echo '=== 80% scenario, n = 10000'
SELECT * FROM v_summary;
CALL gen_data(200000,'02'); ANALYZE;
\echo '=== 2% scenario, n = 200000'
SELECT * FROM v_summary;
