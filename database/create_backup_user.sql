-- =====================================================================
-- create_backup_user.sql : สร้างบัญชี MySQL สำหรับสคริปต์สำรองข้อมูล
-- รันด้วยบัญชี root:
--   mysql -u root -p --default-character-set=utf8mb4 < database\create_backup_user.sql
--
-- สิทธิ์เท่าที่ mysqldump ต้องใช้: อ่านข้อมูล ดู view/trigger และล็อกตาราง
--   -> แก้หรือลบข้อมูลไม่ได้ ถ้ารหัสในไฟล์ตั้งค่าหลุดก็เสียหายน้อยที่สุด
--
-- รหัสผ่านในไฟล์นี้เป็นของปลอม หลังรันให้เปลี่ยนใน mysql> ด้วย
--   ALTER USER 'backup_user'@'localhost' IDENTIFIED BY 'รหัสจริง';
-- =====================================================================

CREATE USER IF NOT EXISTS 'backup_user'@'localhost'
  IDENTIFIED BY 'CHANGE_ME_NOT_REAL';

GRANT SELECT, SHOW VIEW, TRIGGER, LOCK TABLES
  ON project_archive.*
  TO 'backup_user'@'localhost';

SHOW GRANTS FOR 'backup_user'@'localhost';
