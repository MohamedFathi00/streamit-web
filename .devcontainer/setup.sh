#!/bin/bash
set -euo pipefail
echo "[setup] installing packages"
sudo apt-get update -qq
sudo DEBIAN_FRONTEND=noninteractive apt-get install -y -qq mariadb-server unzip jq >/dev/null

echo "[setup] downloading Streamit package"
curl -fsSL --retry 3 "https://api.pcloud.com/getpublinkdownload?code=XZS0Vw5ZvWUc7WWHrNHGwuD7uAR57V2hLs8y&fileid=82781335392" -o /tmp/dl.json
HOST="$(jq -r '.hosts[0]' /tmp/dl.json)"
P="$(jq -r '.path' /tmp/dl.json)"
curl -fsSL --retry 3 "https://${HOST}${P}" -o /tmp/outer.zip
unzip -q /tmp/outer.zip -d /tmp/outer
unzip -q "/tmp/outer/Streamit Script v2.0 (Unzip First)/streamit file v2.0.0.zip" -d "$HOME/app"
cp "/tmp/outer/Streamit Script v2.0 (Unzip First)/database/streamit.sql" "$HOME/streamit.sql"
APP="$HOME/app/streamit-laravel-web-v2.0.0"

echo "[setup] database"
sudo service mariadb start
sudo mysql <<'SQL'
CREATE DATABASE IF NOT EXISTS streamit CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS 'streamit'@'localhost' IDENTIFIED BY 'streamitpass';
CREATE USER IF NOT EXISTS 'streamit'@'127.0.0.1' IDENTIFIED BY 'streamitpass';
GRANT ALL PRIVILEGES ON streamit.* TO 'streamit'@'localhost';
GRANT ALL PRIVILEGES ON streamit.* TO 'streamit'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL
sudo mysql streamit < "$HOME/streamit.sql"

echo "[setup] writing .env"
mkdir -p "$APP/storage/framework/sessions" "$APP/storage/framework/views" "$APP/storage/framework/cache/data" "$APP/storage/logs" "$APP/storage/app/public" "$APP/bootstrap/cache"
touch "$APP/storage/installed"
cat > "$APP/.env" <<'ENV'
APP_NAME='Streamit'
APP_ENV=production
APP_KEY=base64:WWGFNrdt06ToNV1+aa5DJ1qQbd/Fvo6is3rDBt4GufQ=
APP_DEBUG=false
APP_URL=http://localhost:8000
MIX_ASSET_URL=http://localhost:8000
MIX_APP_URL=http://localhost:8000
MIX_PUBLIC_PATH=
IS_FAKE_DATA=false
IS_DUMMY_DATA=true
IS_DUMMY_DATA_IMAGE=true
IS_DEMO=false
TELESCOPE_PATH_LIVE=telescope
MEDIA_DISK=public
ACTIVE_STORAGE=local
USER_REGISTRATION=true
DB_CONNECTION=mysql
DB_HOST=127.0.0.1
DB_PORT=3306
DB_DATABASE=streamit
DB_USERNAME=streamit
DB_PASSWORD=streamitpass
BROADCAST_DRIVER=log
CACHE_DRIVER=file
FILESYSTEM_DISK=local
QUEUE_CONNECTION=sync
SESSION_DRIVER=file
SESSION_LIFETIME=120
LOG_CHANNEL=stderr
MAIL_MAILER=log
FACEBOOK_ACTIVE=false
GITHUB_ACTIVE=false
GOOGLE_ACTIVE=false
VIDEO_SECRET_KEY=test
VIDEO_MAX_AGE=84000
ENV
chmod -R 0777 "$APP/storage" "$APP/bootstrap/cache"
echo "[setup] done"
