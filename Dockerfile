# Use the official PHP image with Apache. PHP 8.3 satisfies the app's PHP 8.1+ requirement.
FROM public.ecr.aws/docker/library/php:8.3-apache-bookworm

# Install the PDO driver required for MySQL connectivity.
RUN docker-php-ext-install -j"$(nproc)" pdo_mysql

# Apply conservative PHP defaults suitable for a small production deployment.
COPY docker/php.ini /usr/local/etc/php/conf.d/zzz-task-manager.ini

# Reduce Apache information disclosure and disable directory listings.
COPY docker/apache-hardening.conf /etc/apache2/conf-available/task-manager-hardening.conf
RUN a2enconf task-manager-hardening \
    && apache2ctl configtest

# The supplied application entry point is app/index.php, so its contents
# become the Apache document root inside the container.
WORKDIR /var/www/html
COPY --chown=www-data:www-data app/ ./

EXPOSE 80

# The endpoint returns HTTP 200 only when PHP can connect to MySQL.
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD php -r '$response = @file_get_contents("http://127.0.0.1/health.php"); exit($response === false ? 1 : 0);'
