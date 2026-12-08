#!/bin/bash
set -e # Abort on errors

# Do nothing with ':' shell command (without running the value as a command) and assign the domain name if it's not assigned yet.
: "${DOMAIN_NAME:=localhost}"

# Generate SSL certificate if it doesn't live inside the container's filesystem
if [ ! -f /etc/nginx/ssl/nginx.crt ]; then
    echo "Generating self-signed SSL certificate for ${DOMAIN_NAME}..."

    # req means request
    # -x509 means a new self-signed cert
    # -nodes means no passphrase on the key
    # -days 365 means valid 365 days
    # -newkey rsa:2048 means 2048-bit RSA private key
    # -keyout shows where to write key,
    # -out shows where to write cert
    # -subj is a certificate identity
    # -addext subjectAltName=DNS means alternative name
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/nginx.key \
        -out /etc/nginx/ssl/nginx.crt \
        -subj "/C=US/ST=State/L=City/O=Organization/CN=${DOMAIN_NAME}" \
        -addext "subjectAltName=DNS:${DOMAIN_NAME}"

    chmod 600 /etc/nginx/ssl/nginx.key # Key must stay private (only readable by owner who created a file - root)
    chmod 644 /etc/nginx/ssl/nginx.crt # Cert is public

    echo "SSL certificate generated at /etc/nginx/ssl/"
else
    echo "SSL certificate already exists. Skipping generation."
fi

# Replace DOMAIN_NAME in nginx configuration template
# envsubst reads text from the template, replaces ${DOMAIN_NAME} with the value of it (set by docker compose from .env), and writes the result to nginx.conf
envsubst '${DOMAIN_NAME}' < /etc/nginx/nginx.conf.template > /etc/nginx/nginx.conf

# Test (-t) nginx configuration before starting
echo "Testing nginx configuration..."
nginx -t
echo "Nginx configuration test passed."

# Start nginx in foreground (PID 1)
# By default NGINX "daemonizes": the first process starts a copy in the background and exits, which would end PID 1 and stop the container
# "daemon off" keeps NGINX in the foreground. "exec" replaces the shell with NGINX so it becomes PID 1 and receives docker's stop signals.
echo "Starting Nginx..."
exec nginx -g "daemon off;"
