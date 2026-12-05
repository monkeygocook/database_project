-- =====================================================================
-- schema.sql : โครงสร้างฐานข้อมูลคลังโครงงานรุ่นพี่ (MySQL 8.0.16 ขึ้นไป)
-- อ้างอิง docs/er.jpg โดยมีการปรับดังนี้
--   * ลบ advisor_id ออกจาก projects
--   * เพิ่มตาราง project_advisors (1 โครงงานมีอาจารย์ได้หลายคน)
-- ชื่อตารางเป็นตัวพิมพ์เล็กตาม README ส่วนชื่อคอลัมน์ใช้ตาม ER
-- ไฟล์นี้ไม่มีคำสั่ง DROP จึงไม่ลบข้อมูลที่มีอยู่
-- =====================================================================

CREATE DATABASE IF NOT EXISTS project_archive
  CHARACTER SET utf8mb4
  COLLATE utf8mb4_unicode_ci;

USE project_archive;

-- ---------------------------------------------------------------------
-- 1) batches : รุ่นปี
-- ---------------------------------------------------------------------
CREATE TABLE batches (
  batch_id    INT          NOT NULL AUTO_INCREMENT,
  batch_name  VARCHAR(100) NOT NULL,
  grad_year   SMALLINT     NOT NULL,          -- ปี พ.ศ. เช่น 2567
  PRIMARY KEY (batch_id),
  CONSTRAINT uq_batches_batch_name UNIQUE (batch_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 2) advisors : อาจารย์ที่ปรึกษา
-- ---------------------------------------------------------------------
CREATE TABLE advisors (
  advisor_id    INT          NOT NULL AUTO_INCREMENT,
  advisor_name  VARCHAR(150) NOT NULL,
  PRIMARY KEY (advisor_id),
  CONSTRAINT uq_advisors_advisor_name UNIQUE (advisor_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 3) categories : ประเภทโครงงาน
-- ---------------------------------------------------------------------
CREATE TABLE categories (
  category_id    INT          NOT NULL AUTO_INCREMENT,
  category_name  VARCHAR(100) NOT NULL,
  PRIMARY KEY (category_id),
  CONSTRAINT uq_categories_category_name UNIQUE (category_name)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 4) projects : โครงงาน (ไม่มี advisor_id แล้ว ดู project_advisors)
-- ---------------------------------------------------------------------
CREATE TABLE projects (
  project_id    INT          NOT NULL AUTO_INCREMENT,
  project_name  VARCHAR(255) NOT NULL,
  abstract      TEXT         NULL,
  objectives    TEXT         NULL,
  report_file   VARCHAR(255) NULL,            -- path/ชื่อไฟล์ PDF
  category_id   INT          NOT NULL,
  PRIMARY KEY (project_id),
  KEY idx_projects_category_id (category_id),
  CONSTRAINT fk_projects_category
    FOREIGN KEY (category_id) REFERENCES categories (category_id)
    ON UPDATE CASCADE ON DELETE RESTRICT     -- ลบประเภทที่ยังมีโครงงานใช้อยู่ไม่ได้
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 5) project_advisors : ตารางเชื่อม โครงงาน <-> อาจารย์ (many-to-many)
-- ---------------------------------------------------------------------
CREATE TABLE project_advisors (
  project_id  INT NOT NULL,
  advisor_id  INT NOT NULL,
  PRIMARY KEY (project_id, advisor_id),       -- คู่เดิมซ้ำไม่ได้
  KEY idx_project_advisors_advisor_id (advisor_id),
  CONSTRAINT fk_project_advisors_project
    FOREIGN KEY (project_id) REFERENCES projects (project_id)
    ON UPDATE CASCADE ON DELETE CASCADE,     -- ลบโครงงาน -> ลบการจับคู่ด้วย
  CONSTRAINT fk_project_advisors_advisor
    FOREIGN KEY (advisor_id) REFERENCES advisors (advisor_id)
    ON UPDATE CASCADE ON DELETE RESTRICT     -- ลบอาจารย์ที่ยังมีโครงงานไม่ได้
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 6) students : นักศึกษา (project_id เป็น NULL ได้ = ยังไม่มีโครงงาน)
-- ---------------------------------------------------------------------
CREATE TABLE students (
  student_id    CHAR(10)     NOT NULL,
  student_name  VARCHAR(150) NOT NULL,
  batch_id      INT          NOT NULL,
  project_id    INT          NULL,
  PRIMARY KEY (student_id),
  KEY idx_students_batch_id (batch_id),
  KEY idx_students_project_id (project_id),
  CONSTRAINT chk_students_student_id_10_digits
    CHECK (student_id REGEXP '^[0-9]{10}$'),
  CONSTRAINT fk_students_batch
    FOREIGN KEY (batch_id) REFERENCES batches (batch_id)
    ON UPDATE CASCADE ON DELETE RESTRICT,
  CONSTRAINT fk_students_project
    FOREIGN KEY (project_id) REFERENCES projects (project_id)
    ON UPDATE CASCADE ON DELETE SET NULL     -- ลบโครงงาน -> นักศึกษายังอยู่ แค่ project_id เป็น NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 7) users : บัญชีผู้ใช้
--    staff     -> student_id เป็น NULL ได้
--    student   -> ต้องมี student_id
--    student_id เป็น UNIQUE: นักศึกษา 1 คนมีบัญชีได้บัญชีเดียว
--    (MySQL ยอมให้ NULL ซ้ำได้หลายแถว staff หลายคนจึงไม่ชนกัน)
-- ---------------------------------------------------------------------
CREATE TABLE users (
  user_id               INT          NOT NULL AUTO_INCREMENT,
  username              VARCHAR(50)  NOT NULL,
  password_hash         VARCHAR(255) NOT NULL,  -- เก็บ hash เท่านั้น ห้ามเก็บรหัสผ่านจริง
  must_change_password  BOOLEAN      NOT NULL DEFAULT TRUE,
  student_id            CHAR(10)     NULL,
  role                  ENUM('student', 'staff') NOT NULL,
  PRIMARY KEY (user_id),
  CONSTRAINT uq_users_username   UNIQUE (username),
  CONSTRAINT uq_users_student_id UNIQUE (student_id),
  CONSTRAINT chk_users_role
    CHECK (role IN ('student', 'staff')),     -- กันค่าว่าง '' ที่ ENUM ยอมรับเมื่อ sql_mode ไม่เข้มงวด
  CONSTRAINT chk_users_student_has_id
    CHECK (role = 'staff' OR student_id IS NOT NULL),
  -- ต้องใช้ RESTRICT ไม่ใช่ CASCADE เพราะ MySQL ห้ามคอลัมน์ที่อยู่ใน CHECK
  -- ไปใช้กับ FK ที่มี CASCADE / SET NULL (error 3823)
  CONSTRAINT fk_users_student
    FOREIGN KEY (student_id) REFERENCES students (student_id)
    ON UPDATE RESTRICT ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 8) project_links : ลิงก์ของโครงงาน (GitHub, วิดีโอ ฯลฯ)
-- ---------------------------------------------------------------------
CREATE TABLE project_links (
  link_id     INT          NOT NULL AUTO_INCREMENT,
  project_id  INT          NOT NULL,
  label       VARCHAR(100) NOT NULL,
  url         VARCHAR(500) NOT NULL,
  PRIMARY KEY (link_id),
  KEY idx_project_links_project_id (project_id),
  CONSTRAINT fk_project_links_project
    FOREIGN KEY (project_id) REFERENCES projects (project_id)
    ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------
-- 9) project_references : โครงงานที่อ้างอิงโครงงานอื่น
-- ---------------------------------------------------------------------
CREATE TABLE project_references (
  project_id             INT NOT NULL,
  referenced_project_id  INT NOT NULL,
  PRIMARY KEY (project_id, referenced_project_id),
  KEY idx_project_references_referenced (referenced_project_id),
  CONSTRAINT fk_project_references_project
    FOREIGN KEY (project_id) REFERENCES projects (project_id)
    ON UPDATE CASCADE ON DELETE CASCADE,
  CONSTRAINT fk_project_references_referenced
    FOREIGN KEY (referenced_project_id) REFERENCES projects (project_id)
    ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- กันโครงงานอ้างอิงตัวเอง
-- ใช้ trigger แทน CHECK เพราะ MySQL ไม่ให้ CHECK อยู่คู่กับ FK แบบ CASCADE
DELIMITER //
CREATE TRIGGER trg_project_references_not_self_ins
BEFORE INSERT ON project_references
FOR EACH ROW
BEGIN
  IF NEW.project_id = NEW.referenced_project_id THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'project cannot reference itself';
  END IF;
END//

CREATE TRIGGER trg_project_references_not_self_upd
BEFORE UPDATE ON project_references
FOR EACH ROW
BEGIN
  IF NEW.project_id = NEW.referenced_project_id THEN
    SIGNAL SQLSTATE '45000'
      SET MESSAGE_TEXT = 'project cannot reference itself';
  END IF;
END//
DELIMITER ;
