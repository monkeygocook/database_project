-- =====================================================================
-- seed_test.sql : ข้อมูลสมมติสำหรับทดสอบเท่านั้น (ไม่ใช่ข้อมูลจริง)
-- รันหลัง schema.sql บนฐานข้อมูลที่ยังว่าง
-- * รหัสนักศึกษาขึ้นต้นด้วย 99 เพื่อให้เห็นชัดว่าเป็นของปลอม
-- * password_hash เป็นข้อความปลอม ใช้ล็อกอินจริงไม่ได้
-- =====================================================================

USE project_archive;
SET NAMES utf8mb4;

START TRANSACTION;

-- รุ่นปี
INSERT INTO batches (batch_id, batch_name, grad_year) VALUES
  (1, 'รุ่นทดสอบ 1', 2565),
  (2, 'รุ่นทดสอบ 2', 2566),
  (3, 'รุ่นทดสอบ 3', 2567);

-- อาจารย์
INSERT INTO advisors (advisor_id, advisor_name) VALUES
  (1, 'อ.สมมติ ใจดี'),
  (2, 'อ.ทดสอบ รักเรียน'),
  (3, 'อ.ตัวอย่าง มีสุข');

-- ประเภทโครงงาน
INSERT INTO categories (category_id, category_name) VALUES
  (1, 'ระบบเว็บ'),
  (2, 'ปัญญาประดิษฐ์'),
  (3, 'ฐานข้อมูล');

-- โครงงาน
INSERT INTO projects (project_id, project_name, abstract, objectives, report_file, category_id) VALUES
  (1, 'ระบบจองห้องเรียนออนไลน์',
      'เว็บแอปพลิเคชันสำหรับจองห้องเรียนและดูตารางว่างแบบเรียลไทม์',
      'ลดปัญหาการจองห้องซ้ำซ้อน',
      'reports/2565_room_booking.pdf', 1),
  (2, 'แชตบอตตอบคำถามงานทะเบียน',
      'แชตบอตที่ใช้โมเดลภาษาตอบคำถามที่พบบ่อยเกี่ยวกับงานทะเบียน',
      'ลดภาระเจ้าหน้าที่ในการตอบคำถามซ้ำ',
      'reports/2566_chatbot.pdf', 2),
  (3, 'คลังข้อมูลยอดขายร้านค้าปลีก',
      'ออกแบบ data warehouse และ dashboard สรุปยอดขาย',
      'ช่วยผู้บริหารตัดสินใจจากข้อมูล',
      'reports/2566_data_warehouse.pdf', 3),
  (4, 'ระบบแนะนำหนังสือห้องสมุด',
      'เว็บแนะนำหนังสือจากประวัติการยืมด้วย collaborative filtering',
      'เพิ่มอัตราการยืมหนังสือ',
      NULL, 2);  -- ยังไม่มีไฟล์ PDF

-- โครงงาน <-> อาจารย์ (โครงงาน 2 มีอาจารย์ 2 คน)
INSERT INTO project_advisors (project_id, advisor_id) VALUES
  (1, 1),
  (2, 2),
  (2, 3),
  (3, 1),
  (4, 3);

-- นักศึกษา (9900000006 ยังไม่มีโครงงาน -> project_id เป็น NULL)
INSERT INTO students (student_id, student_name, batch_id, project_id) VALUES
  ('9900000001', 'นายสมมติ หนึ่ง',   1, 1),
  ('9900000002', 'นางสาวทดสอบ สอง', 1, 1),
  ('9900000003', 'นายตัวอย่าง สาม', 2, 2),
  ('9900000004', 'นางสาวสมมติ สี่',  2, 3),
  ('9900000005', 'นายทดสอบ ห้า',    3, 4),
  ('9900000006', 'นางสาวตัวอย่าง หก', 3, NULL);

-- ผู้ใช้ (staff 2 คน student_id เป็น NULL ทั้งคู่ เพื่อทดสอบว่า NULL ซ้ำได้)
INSERT INTO users (user_id, username, password_hash, must_change_password, student_id, role) VALUES
  (1, 'staff01',    'FAKE_HASH_NOT_REAL_1', FALSE, NULL,         'staff'),
  (2, 'staff02',    'FAKE_HASH_NOT_REAL_2', TRUE,  NULL,         'staff'),
  (3, '9900000001', 'FAKE_HASH_NOT_REAL_3', TRUE,  '9900000001', 'student'),
  (4, '9900000003', 'FAKE_HASH_NOT_REAL_4', FALSE, '9900000003', 'student'),
  (5, '9900000006', 'FAKE_HASH_NOT_REAL_5', TRUE,  '9900000006', 'student');

-- ลิงก์ของโครงงาน
INSERT INTO project_links (link_id, project_id, label, url) VALUES
  (1, 1, 'GitHub',  'https://example.com/room-booking'),
  (2, 1, 'วิดีโอสาธิต', 'https://example.com/room-booking-demo'),
  (3, 2, 'GitHub',  'https://example.com/chatbot');

-- โครงงานที่อ้างอิง (4 อ้างอิง 2, 3 อ้างอิง 1)
INSERT INTO project_references (project_id, referenced_project_id) VALUES
  (4, 2),
  (3, 1);

COMMIT;

-- =====================================================================
-- คำสั่งตรวจผล (คัดลอกไปรันเองใน mysql)
-- =====================================================================
-- SELECT COUNT(*) FROM projects;                      -- ควรได้ 4
--
-- โครงงานพร้อมประเภท อาจารย์ (รวมหลายคนในช่องเดียว) และรุ่นของนักศึกษา
-- SELECT p.project_id, p.project_name, c.category_name,
--        GROUP_CONCAT(DISTINCT a.advisor_name SEPARATOR ', ') AS advisors,
--        GROUP_CONCAT(DISTINCT b.grad_year)                   AS grad_years
-- FROM projects p
-- JOIN categories c            ON c.category_id = p.category_id
-- LEFT JOIN project_advisors pa ON pa.project_id = p.project_id
-- LEFT JOIN advisors a          ON a.advisor_id  = pa.advisor_id
-- LEFT JOIN students s          ON s.project_id  = p.project_id
-- LEFT JOIN batches b           ON b.batch_id    = s.batch_id
-- GROUP BY p.project_id, p.project_name, c.category_name;
