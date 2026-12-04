import mysql.connector
from flask import Flask

app = Flask(__name__, template_folder=".")
app.secret_key = "change-this-secret-key"

# ---------- เชื่อม Flask กับ MySQL ----------
DB_CONFIG = {
    "host": "localhost",
    "user": "root",
    "password": "your_password",
    "database": "database_project",
}


def get_db():
    """เปิด connection ใหม่ ไฟล์อื่นเรียกใช้: from app import get_db"""
    return mysql.connector.connect(**DB_CONFIG)


# ทดสอบว่าเชื่อมต่อได้ไหม (เปิด /dbtest)
@app.route("/dbtest")
def dbtest():
    conn = get_db()
    try:
        cur = conn.cursor()
        cur.execute("SELECT 1")
        cur.fetchone()
    finally:
        conn.close()
    return "เชื่อม MySQL สำเร็จ"


if __name__ == "__main__":
    app.run(debug=True)