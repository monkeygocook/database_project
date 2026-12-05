-- =====================================================================
-- create_flask_user.sql : สร้างบัญชี MySQL สำหรับ Flask
-- รันหลัง schema.sql ด้วยบัญชี root:
--   mysql -u root -p --default-character-set=utf8mb4 < database\create_flask_user.sql
--
-- สิทธิ์: SELECT, INSERT, UPDATE, DELETE บน project_archive เท่านั้น
--   -> ทำงานกับข้อมูลได้ แต่ DROP / ALTER / CREATE ตารางไม่ได้
--   -> ถ้าโค้ด Flask มีช่องโหว่ ผู้โจมตีก็ลบทั้งตารางหรือฐานข้อมูลไม่ได้
--
-- รหัสผ่านในไฟล์นี้เป็นของปลอม (CHANGE_ME_NOT_REAL) ห้ามใส่รหัสจริงในไฟล์นี้
-- หลังรันไฟล์แล้ว ให้เปลี่ยนรหัสจริงใน mysql> ด้วยคำสั่ง
--   ALTER USER 'flask_app'@'localhost' IDENTIFIED BY 'รหัสจริง';
--
-- 'localhost' = Flask ต้องรันบนเครื่องเดียวกับ MySQL
-- =====================================================================

CREATE USER IF NOT EXISTS 'flask_app'@'localhost'
  IDENTIFIED BY 'CHANGE_ME_NOT_REAL';

GRANT SELECT, INSERT, UPDATE, DELETE
  ON project_archive.*
  TO 'flask_app'@'localhost';

-- ตรวจสิทธิ์ที่ได้
SHOW GRANTS FOR 'flask_app'@'localhost';
