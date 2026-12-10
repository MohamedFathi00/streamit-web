FROM php:8.3-apache

ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update && apt-get install -y --no-install-recommends \
      mariadb-server mariadb-client jq curl unzip ca-certificates \
      libicu-dev libzip-dev libpng-dev libjpeg62-turbo-dev libfreetype6-dev \
      libonig-dev libxml2-dev libsodium-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg \
    && docker-php-ext-install -j"$(nproc)" pdo_mysql mysqli gd zip intl bcmath exif opcache pcntl \
    && a2enmod rewrite headers expires \
    && rm -rf /var/lib/apt/lists/* /var/www/html/*

# ---- Fetch the Streamit v2.0 package from the owner's pCloud public link and lay out the Laravel app
RUN set -eux; \
    mkdir -p /tmp/dl; \
    curl -fsSL --retry 3 --retry-delay 3 \
      "https://api.pcloud.com/getpublinkdownload?code=XZS0Vw5ZvWUc7WWHrNHGwuD7uAR57V2hLs8y&fileid=82781335392" \
      -o /tmp/dl/dl.json; \
    HOST="$(jq -r '.hosts[0]' /tmp/dl/dl.json)"; \
    URLPATH="$(jq -r '.path' /tmp/dl/dl.json)"; \
    test "$HOST" != "null" -a -n "$HOST"; \
    echo "downloading from $HOST"; \
    curl -fsSL --retry 3 --retry-delay 3 "https://${HOST}${URLPATH}" -o /tmp/dl/outer.zip; \
    unzip -q /tmp/dl/outer.zip -d /tmp/dl/outer; \
    unzip -q "/tmp/dl/outer/Streamit Script v2.0 (Unzip First)/streamit file v2.0.0.zip" -d /tmp/dl/app; \
    cp -a /tmp/dl/app/streamit-laravel-web-v2.0.0/. /var/www/html/; \
    cp "/tmp/dl/outer/Streamit Script v2.0 (Unzip First)/database/streamit.sql" /opt/streamit.sql; \
    rm -rf /tmp/dl; \
    mkdir -p /var/www/html/storage/framework/sessions /var/www/html/storage/framework/views \
             /var/www/html/storage/framework/cache/data /var/www/html/storage/logs \
             /var/www/html/storage/app/public /var/www/html/bootstrap/cache

COPY apache-laravel.conf /etc/apache2/conf-available/laravel.conf
COPY php-app.ini /usr/local/etc/php/conf.d/zz-app.ini
COPY my.cnf /etc/mysql/conf.d/zz-tuning.cnf
COPY entrypoint.sh /usr/local/bin/entrypoint.sh

RUN set -eux; \
    a2enconf laravel; \
    sed -ri 's#DocumentRoot /var/www/html$#DocumentRoot /var/www/html/public#' /etc/apache2/sites-available/000-default.conf; \
    sed -ri "s/protected \\\$proxies;/protected \\\$proxies = '*';/" /var/www/html/app/Http/Middleware/TrustProxies.php; \
    grep -q "proxies = '\*'" /var/www/html/app/Http/Middleware/TrustProxies.php; \
    chmod +x /usr/local/bin/entrypoint.sh

EXPOSE 10000
CMD ["/usr/local/bin/entrypoint.sh"]
