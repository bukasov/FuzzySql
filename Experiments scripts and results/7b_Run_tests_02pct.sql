-- Benchmark run for the ~2% scenario (Table 5 of the article).
-- PROPOSED reconstruction: the original run script for this scenario is not in the repository.
-- Volumes are taken from Table 5; please replace them with the ones actually used if they differ.
-- Prerequisite: compile 2_Create_procedure_for_prepare_test_02pct.sql, which (re)defines
-- prepare_test_environment with the 2% generator (4 attributes per entity).

TRUNCATE TABLE experiment_results;
TRUNCATE TABLE test_execution_log;

SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    TYPE t_volume_array IS TABLE OF NUMBER;
    v_main_volumes   t_volume_array := t_volume_array(10000, 50000, 100000, 500000, 1000000);
    v_pareto_volumes t_volume_array := t_volume_array(10000, 50000, 100000, 500000, 1000000, 2000000);
    v_current_volume NUMBER;
    v_run_note       VARCHAR2(50);
BEGIN
    log_msg('=== BENCHMARK (2% SCENARIO) STARTED ===');

    -- PART 1: COUNT, AVG, COMBINED SEARCH
    FOR i IN 1 .. v_main_volumes.COUNT LOOP
        v_current_volume := v_main_volumes(i);
        log_msg('>> Preparing database (2%): ' || v_current_volume || ' records...');
        prepare_test_environment(v_current_volume);

        -- 3 runs for each data point (first is warm-up, followed by two benchmark runs)
        FOR run_num IN 1 .. 3 LOOP
            IF run_num = 1 THEN v_run_note := 'Cold Cache - Run 1';
            ELSE v_run_note := 'Warm Cache - Run ' || run_num; END IF;
            test_fuzzy_count_perf(v_current_volume, v_run_note);
            test_fuzzy_avg_perf(v_current_volume, v_run_note);
            test_combined_search_perf(v_current_volume, v_run_note);
        END LOOP;
    END LOOP;

    -- PART 2: PARETO (few candidates remain, so larger volumes are feasible)
    FOR i IN 1 .. v_pareto_volumes.COUNT LOOP
        v_current_volume := v_pareto_volumes(i);
        log_msg('>> Preparing database (2%, Pareto): ' || v_current_volume || ' records...');
        prepare_test_environment(v_current_volume);
        FOR run_num IN 1 .. 3 LOOP
            IF run_num = 1 THEN v_run_note := 'Cold Cache - Run 1';
            ELSE v_run_note := 'Warm Cache - Run ' || run_num; END IF;
            test_pareto_search_perf(v_current_volume, v_run_note);
        END LOOP;
    END LOOP;

    log_msg('=== ALL TESTS (2% SCENARIO) COMPLETED ===');
EXCEPTION
    WHEN OTHERS THEN
        log_msg('!!! EXECUTION ERROR !!!');
        log_msg(SQLERRM);
        BEGIN
            EXECUTE IMMEDIATE 'ALTER INDEX tbl_cars_prod_year_idx REBUILD';
            EXECUTE IMMEDIATE 'ALTER INDEX tbl_cars_engine_cap_idx REBUILD';
        EXCEPTION WHEN OTHERS THEN NULL;
        END;
        ROLLBACK;
END;
/
