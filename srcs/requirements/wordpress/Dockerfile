# base image, pinned, no latest version
FROM debian:bookworm

# 1st layer - Installing necessary packages for WordPress and cleaning up apt cache to reduce image size
# ca-certificates: the list of trusted certificate authorities to verify the identity of HTTPS sites
# fpm - PHP FastCGI Process Manager for handling PHP requests
# mysql - PHP extension to talk to the database
# cli - Command-line interface for PHP to run scripts
# curl - PHP extension for making HTTP requests (API calls, etc.)
# gd - PHP extension for uploaded image processing (resizing, cropping, etc.)
# mbstring - PHP extension for multibyte string handling (emoji, non-Latin alphabets, etc.)
# xml - PHP extension for XML handling (RSS feeds, sitemaps, import/export files, many plugin APIs)
# soap - PHP extension for SOAP support [OPT: payment, shipping, enterprise APIs]
# intl - PHP extension for internationalization (locale-aware formatting, mostly for multilingual sites)
# zip - PHP extension for ZIP file handling
# wget - Utility for downloading files from the web
# unzip - Utility for extracting ZIP files [OPT: zip can unzip as well]
# we use mkdir to create a support folder for the daemon to start, unlike we use WORKDIR for the application to run commands
RUN apt-get update && apt-get install -y \
    ca-certificates \
    php8.2-fpm \
    php8.2-mysql \
    php8.2-cli \
    php8.2-curl \
    php8.2-gd \
    php8.2-mbstring \
    php8.2-xml \
    php8.2-soap \
    php8.2-intl \
    php8.2-zip \
    wget \
    unzip \
    && mkdir -p /run/php \
    && rm -rf /var/lib/apt/lists/*

# Setting WP-CLI version as a build argument for flexibility in specifying the version during the build process
ARG WP_CLI_VERSION=2.12.0

# 2nd layer - Downloading WP-CLI (WordPress Command Line Interface) and making it executable
# We need it to automate the setup without a browser: download WP, create wp-config.php, install the site and create the two users (see setup-wp.sh).
# -q stands for "quiet"; -O stands for the output file
# php wp --info is a test during the build, so that it can fail before runtime
RUN wget -q "https://github.com/wp-cli/wp-cli/releases/download/v${WP_CLI_VERSION}/wp-cli-${WP_CLI_VERSION}.phar" \
      -O /usr/local/bin/wp \
    && chmod +x /usr/local/bin/wp \
    && php /usr/local/bin/wp --info

# 3rd layer - Creating WordPress directory
WORKDIR /var/www/html

# 4th layer - Overrides the default WordPress configuration file for PHP-FPM provided by base image package
COPY conf/www.conf /etc/php/8.2/fpm/pool.d/

# 5th layer - Copying the WordPress setup script into the container and making it executable
COPY tools/setup-wp.sh /usr/local/bin/setup-wp.sh

# 6th layer - Making the WordPress setup script executable
RUN chmod +x /usr/local/bin/setup-wp.sh

# Exposing the default port for PHP-FPM (internally only)
EXPOSE 9000

# Setting the entrypoint to the WordPress setup script, which will run when the container starts
ENTRYPOINT ["setup-wp.sh"]