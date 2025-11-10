-- Insert sample departments


INSERT INTO departments (department_id, department_name) VALUES (10, 'Accounting');
INSERT INTO departments (department_id, department_name) VALUES (20, 'Sales');
INSERT INTO departments (department_id, department_name) VALUES (30, 'IT');


-- Insert sample employees

-- Includes one invalid (negative) salary entry to demonstrate GOTO-based error handling.

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1001, 'Alice', 'K', 10, 5000);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1002, 'Bob', 'L', 10, 4500);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1003, 'Carol', 'M', 20, 7000);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1004, 'David', 'N', 20, 6000);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1005, 'Eve', 'O', 20, 3000);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1006, 'Frank', 'P', 30, 9000);

INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1007, 'Grace', 'Q', 30, 8500);

-- Invalid data to trigger GOTO error handling
INSERT INTO employees (employee_id, first_name, last_name, department_id, salary)
VALUES (1008, 'Hank', 'R', 30, -100);

COMMIT;
