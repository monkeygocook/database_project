"""
app.py : ตัวเชื่อม htmlA (templates) <-> MySQL project_archive

โครงสร้างโฟลเดอร์ที่ต้องมี:
    app.py
    templates/  index.html project.html login.html staff.html add_project.html
    static/css/ html_a.css
    reports/    ไฟล์ PDF (path ตรงกับคอลัมน์ projects.report_file เช่น reports/2565_room_booking.pdf
                 -> วางเป็น reports/reports/2565_room_booking.pdf หรือเก็บแค่ชื่อไฟล์ในคอลัมน์ก็ได้)

ตั้งค่าผ่าน environment variable (ห้ามใส่รหัสจริงในไฟล์นี้):
    DB_PASSWORD   รหัสผ่านของ flask_app   (จำเป็น)
    SECRET_KEY    ข้อความสุ่มยาว ๆ สำหรับเซ็น session (จำเป็นตอนใช้งานจริง)
    DB_HOST (localhost) DB_PORT (3306) DB_USER (flask_app) DB_NAME (project_archive)
    REPORT_DIR (./reports)

รัน:
    flask --app app run --debug
สร้างบัญชี staff คนแรก:
    flask --app app create-staff staff01

pip install flask mysql-connector-python
"""
import json
import os
import re
import secrets
import time
import uuid
from contextlib import contextmanager
from functools import wraps

import click
import mysql.connector
from mysql.connector import errorcode, pooling
from flask import (Flask, redirect, render_template, request,
                   send_from_directory, session, url_for)
from werkzeug.security import check_password_hash, generate_password_hash
from openpyxl import load_workbook

app = Flask(__name__)
app.config.update(
    SECRET_KEY=os.environ.get("SECRET_KEY") or secrets.token_hex(32),  # ไม่ตั้ง = session หายทุกครั้งที่รีสตาร์ท
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",   # กันเว็บอื่นยิง POST ข้ามไซต์ (ฟอร์มยังไม่มี CSRF token)
)

REPORT_DIR = os.path.abspath(os.environ.get("REPORT_DIR", os.path.join(app.root_path, "reports")))
MIN_PASSWORD_LEN = 8
MAX_UPLOAD_MB = 50
app.config["MAX_CONTENT_LENGTH"] = MAX_UPLOAD_MB * 1024 * 1024

# ---------------------------------------------------------------------
# ฐานข้อมูล (connection pool รองรับหลายผู้ใช้พร้อมกัน)
# ---------------------------------------------------------------------
_pool = None


def get_pool():
    global _pool
    if _pool is None:
        _pool = pooling.MySQLConnectionPool(
            pool_name="archive_pool",
            pool_size=10,
            host=os.environ.get("DB_HOST", "localhost"),
            port=int(os.environ.get("DB_PORT", "3306")),
            user=os.environ.get("DB_USER", "flask_app"),
            password=os.environ.get("DB_PASSWORD", ""),
            database=os.environ.get("DB_NAME", "project_archive"),
            charset="utf8mb4",
            collation="utf8mb4_unicode_ci",
        )
    return _pool


@contextmanager
def db():
    """ยืม connection จาก pool; commit เมื่อสำเร็จ, rollback เมื่อ error"""
    conn = get_pool().get_connection()
    try:
        cur = conn.cursor(dictionary=True)
        try:
            yield cur
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            cur.close()
    finally:
        conn.close()  # คืนเข้า pool


def query_all(sql, params=()):
    with db() as cur:
        cur.execute(sql, params)
        return cur.fetchall()


def query_one(sql, params=()):
    with db() as cur:
        cur.execute(sql, params)
        return cur.fetchone()


def execute(sql, params=()):
    with db() as cur:
        cur.execute(sql, params)
        return cur.rowcount


def like(text):
    """ทำให้ข้อความปลอดภัยสำหรับ LIKE (escape % _ \\)"""
    text = text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    return f"%{text}%"


# ---------------------------------------------------------------------
# SQL กลางของโครงงาน (1 แถวต่อ 1 โครงงาน)
#   - อาจารย์หลายคน -> รวมเป็นข้อความเดียวคั่น ", "
#   - รุ่นปีมาจากนักศึกษาในโครงงาน (students.batch_id)
# ---------------------------------------------------------------------
PROJECT_BASE_SQL = """
SELECT
  p.project_id, p.project_name, p.abstract, p.objectives, p.report_file,
  c.category_name,
  (SELECT MAX(b.grad_year)
     FROM students s JOIN batches b ON b.batch_id = s.batch_id
    WHERE s.project_id = p.project_id) AS grad_year,
  (SELECT GROUP_CONCAT(DISTINCT b.grad_year)
     FROM students s JOIN batches b ON b.batch_id = s.batch_id
    WHERE s.project_id = p.project_id) AS batch_years,
  (SELECT GROUP_CONCAT(DISTINCT b.batch_name ORDER BY b.grad_year SEPARATOR ', ')
     FROM students s JOIN batches b ON b.batch_id = s.batch_id
    WHERE s.project_id = p.project_id) AS batch_name,
  (SELECT GROUP_CONCAT(a.advisor_name ORDER BY a.advisor_name SEPARATOR ', ')
     FROM project_advisors pa JOIN advisors a ON a.advisor_id = pa.advisor_id
    WHERE pa.project_id = p.project_id) AS advisor_name
FROM projects p
JOIN categories c ON c.category_id = p.category_id
"""


def report_url(filename):
    if not filename:
        return None
    if re.match(r"^https?://", filename):
        return filename
    return url_for("report_file", filename=filename.replace("\\", "/"))


# ---------------------------------------------------------------------
# หน้าแรก + ค้นหา   GET /?q=&batch=&advisor=&category=
# ---------------------------------------------------------------------
@app.route("/")
def index():
    q = request.args.get("q", "").strip()
    batch = request.args.get("batch", "").strip()
    advisor = request.args.get("advisor", "").strip()
    category = request.args.get("category", "").strip()

    where, params = [], []
    if q:
        pat = like(q)
        where.append("(t.project_name LIKE %s OR t.abstract LIKE %s OR t.objectives LIKE %s "
                     "OR t.category_name LIKE %s OR t.advisor_name LIKE %s)")
        params += [pat] * 5
    if batch:
        where.append("(FIND_IN_SET(%s, t.batch_years) > 0 OR t.batch_name LIKE %s)")
        params += [batch, like(batch)]
    if advisor:
        where.append("t.advisor_name LIKE %s")
        params.append(like(advisor))
    if category:
        where.append("t.category_name LIKE %s")
        params.append(like(category))

    sql = f"SELECT t.* FROM ({PROJECT_BASE_SQL}) t"
    if where:
        sql += " WHERE " + " AND ".join(where)
    sql += " ORDER BY t.grad_year DESC, t.project_id DESC"

    try:
        projects = query_all(sql, params)
    except mysql.connector.Error:
        app.logger.exception("search failed")
        projects = []
    return render_template("index.html", projects=projects)


# ---------------------------------------------------------------------
# รายละเอียดโครงงาน   GET /project/<id>
# ---------------------------------------------------------------------
@app.route("/project/<int:project_id>")
def project_detail(project_id):
    project = query_one(
        f"SELECT t.* FROM ({PROJECT_BASE_SQL}) t WHERE t.project_id = %s",
        (project_id,)
    )

    if project is None:
        return render_template("project.html", project=None), 404

    # โครงงานที่โครงงานปัจจุบันอ้างอิงถึง
    referenced_projects = query_all(
        f"""
        SELECT t.*
        FROM ({PROJECT_BASE_SQL}) t
        JOIN project_references pr
            ON pr.referenced_project_id = t.project_id
        WHERE pr.project_id = %s
        ORDER BY t.grad_year DESC, t.project_id DESC
        """,
        (project_id,)
    )

    # โครงงานอื่นที่อ้างอิงถึงโครงงานปัจจุบัน
    projects_referencing = query_all(
        f"""
        SELECT t.*
        FROM ({PROJECT_BASE_SQL}) t
        JOIN project_references pr
            ON pr.project_id = t.project_id
        WHERE pr.referenced_project_id = %s
        ORDER BY t.grad_year DESC, t.project_id DESC
        """,
        (project_id,)
    )

    project["report_file"] = report_url(project["report_file"])

    return render_template(
        "project.html",
        project=project,
        referenced_projects=referenced_projects,
        projects_referencing=projects_referencing
    )

@app.route("/reports/<path:filename>")
def report_file(filename):
    # send_from_directory กัน path traversal (../) ให้อยู่แล้ว
    return send_from_directory(REPORT_DIR, filename)


# ---------------------------------------------------------------------
# เข้าสู่ระบบ / เปลี่ยนรหัสผ่าน   /login
# ---------------------------------------------------------------------
_DUMMY_HASH = generate_password_hash("dummy-password-for-timing")
_fails = {}              # (ip, username) -> [timestamp, ...]  กันเดารหัส (เก็บในหน่วยความจำ)
MAX_FAILS, WINDOW = 5, 300


def _locked(key):
    now = time.time()
    _fails[key] = [t for t in _fails.get(key, []) if now - t < WINDOW]
    return len(_fails[key]) >= MAX_FAILS


def _verify(pw_hash, password):
    try:
        return check_password_hash(pw_hash, password)
    except (ValueError, TypeError):
        return False


def _authenticate(username, password):
    """คืน user dict ถ้ารหัสถูก ไม่งั้น None (ใช้เวลาใกล้เคียงกันแม้ไม่มี user)"""
    user = query_one(
        "SELECT user_id, username, password_hash, must_change_password, role FROM users WHERE username = %s",
        (username,))
    ok = _verify(user["password_hash"] if user else _DUMMY_HASH, password)
    return user if (user and ok) else None


@app.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "GET":
        return render_template("login.html")
    if request.form.get("form_type") == "change_password":
        return _change_password()

    username = request.form.get("username", "").strip()
    password = request.form.get("password", "")
    key = (request.remote_addr, username.lower())
    if _locked(key):
        return render_template("login.html", error="ลองผิดหลายครั้งเกินไป กรุณารอ 5 นาทีแล้วลองใหม่"), 429

    user = _authenticate(username, password)
    if user is None:
        _fails.setdefault(key, []).append(time.time())
        return render_template("login.html", error="รหัสนักศึกษาหรือรหัสผ่านไม่ถูกต้อง"), 401
    _fails.pop(key, None)

    if user["must_change_password"]:
        return render_template("login.html",
                               message="ต้องเปลี่ยนรหัสผ่านก่อนใช้งานครั้งแรก กรุณากด \"เปลี่ยนรหัสผ่าน\" ด้านล่าง")

    session.clear()
    session["user_id"] = user["user_id"]
    session["username"] = user["username"]
    session["role"] = user["role"]
    return redirect(url_for("staff") if user["role"] == "staff" else url_for("index"))


def _change_password():
    username = request.form.get("username", "").strip()
    current = request.form.get("current_password", "")
    new = request.form.get("new_password", "")
    confirm = request.form.get("confirm_password", "")
    key = (request.remote_addr, username.lower())

    def fail(msg, code=400):
        return render_template("login.html", error=msg), code

    if _locked(key):
        return fail("ลองผิดหลายครั้งเกินไป กรุณารอ 5 นาทีแล้วลองใหม่", 429)
    user = _authenticate(username, current)
    if user is None:
        _fails.setdefault(key, []).append(time.time())
        return fail("รหัสนักศึกษาหรือรหัสผ่านปัจจุบันไม่ถูกต้อง", 401)
    if new != confirm:
        return fail("รหัสผ่านใหม่และการยืนยันไม่ตรงกัน")
    if len(new) < MIN_PASSWORD_LEN:
        return fail(f"รหัสผ่านใหม่ต้องมีอย่างน้อย {MIN_PASSWORD_LEN} ตัวอักษร")
    if new == current:
        return fail("รหัสผ่านใหม่ต้องไม่ซ้ำกับรหัสผ่านเดิม")

    execute("UPDATE users SET password_hash = %s, must_change_password = FALSE WHERE user_id = %s",
            (generate_password_hash(new), user["user_id"]))
    _fails.pop(key, None)
    return render_template("login.html", message="เปลี่ยนรหัสผ่านสำเร็จ กรุณาเข้าสู่ระบบด้วยรหัสผ่านใหม่")


@app.route("/logout")
def logout():
    session.clear()
    return redirect(url_for("index"))


# ---------------------------------------------------------------------
# หน้าเจ้าหน้าที่   /staff  (เฉพาะ role = staff)
# ---------------------------------------------------------------------
def staff_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        if session.get("role") != "staff":
            return redirect(url_for("login"))
        return view(*args, **kwargs)
    return wrapper


def _staff_redirect(kind, text):
    session["staff_flash"] = [kind, text]   # แสดงครั้งเดียวหลัง redirect (กันส่งฟอร์มซ้ำตอนรีเฟรช)
    return redirect(url_for("staff"))


@app.route("/staff", methods=["GET", "POST"])
@staff_required
def staff():
    if request.method == "POST":
        action = request.form.get("form_type", "")
        handler = {
            "create_student": _create_student,
            "import_students": _import_students,
            "create_category": _create_category,
            "delete_category": _delete_category,
        }.get(action)
        if handler is None:
            return _staff_redirect("error", "คำขอไม่ถูกต้อง")
        return handler()

    flash = session.pop("staff_flash", None)
    categories = query_all("SELECT category_id, category_name FROM categories ORDER BY category_name")
    return render_template(
        "staff.html",
        staff_name=session.get("username"),
        categories=categories,
        error=flash[1] if flash and flash[0] == "error" else None,
        message=flash[1] if flash and flash[0] == "message" else None,
    )

def _create_student():
    username = request.form.get("username", "").strip()
    password = request.form.get("password", "")
    if not re.fullmatch(r"[0-9]{10}", username):
        return _staff_redirect("error", "รหัสนักศึกษาต้องเป็นตัวเลข 10 หลัก")
    if len(password) < MIN_PASSWORD_LEN:
        return _staff_redirect("error", f"รหัสผ่านเริ่มต้นต้องมีอย่างน้อย {MIN_PASSWORD_LEN} ตัวอักษร")
    # users.student_id อ้างอิง students -> ต้องมีนักศึกษาคนนี้ในตาราง students ก่อน (นำเข้าจาก Excel)
    if query_one("SELECT 1 FROM students WHERE student_id = %s", (username,)) is None:
        return _staff_redirect("error", f"ไม่พบรหัส {username} ในรายชื่อนักศึกษา กรุณานำเข้ารายชื่อก่อน")
    try:
        execute(
            "INSERT INTO users (username, password_hash, must_change_password, student_id, role) "
            "VALUES (%s, %s, TRUE, %s, 'student')",
            (username, generate_password_hash(password), username))
    except mysql.connector.IntegrityError as e:
        if e.errno == errorcode.ER_DUP_ENTRY:
            return _staff_redirect("error", f"รหัส {username} มีบัญชีอยู่แล้ว")
        raise
    return _staff_redirect("message", f"สร้างบัญชี {username} สำเร็จ (ต้องเปลี่ยนรหัสผ่านเมื่อเข้าครั้งแรก)")


def _import_students():
    excel_file = request.files.get("excel_file")

    if excel_file is None or not excel_file.filename:
        return _staff_redirect("error", "กรุณาเลือกไฟล์ Excel")

    if not excel_file.filename.lower().endswith(".xlsx"):
        return _staff_redirect("error", "รองรับเฉพาะไฟล์ Excel นามสกุล .xlsx")

    workbook = None

    try:
        workbook = load_workbook(
            excel_file,
            read_only=True,
            data_only=True
        )

        sheet = workbook.active

        header = next(
            sheet.iter_rows(min_row=1, max_row=1, values_only=True),
            None
        )

        if not header:
            return _staff_redirect("error", "ไฟล์ Excel ไม่มีหัวตาราง")

        headers = {
            str(value).strip().lower(): index
            for index, value in enumerate(header)
            if value is not None
        }

        required = ["student_id", "student_name", "grad_year"]

        if not all(column in headers for column in required):
            return _staff_redirect(
                "error",
                "หัวตารางต้องประกอบด้วย student_id, student_name และ grad_year"
            )

        records = []
        invalid_rows = []
        seen_ids = set()

        for row_number, row in enumerate(
            sheet.iter_rows(min_row=2, values_only=True),
            start=2
        ):
            raw_id = row[headers["student_id"]] if headers["student_id"] < len(row) else None
            raw_name = row[headers["student_name"]] if headers["student_name"] < len(row) else None
            raw_year = row[headers["grad_year"]] if headers["grad_year"] < len(row) else None

            if all(value is None for value in (raw_id, raw_name, raw_year)):
                continue

            # แปลงค่าตัวเลขจาก Excel ให้เป็นข้อความ
            def cell_text(value):
                if value is None:
                    return ""
                if isinstance(value, bool):
                    return ""
                if isinstance(value, float) and value.is_integer():
                    return str(int(value))
                return str(value).strip()

            student_id = cell_text(raw_id)
            student_name = cell_text(raw_name)
            grad_year = cell_text(raw_year)

            if not re.fullmatch(r"[0-9]{10}", student_id):
                invalid_rows.append(f"แถว {row_number}: รหัสนักศึกษาไม่ถูกต้อง")
                continue

            if not student_name:
                invalid_rows.append(f"แถว {row_number}: ไม่มีชื่อนักศึกษา")
                continue

            if not re.fullmatch(r"2[5-6][0-9]{2}", grad_year):
                invalid_rows.append(f"แถว {row_number}: รุ่นปีไม่ถูกต้อง")
                continue

            if student_id in seen_ids:
                invalid_rows.append(f"แถว {row_number}: รหัสนักศึกษาซ้ำในไฟล์")
                continue

            seen_ids.add(student_id)
            records.append((student_id, student_name, grad_year))

    except Exception:
        app.logger.exception("Excel import: cannot read workbook")
        return _staff_redirect(
            "error",
            "ไม่สามารถอ่านไฟล์ Excel ได้ กรุณาตรวจสอบไฟล์อีกครั้ง"
        )

    finally:
        if workbook is not None:
            workbook.close()

    if not records and not invalid_rows:
        return _staff_redirect("error", "ไม่พบข้อมูลนักศึกษาในไฟล์")

    inserted = 0
    skipped = 0

    try:
        with db() as cur:
            batch_cache = {}

            for student_id, student_name, grad_year in records:

                # ข้ามรหัสนักศึกษาที่มีอยู่แล้ว
                cur.execute(
                    "SELECT student_id FROM students WHERE student_id = %s",
                    (student_id,)
                )

                if cur.fetchone():
                    skipped += 1
                    continue

                # ค้นหารุ่นปีเดิมก่อน ถ้าไม่มีจึงสร้างใหม่
                if grad_year not in batch_cache:
                    cur.execute(
                        "SELECT batch_id FROM batches "
                        "WHERE grad_year = %s ORDER BY batch_id LIMIT 1",
                        (grad_year,)
                    )

                    batch = cur.fetchone()

                    if batch:
                        batch_id = batch["batch_id"]
                    else:
                        batch_id = _get_or_create(
                            cur,
                            "batches",
                            "batch_id",
                            "batch_name",
                            f"รุ่นปี {grad_year}"
                        )

                        cur.execute(
                            "UPDATE batches SET grad_year = %s "
                            "WHERE batch_id = %s",
                            (grad_year, batch_id)
                        )

                    batch_cache[grad_year] = batch_id

                batch_id = batch_cache[grad_year]

                cur.execute(
                    "INSERT INTO students "
                    "(student_id, student_name, batch_id, project_id) "
                    "VALUES (%s, %s, %s, NULL)",
                    (student_id, student_name, batch_id)
                )

                inserted += 1

    except mysql.connector.Error:
        app.logger.exception("Excel import: database error")
        return _staff_redirect(
            "error",
            "นำเข้าข้อมูลไม่สำเร็จ ระบบได้ยกเลิกการบันทึกข้อมูลชุดนี้แล้ว"
        )

    skipped += len(invalid_rows)

    result = (
        f"นำเข้าสำเร็จ {inserted} รายการ "
        f"ข้าม {skipped} รายการ"
    )

    if invalid_rows:
        result += " | " + "; ".join(invalid_rows[:5])

    if inserted == 0:
        return _staff_redirect("error", result)

    return _staff_redirect("message", result)


def _create_category():
    name = request.form.get("category_name", "").strip()
    if not name:
        return _staff_redirect("error", "กรุณากรอกชื่อประเภท")
    if len(name) > 100:
        return _staff_redirect("error", "ชื่อประเภทยาวเกิน 100 ตัวอักษร")
    try:
        execute("INSERT INTO categories (category_name) VALUES (%s)", (name,))
    except mysql.connector.IntegrityError as e:
        if e.errno == errorcode.ER_DUP_ENTRY:
            return _staff_redirect("error", f"มีประเภท \"{name}\" อยู่แล้ว")
        raise
    return _staff_redirect("message", f"เพิ่มประเภท \"{name}\" แล้ว")


def _delete_category():
    name = request.form.get("category_name", "").strip()
    try:
        deleted = execute("DELETE FROM categories WHERE category_name = %s", (name,))
    except mysql.connector.IntegrityError as e:
        if e.errno == errorcode.ER_ROW_IS_REFERENCED_2:   # 1451: ยังมีโครงงานใช้ประเภทนี้
            return _staff_redirect("error", f"ลบ \"{name}\" ไม่ได้ เพราะยังมีโครงงานใช้ประเภทนี้อยู่")
        raise
    if not deleted:
        return _staff_redirect("error", "ไม่พบประเภทที่ต้องการลบ")
    return _staff_redirect("message", f"ลบประเภท \"{name}\" แล้ว")


# ---------------------------------------------------------------------
# เพิ่มโครงงาน   /staff/add-project  (เฉพาะ staff)
#   GET = แสดงฟอร์ม, POST = บันทึกแล้วตอบกลับเป็น JSON
# ---------------------------------------------------------------------
def _split(text):
    """แยกข้อความคั่นด้วย , และตัดค่าว่าง/ค่าซ้ำ"""
    return list(dict.fromkeys(x.strip() for x in text.split(",") if x.strip()))


def _get_or_create(cur, table, id_col, name_col, name):
    """ชื่อคอลัมน์มาจากโค้ดเท่านั้น ห้ามส่งค่าจากผู้ใช้ (name ใช้ %s)"""
    cur.execute(f"INSERT INTO {table} ({name_col}) VALUES (%s) "
                f"ON DUPLICATE KEY UPDATE {id_col} = LAST_INSERT_ID({id_col})", (name,))
    return cur.lastrowid


@app.route("/staff/add-project", methods=["GET", "POST"])
@staff_required
def add_project():
    if request.method == "GET":
        return render_template("add_project.html")

    def fail(msg):
        return {"ok": False, "message": msg}, 400

    f = request.form
    title = f.get("project_name", "").strip()
    abstract = f.get("abstract", "").strip()
    year = f.get("grad_year", "").strip()
    ids = [x.strip() for x in f.get("student_ids", "").split(",") if x.strip()]
    names = [x.strip() for x in f.get("senior_name", "").split(",") if x.strip()]
    advisors = _split(f.get("advisor_name", ""))
    try:
        tags = json.loads(f.get("tags", "[]"))
        tags = [str(t).strip() for t in tags if str(t).strip()]
    except (ValueError, TypeError):
        return fail("ข้อมูลประเภทไม่ถูกต้อง")

    if not title or len(title) > 255:
        return fail("กรุณากรอกชื่อโครงงาน (ไม่เกิน 255 ตัวอักษร)")
    if not abstract or len(abstract.encode("utf-8")) > 65535:
        return fail("บทคัดย่อว่างหรือยาวเกินไป")
    if not re.fullmatch(r"2[5-6][0-9]{2}", year):
        return fail("รุ่นปีต้องเป็นปี พ.ศ. 4 หลัก")
    if not ids or len(ids) != len(names) or len(set(ids)) != len(ids):
        return fail("รหัสนักศึกษาต้องไม่ซ้ำ และมีจำนวนเท่ากับชื่อ (คั่นด้วย , ตามลำดับเดียวกัน)")
    if not all(re.fullmatch(r"[0-9]{10}", i) for i in ids):
        return fail("รหัสนักศึกษาต้องเป็นตัวเลข 10 หลัก")
    if not advisors or any(len(x) > 150 for x in names + advisors):
        return fail("กรุณาตรวจชื่อนักศึกษาและชื่ออาจารย์")
    if len(tags) != 1 or len(tags[0]) > 100:
        return fail("กรุณาใส่ประเภทโครงงาน 1 ประเภท (ไม่เกิน 100 ตัวอักษร)")

    pdf = request.files.get("report_file")
    if pdf is None or not pdf.filename.lower().endswith(".pdf") or pdf.stream.read(5) != b"%PDF-":
        return fail("กรุณาเลือกไฟล์ PDF ที่ถูกต้อง")
    pdf.stream.seek(0)

    # ตั้งชื่อไฟล์เอง: กันชื่อซ้ำ ชื่อภาษาไทยหาย และ path แปลกปลอม
    filename = f"{year}_{uuid.uuid4().hex}.pdf"
    path = os.path.join(REPORT_DIR, filename)
    saved = False
    try:
        os.makedirs(REPORT_DIR, exist_ok=True)
        pdf.save(path)
        with db() as cur:   # ทุกคำสั่งอยู่ใน transaction เดียว
            category_id = _get_or_create(cur, "categories", "category_id", "category_name", tags[0])
            cur.execute("INSERT INTO projects (project_name, abstract, report_file, category_id) "
                        "VALUES (%s, %s, %s, %s)", (title, abstract, filename, category_id))
            project_id = cur.lastrowid

            for advisor in advisors:
                advisor_id = _get_or_create(cur, "advisors", "advisor_id", "advisor_name", advisor)
                # IGNORE: ชื่อที่ฐานข้อมูลถือว่าเหมือนกัน จะได้ id เดียวกัน
                cur.execute("INSERT IGNORE INTO project_advisors (project_id, advisor_id) VALUES (%s, %s)",
                            (project_id, advisor_id))

            cur.execute("SELECT batch_id FROM batches WHERE grad_year = %s ORDER BY batch_id LIMIT 1", (year,))
            row = cur.fetchone()
            if row:
                batch_id = row["batch_id"]
            else:
                batch_id = _get_or_create(cur, "batches", "batch_id", "batch_name", f"รุ่นปี {year}")
                cur.execute("UPDATE batches SET grad_year = %s WHERE batch_id = %s", (year, batch_id))

            for student_id, name in zip(ids, names):
                cur.execute("SELECT project_id FROM students WHERE student_id = %s FOR UPDATE", (student_id,))
                student = cur.fetchone()
                if student is None:
                    cur.execute("INSERT INTO students (student_id, student_name, batch_id, project_id) "
                                "VALUES (%s, %s, %s, %s)", (student_id, name, batch_id, project_id))
                elif student["project_id"] is None:
                    cur.execute("UPDATE students SET project_id = %s WHERE student_id = %s",
                                (project_id, student_id))
                else:
                    raise ValueError(f"รหัส {student_id} มีโครงงานอยู่แล้ว")
        saved = True
    except ValueError as e:
        return fail(str(e))
    finally:
        if not saved and os.path.exists(path):
            os.remove(path)   # บันทึกไม่สำเร็จ ไม่ทิ้งไฟล์ค้าง

    return {"ok": True, "url": url_for("project_detail", project_id=project_id)}


@app.errorhandler(413)
def too_large(e):
    return {"ok": False, "message": f"ไฟล์ใหญ่เกิน {MAX_UPLOAD_MB} MB"}, 413


# ---------------------------------------------------------------------
# error handler
# ---------------------------------------------------------------------
@app.errorhandler(mysql.connector.Error)
def handle_db_error(e):
    app.logger.exception("database error")
    return "ระบบฐานข้อมูลขัดข้อง กรุณาลองใหม่ภายหลัง", 500


# ---------------------------------------------------------------------
# คำสั่ง CLI: สร้าง/รีเซ็ตบัญชี staff
#   flask --app app create-staff staff01
# ---------------------------------------------------------------------
@app.cli.command("create-staff")
@click.argument("username")
@click.password_option(prompt="รหัสผ่าน", confirmation_prompt="ยืนยันรหัสผ่าน")
def create_staff(username, password):
    if len(password) < MIN_PASSWORD_LEN:
        raise click.ClickException(f"รหัสผ่านต้องมีอย่างน้อย {MIN_PASSWORD_LEN} ตัวอักษร")
    hashed = generate_password_hash(password)
    existing = query_one("SELECT role FROM users WHERE username = %s", (username,))
    if existing is None:
        execute("INSERT INTO users (username, password_hash, must_change_password, student_id, role) "
                "VALUES (%s, %s, FALSE, NULL, 'staff')", (username, hashed))
        click.echo(f"สร้าง staff '{username}' แล้ว")
    elif existing["role"] == "staff":
        execute("UPDATE users SET password_hash = %s, must_change_password = FALSE WHERE username = %s",
                (hashed, username))
        click.echo(f"รีเซ็ตรหัสผ่านของ staff '{username}' แล้ว")
    else:
        raise click.ClickException(f"'{username}' เป็นบัญชี student ไม่ใช่ staff")


if __name__ == "__main__":
    app.run()