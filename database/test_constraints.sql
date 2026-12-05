-- =====================================================================
-- test_constraints.sql : ทดสอบว่าข้อจำกัดของ schema กันข้อมูลผิดได้จริง
-- รันหลัง schema.sql และ seed_test.sql ด้วยคำสั่ง (ใน cmd):
--   mysql -u root -p --default-character-set=utf8mb4 --force < database\test_constraints.sql
-- --force = เจอ error แล้วรันต่อ
-- ผลที่ถูกต้อง: ERROR 11 บรรทัด (T01-T11) และ P01-P02 ไม่มี error
-- ทุกอย่างอยู่ใน transaction ที่ ROLLBACK ตอนท้าย ข้อมูลทดสอบจึงไม่เปลี่ยน
-- =====================================================================

USE project_archive;
SET NAMES utf8mb4;

START TRANSACTION;

-- ---------------- ต้อง ERROR ทุกข้อ ----------------

SELECT 'T01 username ซ้ำ -> ต้อง ERROR 1062' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('staff01', 'x', NULL, 'staff');

SELECT 'T02 student_id ซ้ำใน users -> ต้อง ERROR 1062' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('dup_student', 'x', '9900000001', 'student');

SELECT 'T03 role ไม่ใช่ student/staff -> ต้อง ERROR 1265' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('bad_role', 'x', NULL, 'admin');

SELECT 'T04 role student แต่ไม่มี student_id -> ต้อง ERROR 3819' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('no_id', 'x', NULL, 'student');

SELECT 'T05 student_id ไม่ครบ 10 หลัก -> ต้อง ERROR 3819' AS test;
INSERT INTO students (student_id, student_name, batch_id, project_id)
VALUES ('12345', 'รหัสสั้น', 1, NULL);

SELECT 'T06 users.student_id ที่ไม่มีใน students -> ต้อง ERROR 1452' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('ghost', 'x', '9999999999', 'student');

SELECT 'T07 advisor_name ซ้ำ -> ต้อง ERROR 1062' AS test;
INSERT INTO advisors (advisor_name) VALUES ('อ.สมมติ ใจดี');

SELECT 'T08 category_name ซ้ำ -> ต้อง ERROR 1062' AS test;
INSERT INTO categories (category_name) VALUES ('ระบบเว็บ');

SELECT 'T09 คู่โครงงาน-อาจารย์ซ้ำ -> ต้อง ERROR 1062' AS test;
INSERT INTO project_advisors (project_id, advisor_id) VALUES (2, 2);

SELECT 'T10 โครงงานอ้างอิงตัวเอง -> ต้อง ERROR 1644' AS test;
INSERT INTO project_references (project_id, referenced_project_id) VALUES (1, 1);

SELECT 'T11 ลบอาจารย์ที่ยังมีโครงงาน -> ต้อง ERROR 1451' AS test;
DELETE FROM advisors WHERE advisor_id = 1;

-- ---------------- ต้องผ่าน (ไม่มี ERROR) ----------------

SELECT 'P01 staff คนที่ 3 student_id เป็น NULL -> ต้องผ่าน' AS test;
INSERT INTO users (username, password_hash, student_id, role)
VALUES ('staff03', 'x', NULL, 'staff');

SELECT 'P02 นักศึกษาที่ยังไม่มีโครงงาน (project_id NULL) -> ต้องผ่าน' AS test;
INSERT INTO students (student_id, student_name, batch_id, project_id)
VALUES ('9900000099', 'ทดสอบ ไม่มีโครงงาน', 1, NULL);

ROLLBACK;

SELECT 'จบการทดสอบ: ข้อมูลถูก ROLLBACK แล้ว' AS test;
