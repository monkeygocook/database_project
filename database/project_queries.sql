-- =====================================================
-- PROJECT ARCHIVE
-- SQL Queries for HTML[B]
-- Database: project_archive
-- MySQL 8.0+
--
-- อ้างอิงคำสั่ง SQL จาก app.py
-- ใช้สำหรับค้นหา กรอง และแสดงรายละเอียดโครงงาน
--
-- หมายเหตุ:
-- 1. ใช้ %s เป็น parameter placeholder ของ mysql.connector
-- 2. ค่าที่ส่งเข้า LIKE ต้องผ่านฟังก์ชัน like() ใน app.py
-- 3. แต่ละ WITH base AS (...) ใช้กับ SELECT ถัดไปเพียงคำสั่งเดียว
-- =====================================================


-- =====================================================
-- BASE QUERY
-- SQL กลางสำหรับดึงข้อมูลโครงงาน
-- 1 แถวต่อ 1 โครงงาน
-- =====================================================

SELECT
    p.project_id,
    p.project_name,
    p.abstract,
    p.objectives,
    p.report_file,
    c.category_name,

    (SELECT MAX(b.grad_year)
     FROM students s
     JOIN batches b ON b.batch_id = s.batch_id
     WHERE s.project_id = p.project_id) AS grad_year,

    (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
     FROM students s
     JOIN batches b ON b.batch_id = s.batch_id
     WHERE s.project_id = p.project_id) AS batch_years,

    (SELECT GROUP_CONCAT(
        DISTINCT b.batch_name
        ORDER BY b.grad_year SEPARATOR ', ')
     FROM students s
     JOIN batches b ON b.batch_id = s.batch_id
     WHERE s.project_id = p.project_id) AS batch_name,

    (SELECT GROUP_CONCAT(
        a.advisor_name
        ORDER BY a.advisor_name SEPARATOR ', ')
     FROM project_advisors pa
     JOIN advisors a ON a.advisor_id = pa.advisor_id
     WHERE pa.project_id = p.project_id) AS advisor_name

FROM projects p
JOIN categories c ON c.category_id = p.category_id;


-- =====================================================
-- 1. SEARCH
-- ค้นหาชื่อโครงงาน บทคัดย่อ วัตถุประสงค์
-- หมวดหมู่ และอาจารย์ที่ปรึกษา
--
-- Parameter:
-- (like(q), like(q), like(q), like(q), like(q))
-- =====================================================

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
WHERE
    (
        t.project_name LIKE %s
        OR t.abstract LIKE %s
        OR t.objectives LIKE %s
        OR t.category_name LIKE %s
        OR t.advisor_name LIKE %s
    )
ORDER BY t.grad_year DESC, t.project_id DESC;


-- =====================================================
-- 2. FILTER BY BATCH / GRADUATION YEAR
-- กรองตามรุ่นหรือปีการศึกษา
--
-- Parameter:
-- (batch, like(batch))
-- =====================================================

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
WHERE
    FIND_IN_SET(%s, t.batch_years) > 0
    OR t.batch_name LIKE %s
ORDER BY t.grad_year DESC, t.project_id DESC;


-- =====================================================
-- 3. FILTER BY ADVISOR
-- กรองตามชื่ออาจารย์ที่ปรึกษา
--
-- Parameter:
-- (like(advisor),)
-- =====================================================

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
WHERE t.advisor_name LIKE %s
ORDER BY t.grad_year DESC, t.project_id DESC;


-- =====================================================
-- 4. FILTER BY CATEGORY
-- กรองตามประเภทหรือหมวดหมู่โครงงาน
--
-- Parameter:
-- (like(category),)
-- =====================================================

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
WHERE t.category_name LIKE %s
ORDER BY t.grad_year DESC, t.project_id DESC;


-- =====================================================
-- 5. PROJECT DETAIL
-- แสดงรายละเอียดโครงงานตาม project_id
--
-- Parameter:
-- (project_id,)
-- =====================================================

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
WHERE t.project_id = %s;


-- =====================================================
-- 6. PROJECT REFERENCES
-- =====================================================

-- 6.1 Projects referenced by this project
-- โครงงานที่โครงงานปัจจุบันอ้างอิงถึง
--
-- Parameter:
-- (project_id,)

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
JOIN project_references pr
    ON pr.referenced_project_id = t.project_id
WHERE pr.project_id = %s
ORDER BY t.grad_year DESC, t.project_id DESC;


-- 6.2 Projects referencing this project
-- โครงงานอื่นที่อ้างอิงถึงโครงงานปัจจุบัน
--
-- Parameter:
-- (project_id,)

WITH base AS (
    SELECT
        p.project_id,
        p.project_name,
        p.abstract,
        p.objectives,
        p.report_file,
        c.category_name,

        (SELECT MAX(b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS grad_year,

        (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_years,

        (SELECT GROUP_CONCAT(
            DISTINCT b.batch_name
            ORDER BY b.grad_year SEPARATOR ', ')
         FROM students s
         JOIN batches b ON b.batch_id = s.batch_id
         WHERE s.project_id = p.project_id) AS batch_name,

        (SELECT GROUP_CONCAT(
            a.advisor_name
            ORDER BY a.advisor_name SEPARATOR ', ')
         FROM project_advisors pa
         JOIN advisors a ON a.advisor_id = pa.advisor_id
         WHERE pa.project_id = p.project_id) AS advisor_name

    FROM projects p
    JOIN categories c ON c.category_id = p.category_id
)

SELECT t.*
FROM base t
JOIN project_references pr
    ON pr.project_id = t.project_id
WHERE pr.referenced_project_id = %s
ORDER BY t.grad_year DESC, t.project_id DESC;


-- =====================================================
-- END OF PROJECT QUERIES
-- =====================================================