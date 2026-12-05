@echo off
rem =====================================================================
rem backup.bat : dump project_archive to a dated .sql file
rem   - credentials are read from backup.cnf in BACKUP_DIR (outside the repo)
rem   - keeps the last 14 days of backups
rem   - writes a log line to backup.log for every run
rem =====================================================================
setlocal

set "MYSQL_BIN=C:\Program Files\MySQL\MySQL Server 8.4\bin"
set "BACKUP_DIR=C:\Degree\Degree3\2\310-2309_Database-System\Project\mysql-backup"
set "CNF=%BACKUP_DIR%\backup.cnf"
set "LOG=%BACKUP_DIR%\backup.log"
set "KEEP_DAYS=14"

if not exist "%BACKUP_DIR%" mkdir "%BACKUP_DIR%"

if not exist "%CNF%" (
  echo [%date% %time%] ERROR: missing %CNF% >> "%LOG%"
  echo ERROR: missing %CNF%
  exit /b 1
)

rem Timestamp in Gregorian calendar regardless of Windows language settings
for /f %%i in ('powershell -NoProfile -Command "[DateTime]::Now.ToString('yyyyMMdd_HHmmss',[Globalization.CultureInfo]::InvariantCulture)"') do set "STAMP=%%i"
set "OUT=%BACKUP_DIR%\project_archive_%STAMP%.sql"

rem --defaults-extra-file must be the first option
"%MYSQL_BIN%\mysqldump.exe" --defaults-extra-file="%CNF%" ^
  --single-transaction --no-tablespaces --triggers ^
  --set-gtid-purged=OFF --default-character-set=utf8mb4 ^
  --result-file="%OUT%" project_archive

if errorlevel 1 (
  if exist "%OUT%" del "%OUT%"
  echo [%date% %time%] ERROR: mysqldump failed >> "%LOG%"
  echo ERROR: mysqldump failed - see message above
  exit /b 1
)

echo [%date% %time%] OK: %OUT% >> "%LOG%"
echo OK: %OUT%

rem Delete backups older than KEEP_DAYS (no error if there is nothing to delete)
forfiles /p "%BACKUP_DIR%" /m project_archive_*.sql /d -%KEEP_DAYS% /c "cmd /c del @path" >nul 2>&1

endlocal
exit /b 0
