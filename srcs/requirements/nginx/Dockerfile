# Base image, pinned to Debian Bookworm.
FROM debian:bookworm

# 1st layer - Installing Nginx and OpenSSL, then cleaning up apt cache to reduce image size
# openssl - a toolkit for TLS. Its "openssl" command is used by generate_ssl.sh to create the private key and the self-signed certificate.
# gettext-base - provides "envsubst", used to fill ${DOMAIN_NAME} in the NGINX config template.
# ca-certificates: the list of trusted certificate authorities [OPT - no outgoing HTTPS calls] 
RUN apt-get update && apt-get install -y \
    nginx \
    openssl \
    gettext-base \
    ca-certificates \
    && rm -rf /var/lib/apt/lists/*

# 2nd layer - Ensuring nginx runs as the www-data user and group with the correct UID and GID for compatibility with other services
# Files in the shared volume store numeric IDs, not names.
# WordPress (PHP-FPM) writes files as www-data, and NGINX must read them as the same ID, otherwise it gets "permission denied" even though both call the user www-data.
# Debian reserves UID/GID 33 for www-data, so it's a safeguard to the default values (Alpine uses 82, for example)
RUN usermod -u 33 www-data && groupmod -g 33 www-data

# 3rd layer - Creating SSL certificate folder where generate_ssl.sh writes the certificate and private key (as root, at container start, using openssl)
# nginx then reads both from this folder when it loads the config.
RUN mkdir -p /etc/nginx/ssl

# 4th layer - Replacing the Nginx configuration file into the container
COPY conf/nginx.conf /etc/nginx/nginx.conf.template

# 5th layer - placing the script into the folder with local programs to be executed directly later (with no PATH)
COPY tools/generate_ssl.sh /usr/local/bin/

# 6th layer - Making the SSL generation script executable
RUN chmod +x /usr/local/bin/*.sh

# Documents the port
EXPOSE 443

# Runs the script
ENTRYPOINT ["generate_ssl.sh"]
