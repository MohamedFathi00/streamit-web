#!/bin/bash
set -euo pipefail

APP_DIR=/var/www/html
cd "$APP_DIR"

PORT="${PORT:-10000}"
DB_NAME="${DB_DATABASE:-streamit}"
DB_USER="${DB_USERNAME:-streamit}"
DB_PASS="${DB_PASSWORD:-streamitpass}"
APP_URL="${APP_URL:-${RENDER_EXTERNAL_URL:-http://localhost:${PORT}}}"
APP_KEY="${APP_KEY:-base64:WWGFNrdt06ToNV1+aa5DJ1qQbd/Fvo6is3rDBt4GufQ=}"

echo "[boot] app=${APP_DIR} port=${PORT} url=${APP_URL}"

sed -ri "s/^Listen 80\$/Listen ${PORT}/" /etc/apache2/ports.conf
sed -ri "s/<VirtualHost \\*:80>/<VirtualHost *:${PORT}>/" /etc/apache2/sites-available/000-default.conf

mkdir -p storage/framework/sessions storage/framework/views storage/framework/cache/data \
         storage/logs storage/app/public bootstrap/cache
chown -R www-data:www-data storage bootstrap/cache
chmod -R 0775 storage bootstrap/cache
if [ ! -e public/storage ]; then ln -s ../storage/app/public public/storage; fi

DATADIR=/var/lib/mysql
mkdir -p /run/mysqld
if [ ! -d "$DATADIR/mysql" ]; then
  echo "[boot] initializing MariaDB data directory"
  rm -rf "${DATADIR:?}"/* || true
  mariadb-install-db --user=mysql --datadir="$DATADIR" \
      --auth-root-authentication-method=normal --skip-test-db >/tmp/mariadb-install.log 2>&1
fi
chown -R mysql:mysql "$DATADIR" /run/mysqld
mysqld_safe --skip-syslog >/tmp/mysqld.log 2>&1 &
for i in $(seq 1 90); do
  if mysqladmin --protocol=socket ping >/dev/null 2>&1; then echo "[boot] mariadb up after ${i}s"; break; fi
  sleep 1
done
mysqladmin --protocol=socket ping >/dev/null

mysql --protocol=socket -uroot <<SQL
CREATE DATABASE IF NOT EXISTS \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
CREATE USER IF NOT EXISTS '${DB_USER}'@'127.0.0.1' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'127.0.0.1';
FLUSH PRIVILEGES;
SQL

HAS_USERS="$(mysql --protocol=socket -uroot -N -B -e "SELECT COUNT(*) FROM information_schema.tables WHERE table_schema='${DB_NAME}' AND table_name='users'")"
if [ "$HAS_USERS" != "1" ]; then
  echo "[boot] importing Streamit demo database"
  mysql --protocol=socket -uroot "$DB_NAME" < /opt/streamit.sql
  echo "[boot] import finished"
fi

cat > "$APP_DIR/.env" <<ENVFILE
APP_NAME='Streamit'
APP_ENV=production
APP_KEY=${APP_KEY}
APP_DEBUG=${APP_DEBUG:-false}
APP_URL=${APP_URL}

MIX_ASSET_URL=${APP_URL}
MIX_APP_URL=${APP_URL}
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
DB_DATABASE=${DB_NAME}
DB_USERNAME=${DB_USER}
DB_PASSWORD=${DB_PASS}

BROADCAST_DRIVER=log
CACHE_DRIVER=file
FILESYSTEM_DISK=local
QUEUE_CONNECTION=sync
SESSION_DRIVER=file
SESSION_LIFETIME=120
SESSION_SECURE_COOKIE=true
LOG_CHANNEL=stderr

REDIS_HOST=127.0.0.1
REDIS_PASSWORD=null
REDIS_PORT=6379

MAIL_MAILER=log
MAIL_HOST=localhost
MAIL_PORT=1025
MAIL_USERNAME=null
MAIL_PASSWORD=null
MAIL_ENCRYPTION=null
MAIL_FROM_ADDRESS="hello@example.com"
MAIL_FROM_NAME="\${APP_NAME}"

AWS_ACCESS_KEY_ID=
AWS_SECRET_ACCESS_KEY=
AWS_DEFAULT_REGION=
AWS_BUCKET=
AWS_URL=
AWS_USE_PATH_STYLE_ENDPOINT=false

PUSHER_APP_ID=
PUSHER_APP_KEY=
PUSHER_APP_SECRET=
PUSHER_APP_CLUSTER=mt1
MIX_PUSHER_APP_KEY="\${PUSHER_APP_KEY}"
MIX_PUSHER_APP_CLUSTER="\${PUSHER_APP_CLUSTER}"

FACEBOOK_ACTIVE=false
FACEBOOK_CLIENT_ID=
FACEBOOK_CLIENT_SECRET=
FACEBOOK_REDIRECT=${APP_URL}/login/facebook/callback
GITHUB_ACTIVE=false
GITHUB_CLIENT_ID=
GITHUB_CLIENT_SECRET=
GITHUB_REDIRECT=${APP_URL}/login/github/callback
GOOGLE_ACTIVE=false
GOOGLE_CLIENT_ID=
GOOGLE_CLIENT_SECRET=
GOOGLE_REDIRECT_URI=${APP_URL}/login/google/callback

VIDEO_SECRET_KEY=test
VIDEO_MAX_AGE=84000

BUNNY_STORAGE_ZONE=
BUNNY_STORAGE_ACCESS_KEY=
BUNNY_API_KEY=
BUNNY_REGION=
BUNNY_PULL_ZONE=
BUNNY_ROOT=
BUNNY_STREAM_API_KEY=
BUNNY_VIDEO_KEY=
BUNNY_CDN_HOSTNAME=
BUNNY_STREAM_PULL_ZONE=
ENVFILE

chown www-data:www-data "$APP_DIR/.env"
chmod 640 "$APP_DIR/.env"

if [ -n "${ADMIN_PASSWORD:-}" ]; then
  echo "[boot] resetting admin password"
  NEWHASH="$(php -r 'echo password_hash(getenv("ADMIN_PASSWORD"), PASSWORD_BCRYPT);')"
  mysql --protocol=socket -uroot "$DB_NAME" -e "UPDATE users SET password='${NEWHASH}' WHERE email='admin@streamit.com';"
fi

php artisan config:clear >/dev/null 2>&1 || true
php artisan route:clear >/dev/null 2>&1 || true
php artisan view:clear >/dev/null 2>&1 || true

touch storage/installed
chown www-data:www-data storage/installed

echo "[boot] starting Apache on ${PORT}"
exec apache2-foreground
