# Fixes to the benchmark scripts (experiments-scripts branch)

Found by running the benchmark queries side by side and comparing their results
(PostgreSQL 16 port, data generated with the repository generators; 80%: n = 10,000, 2%: n = 200,000).

| Query | Finding | Effect on the measured result | Fix |
|---|---|---|---|
| FUZZY_COUNT, FUZZY_AVG | EAV/C = FLAT_TABLE_INLINE exactly; FLAT_TABLE differs only in the 4th decimal (FP_TRAPEZOID returns NUMBER(6,5)) | none | none |
| COMBINED_SEARCH, FLAT_TABLE and FLAT_TABLE_IDX (FP_TRAPEZOID) | GROUP BY without HAVING COUNT(*) = 2 returns cars that satisfy only ONE criterion (OR instead of AND) | 80%: 8,000 rows instead of 7,724; 2%: 7,864 rows instead of 75 (105x more) | `HAVING COUNT(*) = 2` (script 5, sections 3 and 4) |
| COMBINED_SEARCH, EAV/C | `>= bnd_min` and no degree filter: cars with degree 0 (PROD_YEAR = 2010) are returned | 80%: 7,946 rows instead of 7,724 | `AND MIN(degree) > 0` in HAVING (script 5) |
| PARETO_SEARCH, EAV/C | threshold `> 0`, the flat variants use `>= 0.3` | same Pareto set (Proposition 4(c)), but 7,724 instead of 7,066 candidates, i.e. about 19% more pairs compared | `>= 0.3` (script 6) |
| bnd_min predicate | `>` instead of `>=` from (7) | none for NEW/HIGH (identical results) | `>=` (scripts 3, 4, 6) |

After the fixes, all variants return identical result sets (checked for both scenarios).

Files: patched scripts 3-6, `benchmark_fixes.patch` (unified diff), `7b_Run_tests_02pct.sql`
(proposed run script for the 2% scenario - original not in the repository),
`oracle_equivalence.sql` (Oracle version of the check), `pg_equiv.sql` + `pg_views.sql` (PostgreSQL version that produced the numbers above).

Tables 4 and 5 rows for COMBINED_SEARCH and PARETO_SEARCH should be re-measured with the fixed scripts.
