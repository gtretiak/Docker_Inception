#!/bin/bash

# Entrypoint of the container (runs every time the container starts)

# "set" is bash built-in; with -e aborts on errors and forces to stop the container's main process and start again.
# This allows to prevent carrying on with failures
set -e

# ':' is a shell command that allows to check (without running the value as a command) the existence of variables and exit if they are not set
: "${MYSQL_DATABASE:?MYSQL_DATABASE is required}"
: "${MYSQL_USER:?MYSQL_USER is required}"
: "${MYSQL_PASSWORD_FILE:?MYSQL_PASSWORD_FILE is required}"
: "${MYSQL_ROOT_PASSWORD_FILE:?MYSQL_ROOT_PASSWORD_FILE is required}"

# if a secret file is present and not empty, output it (fi closes if)
read_secret() {
    if [ ! -s "$1" ]; then
        echo "Missing or empty secret file: $1" >&2
        exit 1
    fi
    cat "$1"
}

# Read Docker secrets from their mounted files.
MYSQL_PASSWORD=$(read_secret "$MYSQL_PASSWORD_FILE")
MYSQL_ROOT_PASSWORD=$(read_secret "$MYSQL_ROOT_PASSWORD_FILE")

# "identifier" is the SQL name of an object (runs twice: with the database name, then with the user name; esac closes case)
for identifier in "$MYSQL_DATABASE" "$MYSQL_USER"; do
    case "$identifier" in
        *[!A-Za-z0-9_]*|'')
            echo "MYSQL_DATABASE and MYSQL_USER may contain only letters, digits, and underscores." >&2
            exit 1
            ;;
    esac
done

# to follow the SQL syntax we have to replace ' with ''
MYSQL_PASSWORD_SQL=$(printf '%s' "$MYSQL_PASSWORD" | sed "s/'/''/g")
MYSQL_ROOT_PASSWORD_SQL=$(printf '%s' "$MYSQL_ROOT_PASSWORD" | sed "s/'/''/g")

DATADIR=/var/lib/mysql
SOCKET=/run/mysqld/mysqld.sock

# creating two directories
mkdir -p "$DATADIR" /run/mysqld

# Initialize system tables only when this data directory has not been initialized and keeping it further.
# Recursively (-R) changing the owner (user:group - both "mysql" which is the server's account) for the server to write to the volume folder on the host which belongs to root.
if [ ! -d "$DATADIR/mysql" ]; then
    chown -R mysql:mysql "$DATADIR" /run/mysqld
    mariadb-install-db --user=mysql --datadir="$DATADIR"
fi
# safety measure if the data already exists
chown mysql:mysql "$DATADIR" /run/mysqld

# A temporary server with networking disabled (nobody from another container can connect while it is unprotected) for first-time database provisioning.
# To create the database and users we must send SQL to a running server, but the real one must be started last, with exec, so it becomes PID 1.
# "&" runs it in the background so the script can continue.
# $! is the PID (process number) of the last background command; we keep it to check on the process and to wait for it later.
mariadbd --user=mysql --datadir="$DATADIR" --socket="$SOCKET" --skip-networking &
server_pid=$!

attempt=0
# Wait for the temporary server's local socket to respond on silent request "Are you alive?" until the number of attempts is greater than or equal 60 or the server has died
until mariadb-admin --socket="$SOCKET" ping --silent >/dev/null 2>&1; do
    attempt=$((attempt + 1))
    if [ "$attempt" -ge 60 ] || ! kill -0 "$server_pid" 2>/dev/null; then
        echo "Temporary MariaDB server failed to start." >&2
        exit 1
    fi
    sleep 1
done

# using simple SELECT 1 query to test the connection. If it failed, then it's the first connection and no password of root has been set yet
# Success means the password has been set before, so we can proceed with the existing one
if mariadb --socket="$SOCKET" --user=root --execute='SELECT 1' >/dev/null 2>&1; then
    mariadb_args=(--socket="$SOCKET" --user=root)
else
    mariadb_args=(--socket="$SOCKET" --user=root --password="$MYSQL_ROOT_PASSWORD")
fi

# [@] expands all the arguments, not just the first word and process the list of SQL statements:
# SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES' sets backslash as a normal character, so only the quote needs escaping
# CREATE DATABASE IF NOT EXISTS - creates the WordPress database
# CREATE USER IF NOT EXISTS - creates a user, where '%' means "may connect from any host", i.e. from the WordPress container
# ALTER USER - sets the password again at every start, so a changed secret takes effect (makes the script repeatable)
# GRANT ALL PRIVILEGES ON - gives full rights on database
# ALTER USER 'root'@'localhost' - protects root with a password
# FLUSH PRIVILEGES - reloads the permission tables
mariadb "${mariadb_args[@]}" <<EOF
# Escape password quotes above and disable backslash escapes for predictable SQL literals.
SET SESSION sql_mode = 'NO_BACKSLASH_ESCAPES';
CREATE DATABASE IF NOT EXISTS \`${MYSQL_DATABASE}\`;
CREATE USER IF NOT EXISTS '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASSWORD_SQL}';
ALTER USER '${MYSQL_USER}'@'%' IDENTIFIED BY '${MYSQL_PASSWORD_SQL}';
GRANT ALL PRIVILEGES ON \`${MYSQL_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
ALTER USER 'root'@'localhost' IDENTIFIED BY '${MYSQL_ROOT_PASSWORD_SQL}';
FLUSH PRIVILEGES;
EOF

# Stopping the temp server
mariadb-admin --socket="$SOCKET" --user=root --password="$MYSQL_ROOT_PASSWORD" shutdown
wait "$server_pid"

# Replace the temporary server with MariaDB listening on the configured network port.
exec mariadbd --user=mysql --datadir="$DATADIR" --socket="$SOCKET"
