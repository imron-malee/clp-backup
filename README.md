# clp-backup

CloudPanel auto backup script — backup all sites & databases to any cloud storage via rclone. Auto-detect sites from SQLite, supports multiple databases per site, configurable retention period.

## Features

- Auto-detect all sites and databases from CloudPanel SQLite
- Backup `/home/{user}/htdocs` per site user
- Export all databases per site user (`.sql.gz`)
- Upload to any rclone-supported storage (Google Drive, S3, B2, Dropbox, OneDrive, etc.)
- Auto purge old backups based on retention period
- Configurable exclude directories (vendor, node_modules, etc.)

## Requirements

- CloudPanel v2
- rclone (configured with any supported remote)
- sqlite3
- mysqldump

## Installation

### 1. Clone repo
```bash
git clone https://github.com/imron-malee/clp-backup.git
cd clp-backup
```

### 2. Run installer
```bash
bash install.sh
```

### 3. Edit config
```bash
nano /etc/clp-backup.conf
```

### 4. Setup rclone
```bash
rclone config
```

> For Google Drive: recommended scope is `drive.file` — rclone can only access files it created, limiting exposure if your token is compromised.

### 5. Test run
```bash
bash /usr/local/bin/clp-backup.sh
tail -f /var/log/clp-backup.log
```

### 6. Add cron (every 14 days at 02:00)
```bash
crontab -e
```
```
0 2 1,15 * * /usr/local/bin/clp-backup.sh
```

## Backup Structure
```
your-backup-folder/
└── 2026-03-24/
    └── 02.00/
        └── home/
            ├── site-user1/
            │   ├── files.tar.gz
            │   └── database_mydb.sql.gz
            └── site-user2/
                ├── files.tar.gz
                ├── database_db1.sql.gz
                └── database_db2.sql.gz
```

## Configuration

| Key | Default | Description |
|-----|---------|-------------|
| `REMOTE_BASE` | - | rclone remote and destination path |
| `RCLONE_CONF` | `/root/.config/rclone/rclone.conf` | Path to rclone config |
| `MYSQL_HOST` | `127.0.0.1` | MySQL host |
| `MYSQL_PORT` | `3306` | MySQL port |
| `MYSQL_USER` | `root` | MySQL user |
| `MYSQL_PASS` | - | MySQL password |
| `RETENTION_DAYS` | `90` | Days to keep backups |
| `EXCLUDE_DIRS` | `vendor,node_modules,storage/logs` | Dirs to exclude from files backup |
| `DB_SQ3` | `/home/clp/htdocs/app/data/db.sq3` | CloudPanel SQLite path |
| `TEMP_DIR` | `/tmp/clp-backup` | Temporary directory |
| `LOG_FILE` | `/var/log/clp-backup.log` | Log file path |

## Security

- For Google Drive: use scope `drive.file` to limit access to only files rclone created
- Keep `/etc/clp-backup.conf` permissions restricted:
```bash
  chmod 600 /etc/clp-backup.conf
```
- If credentials are compromised, revoke access immediately from your cloud provider's security settings

## License

MIT License — free to use, no warranty. See [LICENSE](LICENSE) for details.