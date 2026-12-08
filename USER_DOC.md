# User Documentation

This guide is for end users and administrators of the Inception stack.

## 1. What services are provided

1) NGINX - Web server. Encrypts traffic (HTTPS, TLS 1.2/1.3) and forwards requests to WordPress | Reachable from outside, port 443 only
2) WordPress + PHP-FPM - The website and its administration panel | Not reachable from outside (internal only)
3) MariaDB - Database storing the site's posts, pages, users, and settings | Not reachable from outside (internal only)

Data is kept in two persistent volumes (database and website files), stored on the host in `/home/gtretiak/data/`. They survive container restarts and `make down`.

## 2. Start and stop

All commands are run from the root of the repository.

- Build and start everything | `make`
- Stop and remove the containers (data is kept) | `make down`
- Pause the containers without removing them | `make stop`
- Resume paused containers | `make start`
- Remove containers, images, and volumes (data on disk is kept) | `make clean`
- Full reset: also delete all data (irreversible) | `make fclean`

First-time setup: your host must resolve the domain. Add this line to `/etc/hosts` (root required):

```
127.0.0.1   gtretiak.42.fr
```

## 3. Access the website and the administration panel

- **Website:** https://gtretiak.42.fr
- **Administration panel:** https://gtretiak.42.fr/wp-admin

The certificate is self-signed, so the browser shows a security warning the first time. Choose "Advanced" and proceed: this is expected. Plain `http://` (port 80) is not served.

## 4. Locate and manage credentials

- Database password, database root password, WordPress passwords | `secrets/` (one file per secret)
- Non-sensitive settings: domain, database name, usernames, emails | `srcs/.env` 

- These files are local only and git-ignored. Never commit them or share them.
- The WordPress administrator username does not contain "admin" or "administrator", and there is a second regular user. Both usernames are in `srcs/.env`.
- To change a password: edit the file in `secrets/`, then either change it from the WordPress panel (Users > Profile) for WordPress accounts, or run `make fclean && make` to rebuild from scratch (this deletes all data, so only do it on a fresh installation).

## 5. Check that the services are running

1. **Containers mariadb and wordpress should be healthy:**
   ```
   docker compose -f srcs/docker-compose.yml ps
   ```
   `nginx`, `wordpress`, and `mariadb` should all be `Up`.

2. **Website responds:**
   ```
   curl -k -I https://gtretiak.42.fr
   ```
   Expect `HTTP/2 200` (or a 301/302 redirect). The `-k` flag accepts the self-signed certificate.

3. **Old protocols/HTTP refused:**
   ```
   curl -I http://gtretiak.42.fr        # should fail to connect
   ```

4. **Logs, if something looks wrong:**
   ```
   docker logs nginx
   docker logs wordpress
   docker logs mariadb
   ```

5. **Log in** to `/wp-admin` with both users to confirm that WordPress and the database are talking to each other.

## 6. Troubleshooting

- If your browser cannot find `gtretiak.42.fr`, check the missing line in `/etc/hosts` 
- If you see "Error establishing a database connection", MariaDB is not up yet or the credentials differ; check `docker logs mariadb` and wait a few seconds
- If a container keeps restarting, read its logs with `docker logs <name>`
- If you see that Port 443 already in use, stop the other service using it on the host