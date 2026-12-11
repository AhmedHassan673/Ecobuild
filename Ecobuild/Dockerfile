FROM php:8.3-apache

# Install PHP MySQL extension
RUN docker-php-ext-install pdo pdo_mysql

# Enable Apache rewrite module
RUN a2enmod rewrite

# Copy PHP backend files
COPY php/ /var/www/html/

# Set Apache working directory
WORKDIR /var/www/html

EXPOSE 80
