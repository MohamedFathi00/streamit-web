#!/bin/bash
set -uo pipefail
APP="$HOME/app/streamit-laravel-web-v2.0.0"
sudo service mariadb start >/dev/null 2>&1 || true
if ! pgrep -f "php -S 0.0.0.0:8000" >/dev/null; then
  cd "$APP"
  nohup php -S 0.0.0.0:8000 server.php > "$HOME/php-server.log" 2>&1 &
fi
echo "[start] server up"
