#!/bin/bash

# ============================================================
# CloudPanel Auto Backup Script
# GitHub: https://github.com/imron-malee/clp-backup
# License: MIT
# ============================================================

# ===== Load Config =====
CONFIG_FILE="/etc/clp-backup.conf"

if [ ! -f "$CONFIG_FILE" ]; then
  echo "ERROR: Config file not found: $CONFIG_FILE"
  echo "Please copy clp-backup.conf.example to $CONFIG_FILE and configure it."
  exit 1
fi

source "$CONFIG_FILE"

# ===== Parse CLI Arguments =====
for ARG in "$@"; do
  case "$ARG" in
    --users=*)
      INCLUDE_USERS="${ARG#--users=}"
      ;;
  esac
done

# ===== Defaults =====
DB_SQ3="${DB_SQ3:-/home/clp/htdocs/app/data/db.sq3}"
RCLONE_CONF="${RCLONE_CONF:-/root/.config/rclone/rclone.conf}"
MYSQL_HOST="${MYSQL_HOST:-127.0.0.1}"
MYSQL_PORT="${MYSQL_PORT:-3306}"
MYSQL_USER="${MYSQL_USER:-root}"
TEMP_DIR="${TEMP_DIR:-/tmp/clp-backup}"
LOG_FILE="${LOG_FILE:-/var/log/clp-backup.log}"
RETENTION_DAYS="${RETENTION_DAYS:-90}"
EXCLUDE_DIRS="${EXCLUDE_DIRS:-vendor,node_modules,storage/logs}"
INCLUDE_USERS="${INCLUDE_USERS:-}"

DATE=$(date +%Y-%m-%d)
TIME_SLOT=$(date +%H.%M)
RUN_LOG_DIR="/var/log/clp-backup"
RUN_LOG="$RUN_LOG_DIR/backup-${DATE}-${TIME_SLOT}.log"
mkdir -p "$RUN_LOG_DIR"

# ============================================================

log() {
  echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE" >> "$RUN_LOG"
}

check_requirements() {
  local MISSING=0
  for CMD in sqlite3 mysqldump tar rclone gzip; do
    if ! command -v "$CMD" &>/dev/null; then
      echo "ERROR: Required command not found: $CMD"
      MISSING=1
    fi
  done
  [ $MISSING -eq 1 ] && exit 1
}

purge_old_backups() {
  log "Checking old backups to purge ..."
  rclone lsd "$REMOTE_BASE" --config "$RCLONE_CONF" 2>/dev/null | \
  awk '{print $NF}' | while read -r DIR; do
    DIR_DATE=$(echo "$DIR" | grep -oP '^\d{4}-\d{2}-\d{2}')
    if [ -n "$DIR_DATE" ]; then
      DIR_TS=$(date -d "$DIR_DATE" +%s 2>/dev/null)
      CUTOFF_TS=$(date -d "-${RETENTION_DAYS} days" +%s)
      if [ "$DIR_TS" -lt "$CUTOFF_TS" ]; then
        log "Purging old backup: $DIR"
        rclone purge "$REMOTE_BASE/$DIR" \
          --config "$RCLONE_CONF" >> "$LOG_FILE" 2>&1
      fi
    fi
  done
}

# ============================================================
# MAIN
# ============================================================
check_requirements

log "=========================================="
log "Backup Job Started: $(date '+%Y-%m-%d %H:%M:%S')"
log "=========================================="

mkdir -p "$TEMP_DIR"

if [ -n "$INCLUDE_USERS" ]; then
  USERS=$(echo "$INCLUDE_USERS" | tr ',' '\n')
else
  USERS=$(sqlite3 "$DB_SQ3" "
    SELECT DISTINCT user FROM site
    WHERE user NOT IN ('clp','mysql')
    ORDER BY user;
  ")
fi

for SITE_USER in $USERS; do

  VALID=$(sqlite3 "$DB_SQ3" "SELECT COUNT(*) FROM site WHERE user='$SITE_USER';")
  if [ "$VALID" -eq 0 ]; then
    log "ERROR: Site user not found in CloudPanel: $SITE_USER — skipping"
    continue
  fi

  SITE_TEMP="$TEMP_DIR/$SITE_USER"
  mkdir -p "$SITE_TEMP"
  REMOTE_PATH="$REMOTE_BASE/$DATE/$TIME_SLOT/home/$SITE_USER"

  log "=========================================="
  log "Processing user: $SITE_USER"
  log "=========================================="

  # --- Backup Files ---
  HTDOCS="/home/$SITE_USER/htdocs"
  if [ -d "$HTDOCS" ]; then
    log "Compressing: $HTDOCS"

    EXCLUDES=""
    IFS=',' read -ra EXCLUDE_LIST <<< "$EXCLUDE_DIRS"
    for EXCL in "${EXCLUDE_LIST[@]}"; do
      EXCLUDES="$EXCLUDES --exclude=*/${EXCL}/*"
    done

    tar -czf "$SITE_TEMP/files.tar.gz" \
      $EXCLUDES \
      -C "/home/$SITE_USER" "htdocs" \
      >> "$LOG_FILE" 2>&1

    if [ $? -eq 0 ]; then
      log "Files OK: $(du -sh "$SITE_TEMP/files.tar.gz" | cut -f1)"
    else
      log "ERROR: Failed to compress files for $SITE_USER"
    fi
  else
    log "WARNING: $HTDOCS not found"
  fi

  # --- Export all DBs ---
  DBS=$(sqlite3 "$DB_SQ3" "
    SELECT d.name FROM database d
    JOIN site s ON s.id = d.site_id
    WHERE s.user = '$SITE_USER';
  ")

  for DB_NAME in $DBS; do
    log "Exporting DB: $DB_NAME"
    mysqldump \
      -h "$MYSQL_HOST" \
      -P "$MYSQL_PORT" \
      -u "$MYSQL_USER" \
      -p"$MYSQL_PASS" \
      --single-transaction \
      --routines \
      --triggers \
      "$DB_NAME" 2>>"$LOG_FILE" | gzip > "$SITE_TEMP/database_${DB_NAME}.sql.gz"

    if [ ${PIPESTATUS[0]} -eq 0 ]; then
      log "DB OK: $DB_NAME ($(du -sh "$SITE_TEMP/database_${DB_NAME}.sql.gz" | cut -f1))"
    else
      log "ERROR: Failed to export DB $DB_NAME"
    fi
  done

  # --- Upload ---
  log "Uploading to: $REMOTE_PATH"
  rclone copy "$SITE_TEMP" "$REMOTE_PATH" \
    --config "$RCLONE_CONF" \
    >> "$LOG_FILE" 2>&1

  if [ $? -eq 0 ]; then
    log "Upload OK: $SITE_USER"
  else
    log "ERROR: Upload failed for $SITE_USER"
  fi

  rm -rf "$SITE_TEMP"

done

purge_old_backups
rm -rf "$TEMP_DIR"

log "=========================================="
log "Backup Job Finished: $(date '+%Y-%m-%d %H:%M:%S')"
log "=========================================="

rclone copy "$RUN_LOG" "$REMOTE_BASE/$DATE/$TIME_SLOT/" \
  --config "$RCLONE_CONF" >> "$LOG_FILE" 2>&1