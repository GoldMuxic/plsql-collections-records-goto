SET SERVEROUTPUT ON SIZE 1000000

DECLARE
  -- 1) Types
  TYPE num_tab IS TABLE OF NUMBER; -- nested table for lists (dynamic)
  TYPE salary_varray IS VARRAY(3) OF NUMBER; -- top 3 salaries

  -- associative arrays (index-by) for department aggregates
  TYPE dept_count_map IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;
  TYPE dept_sum_map   IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE dept_min_map   IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE dept_max_map   IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

  -- record to hold department report (includes VARRAY)
  TYPE dept_report_rec IS RECORD (
    dept_id    NUMBER,
    dept_name  VARCHAR2(100),
    emp_count  PLS_INTEGER,
    total_sal  NUMBER,
    avg_sal    NUMBER,
    top3       salary_varray
  );

  -- cursor for employees
  CURSOR c_emp IS
    SELECT e.employee_id, e.first_name, e.last_name, e.department_id, e.salary, d.department_name
      FROM employees e
      LEFT JOIN departments d ON e.department_id = d.department_id
     ORDER BY e.department_id, e.salary DESC;

  -- maps
  v_count   dept_count_map;
  v_sum     dept_sum_map;
  v_min     dept_min_map;
  v_max     dept_max_map;

  -- nested table to collect bonus eligible employees per department stored in map-like parallel arrays
  TYPE empid_nested_map IS TABLE OF num_tab INDEX BY PLS_INTEGER;
  v_bonus_candidates empid_nested_map;

  -- local vars
  v_empid employees.employee_id%TYPE;
  v_fname employees.first_name%TYPE;
  v_lname employees.last_name%TYPE;
  v_dept  departments.department_id%TYPE;
  v_deptname departments.department_name%TYPE;
  v_salary employees.salary%TYPE;

  -- helper record used when printing per-dept
  v_report dept_report_rec;

  -- for building top3 temporary nested table
  TYPE salary_list IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  temp_salaries salary_list;

  -- GOTO label flag
  bad_data_found BOOLEAN := FALSE;

BEGIN
  -- initialize maps (not necessary but clearer)
  NULL;

  -- 2) Loop cursor to build aggregates and candidates
  OPEN c_emp;
  LOOP
    FETCH c_emp INTO v_empid, v_fname, v_lname, v_dept, v_salary, v_deptname;
    EXIT WHEN c_emp%NOTFOUND;

    -- GOTO-based error handling: if salary negative, jump to bad_data
    IF v_salary IS NULL OR v_salary < 0 THEN
      DBMS_OUTPUT.PUT_LINE('*** BAD DATA: employee ' || v_empid || ' has invalid salary: ' || NVL(TO_CHAR(v_salary),'NULL'));
      bad_data_found := TRUE;
      GOTO bad_data;
    END IF;

    -- initialize aggregates for department if not existing
    IF v_count.EXISTS(v_dept) = FALSE THEN
      v_count(v_dept) := 0;
      v_sum(v_dept) := 0;
      v_min(v_dept) := v_salary;
      v_max(v_dept) := v_salary;
      temp_salaries(v_dept) := NULL; -- will use as index for lists, not required
      v_bonus_candidates(v_dept) := num_tab();
    END IF;

    -- update aggregates
    v_count(v_dept) := v_count(v_dept) + 1;
    v_sum(v_dept)   := v_sum(v_dept) + v_salary;
    IF v_salary < v_min(v_dept) THEN v_min(v_dept) := v_salary; END IF;
    IF v_salary > v_max(v_dept) THEN v_max(v_dept) := v_salary; END IF;

    -- store salary in an ad-hoc nested storage by appending to v_bonus_candidates' temporary slot
    -- We'll store salaries later; for now we need employee ids for eligibility check which require avg later.
    -- Use a parallel nested table: we store employee IDs in v_bonus_candidates(v_dept)
    v_bonus_candidates(v_dept).EXTEND;
    v_bonus_candidates(v_dept)( v_bonus_candidates(v_dept).COUNT ) := v_empid;

    -- Also maintain a small array of top salaries - simpler approach: push into temp table per dept keyed by a unique index
    -- We'll just keep a simple associative array of lists by using DBMS_SQL or sorting later; but to keep example simple we'll rebuild top3 later by querying table.
  END LOOP;
  CLOSE c_emp;

  -- 3) Compute dept averages and present results.
  DBMS_OUTPUT.PUT_LINE('===== Department Salary Summary =====');
  FOR dept_idx IN (SELECT department_id, department_name FROM departments ORDER BY department_id) LOOP
    IF v_count.EXISTS(dept_idx.department_id) THEN
      v_report.dept_id   := dept_idx.department_id;
      v_report.dept_name := dept_idx.department_name;
      v_report.emp_count := v_count(dept_idx.department_id);
      v_report.total_sal := v_sum(dept_idx.department_id);
      v_report.avg_sal   := v_report.total_sal / v_report.emp_count;

      -- Build top3 salaries using a small SELECT (demonstrates mixing SQL + collections)
      DECLARE
        CURSOR c_top3 IS
          SELECT salary FROM employees
           WHERE department_id = v_report.dept_id
           ORDER BY salary DESC
           FETCH FIRST 3 ROWS ONLY;
        v_idx PLS_INTEGER := 0;
        v_tmp salary_varray := salary_varray(); -- initialize empty varray
      BEGIN
        FOR r IN c_top3 LOOP
          v_tmp.EXTEND;
          v_tmp(v_tmp.LAST) := r.salary;
        END LOOP;
        -- fill with NULLs if <3 so print logic doesn't fail (optional)
        WHILE v_tmp.COUNT < 3 LOOP
          v_tmp.EXTEND;
          v_tmp(v_tmp.LAST) := NULL;
        END LOOP;
        v_report.top3 := v_tmp;
      END;

      DBMS_OUTPUT.PUT_LINE('Department: ' || v_report.dept_id || ' - ' || v_report.dept_name);
      DBMS_OUTPUT.PUT_LINE('  Employees: ' || v_report.emp_count || '  Total: ' || v_report.total_sal
                           || '  Avg: ' || ROUND(v_report.avg_sal,2));
      DBMS_OUTPUT.PUT_LINE('  Top Salaries: ' ||
        NVL(TO_CHAR(v_report.top3(1)),'NULL') || ', ' ||
        NVL(TO_CHAR(v_report.top3(2)),'NULL') || ', ' ||
        NVL(TO_CHAR(v_report.top3(3)),'NULL') );

      -- 4) Identify and process bonus-eligible employees (salary < avg)
      DBMS_OUTPUT.PUT_LINE('  Bonus candidates (salary < avg):');
      DECLARE
        CURSOR c_candidates IS
          SELECT employee_id, first_name, last_name, salary
          FROM employees
          WHERE department_id = v_report.dept_id
            AND salary < v_report.avg_sal
          ORDER BY salary ASC;
        v_count_cand PLS_INTEGER := 0;
      BEGIN
        FOR cand IN c_candidates LOOP
          v_count_cand := v_count_cand + 1;
          -- compute 5% bonus and show new salary
          DECLARE
            v_bonus NUMBER := ROUND(cand.salary * 0.05, 2);
            v_new_salary NUMBER := cand.salary + v_bonus;
          BEGIN
            DBMS_OUTPUT.PUT_LINE('    ' || cand.employee_id || ' - ' || cand.first_name || ' ' || cand.last_name ||
                                 '  Salary: ' || cand.salary || '  Bonus: ' || v_bonus || '  New: ' || v_new_salary);
            -- In a real solution you might update a table or record; we print only.
          END;
        END LOOP;

        IF v_count_cand = 0 THEN
          DBMS_OUTPUT.PUT_LINE('    (none)');
        END IF;
      END;
      DBMS_OUTPUT.PUT_LINE('-------------------------------------------');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Department ' || dept_idx.department_id || ' has no employees loaded.');
    END IF;
  END LOOP;

  -- normal end
  DBMS_OUTPUT.PUT_LINE('Processing complete.');

  RETURN;

  <<bad_data>>
  -- Error handling path for bad data (GOTO jumped here)
  IF bad_data_found THEN
    DBMS_OUTPUT.PUT_LINE('ERROR HANDLER: Detected bad salary data; halting processing. Please fix data and rerun.');
  END IF;

EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('UNEXPECTED ERROR: ' || SQLERRM);
    IF c_emp%ISOPEN THEN CLOSE c_emp; END IF;
END;
/
