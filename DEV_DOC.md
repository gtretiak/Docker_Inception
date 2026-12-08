# Developer Documentation

## 1. Set up the environment from scratch

### Prerequisites

- A Linux virtual machine (Debian recommended)
- Docker Engine and the Docker Compose plugin (`docker compose version` must work)
- `make` and `git`
- Your user in the `docker` group (or use `sudo`)

### Repository layout

```
.
├── Makefile
├── README.md / USER_DOC.md / DEV_DOC.md
├── .gitignore # must list srcs/.env and secrets/
├── secrets/ # git-ignored
│   ├── wp_credentials_admin.txt # WordPress administrator password
│   ├── wp_credentials_user.txt # password of the WordPress user
│   ├── db_password.txt # MariaDB password of the WordPress DB user
│   └── db_root_password.txt # MariaDB root password
└── srcs/
    ├── docker-compose.yml
    ├── .env # git-ignored
    └── requirements/
        ├── mariadb/   (Dockerfile, .dockerignore, conf/, tools/)
        ├── nginx/     (Dockerfile, .dockerignore, conf/, tools/)
        └── wordpress/ (Dockerfile, .dockerignore, conf/, tools/)
```

### Configuration files

1. **Hosts entry** (root): `127.0.0.1 gtretiak.42.fr` in `/etc/hosts`.
2. **`srcs/.env`** (non-sensitive variables): copy srcs/.env.example
3. **`secrets/*.txt`**: one password per file, value only, no trailing spaces. Create them manually; they are never committed.
4. Make sure `.gitignore` contains `srcs/.env` and `secrets/` **before the first commit**.

Secrets are declared in `docker-compose.yml` and appear in containers as files under `/run/secrets/<secret_name>`. Scripts read them, e.g. `DB_PASS=$(cat /run/secrets/db_password)`.

## 2. Build and launch
Run Make commands from the repository root. The Makefile reads `LOGIN` from `srcs/.env` and passes it to Docker Compose. It determines the host data directory `/home/<login>/data`.

### Makefile targets

1) `make` / `make all` / `make up` - Creates the host data directories (`/home/<login>/data/mariadb` and `/home/<login>/data/wordpress`), builds the images, starts the stack in the background (detached mode). Underlying command: `mkdir -p "/home/<login>/data/mariadb" "/home/<login>/data/wordpress"` then `docker compose --env-file srcs/.env -f srcs/docker-compose.yml up -d --build`
2) `make build` - Builds the service images without starting the containers. Underlying command: `docker compose --env-file srcs/.env -f srcs/docker-compose.yml build`
3) `make stop` - Stops containers without removing them. Underlying command: `docker compose --env-file srcs/.env -f srcs/docker-compose.yml stop`
4) `make start` - Restarts existing stopped containers without rebuilding. Underlying command: `docker compose --env-file srcs/.env -f srcs/docker-compose.yml start`
5) `make down` - Stops and removes containers and network; volumes and persistent data are kept. Underlying command: `docker compose --env-file srcs/.env -f srcs/docker-compose.yml down`
6) `make clean` - Removes containers, network, volumes, and the project's images. The host data directories are kept. Underlying command: `docker compose --env-file srcs/.env -f srcs/docker-compose.yml down --rmi all --volumes`
7) `make fclean` - `clean` plus irreversibly deletes the persisted data on the host (`/home/<login>/data/mariadb` and `/home/<login>/data/wordpress`). Underlying command: `clean`, then `sudo rm -rf -- /home/<login>/data/mariadb /home/<login>/data/wordpress`
8) `make re` - Full rebuild from zero. Underlying command: `fclean` then `all`

## 3. Useful commands

**Containers**
```
docker compose -f srcs/docker-compose.yml ps          # status
docker compose -f srcs/docker-compose.yml logs -f     # follow logs
docker logs <container>                               # logs of one container
docker exec -it mariadb bash                          # shell inside a container
docker exec -it wordpress wp --info --allow-root      # example: run WP-CLI
docker restart <container>
docker kill <container>                               # test the restart policy
```

**Images, volumes, networks**
```
docker images
docker volume ls
docker volume inspect <volume>                        # shows driver_opts and device path
docker network ls
docker network inspect inception
```

**Checks**
```
docker exec -it mariadb mariadb -u root -p                  # open the DB shell
> SHOW DATABASES;
> SELECT user, host FROM mysql.user;
openssl s_client -connect gtretiak.42.fr:443 -tls1_2        # works
openssl s_client -connect gtretiak.42.fr:443 -tls1_1        # must fail
docker exec wordpress cat /proc/1/cmdline | tr '\0' ' '     # PID 1 must be php-fpm
```

## 4. Where data is stored and how it persists

1) WordPress database (`mariadb_data`) is stored in `/home/gtretiak/data/mariadb` and mounted in mariadb: `/var/lib/mysql`
2) Website files (WP core, themes, uploads) (`wordpress_data`) are stored in `/home/gtretiak/data/wordpress` and mounted in wordpress and nginx: `/var/www/html`

- The volumes are **Docker named volumes** using the `local` driver with `driver_opts` (`type: none`, `o: bind`, `device: /home/gtretiak/data/...`). They are not bind mounts declared in the services. The host directories must exist before `up` (the Makefile creates them).
- Data survives `make down`, `make stop`, container crashes, and rebuilds of images. It is removed only by `make fclean` (or by manually deleting the directories).
- Initialization scripts (`tools/*.sh`) are written to be idempotent: MariaDB initializes the data directory only if it is empty, and the WordPress script runs `wp core install` only if WordPress is not yet installed. That is why restarts do not wipe or duplicate anything.

## 5. Development rules to keep in mind

- Pin base image versions (`debian:bookworm`, never `latest`).
- Each service runs in the foreground as PID 1: entrypoint scripts end with `exec`. No `tail -f`, `sleep infinity`, `while true`, or `bash` as main process.
- No passwords in Dockerfiles, scripts, or Git. Use `.env` for settings and secrets for passwords.
- No `network_mode: host`, `links:`, or `--link`; the `networks:` section is mandatory.
- Only NGINX publishes a port: `443:443`, where the first one is the host port, and the second one is the container port
- After editing a Dockerfile or script, rebuild with `docker compose -f srcs/docker-compose.yml up -d --build <service>`. After editing config copied into the image, a rebuild is required too.

### Why these restrictions and design choices matter

**1. User-defined bridge network instead of host networking**

- `network_mode: host` makes a container share the VM's network namespace. It removes normal network isolation and port-mapping behaviour.
- A user-defined bridge network provides private container networking, service-name DNS and controlled external access.
- In this project, WordPress connects to MariaDB using the hostname `mariadb`, while NGINX connects to WordPress using `wordpress`.
- Only NGINX publishes port 443. The application and database services remain internal.

**2. Service-name DNS instead of `links`**

- `links` is a legacy Compose mechanism and is unnecessary for services connected to the same user-defined network.
- Docker's embedded DNS resolves Compose service names automatically.
- This makes the configuration simpler and avoids maintaining explicit container links.

**3. `exec` instead of artificial keep-alive commands**

- Docker monitors the container's main process (PID 1). When that process exits, the container stops.
- An entrypoint script should perform initialization and then use `exec` to replace itself with the actual service process.
- This allows the service to become PID 1 and receive Docker's stop signals directly.
- `tail -f /dev/null`, `sleep infinity`, and `while true` loops do not run the application. They can keep an otherwise failed container alive and conceal startup problems.

**4. Shell versus service process**

- `sh` and `bash` are command interpreters and are appropriate for initialization scripts.
- They should not be used as artificial long-running container processes.
- The entrypoint should finish by executing the actual service, for example `exec php-fpm -F` or the appropriate foreground command for the service.

**5. Why each container has one main responsibility**

- NGINX handles external HTTPS traffic and forwards PHP requests.
- WordPress/PHP-FPM handles application logic.
- MariaDB stores persistent application data.
- Keeping these responsibilities separate makes services easier to configure, rebuild, inspect and troubleshoot.

## 6. VM setup, remote access and verification

This section describes how to prepare a Debian virtual machine, access it from the host, transfer project files securely, and verify the infrastructure. It is intended as a practical reference for development and evaluation.

### 6.1. Prepare the virtual machine

1. Create a Debian virtual machine using VirtualBox or another hypervisor.
2. Allocate sufficient resources (for example, 2 CPU cores, 4 GB RAM and 20 GB disk space).
3. Create a regular user with a password and configure a root password if required by the installation.
4. Install the SSH server if remote terminal access is needed.
5. Update the system:

```bash
sudo apt update
sudo apt upgrade -y
```

6. Ensure the project data directory can be created under `/home/<login>/data`. The Makefile creates the required subdirectories when the stack starts.

#### VirtualBox network configuration

For a VM using NAT, configure port forwarding in VirtualBox:

| Name | Protocol | Host IP | Host Port | Guest Port |
|---|---|---|---:|---:|
| SSH | TCP | 127.0.0.1 | 2222 | 22 |
| HTTPS | TCP | 127.0.0.1 | 8443 | 443 |

These rules forward connections from the host to the corresponding ports inside the VM. They are independent of Docker's own port publishing.

The expected network path for HTTPS is:

```text
Host browser / curl
        |
        | 127.0.0.1:8443
        v
VirtualBox NAT port forwarding
        |
        | VM port 443
        v
Docker-published port 443
        |
        v
NGINX container
```

### 6.2. Install Docker (if it is not already installed)

The following instructions use Docker's official Debian repository.

Install the prerequisites:

```bash
sudo apt update
sudo apt install ca-certificates curl -y
```

Add Docker's official GPG key:

```bash
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/debian/gpg \
  -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
```

Add the Docker repository:

```bash
sudo tee /etc/apt/sources.list.d/docker.sources <<EOF
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $(. /etc/os-release && echo "$VERSION_CODENAME")
Components: stable
Architectures: $(dpkg --print-architecture)
Signed-By: /etc/apt/keyrings/docker.asc
EOF
```

Install Docker Engine, the CLI, containerd, Buildx and the Compose plugin:

```bash
sudo apt update
sudo apt install docker-ce docker-ce-cli containerd.io \
  docker-buildx-plugin docker-compose-plugin -y
```

Enable and start Docker:

```bash
sudo systemctl enable --now docker
```

Verify the installation:

```bash
sudo docker --version
sudo docker compose version
sudo systemctl status docker
```

Allow the current user to run Docker commands without `sudo`:

```bash
sudo usermod -aG docker "$USER"
```

Log out and log back in (or reconnect through SSH) for the group membership to take effect. Then verify:

```bash
groups
docker info
```

The `docker` group effectively grants root-level privileges on the VM. Only add trusted users to it.

### 6.3. Enable SSH access from the host

Install the SSH server if necessary:

```bash
sudo apt update
sudo apt install openssh-server -y
```

Enable and start it:

```bash
sudo systemctl enable --now ssh
```

Check its status and listening port:

```bash
sudo systemctl status ssh
sudo ss -tlnp | grep ':22'
```

From the host machine, connect to the VM using the VirtualBox forwarding rule:

```bash
ssh -p 2222 <VM_USER>@127.0.0.1
```

For example:

```bash
ssh -p 2222 gtretiak@127.0.0.1
```

The first connection normally asks you to verify the VM's SSH host key. Confirm the fingerprint through a trusted channel before accepting it.

#### Optional: SSH agent forwarding

If the host already has an SSH key loaded into its agent, agent forwarding can allow Git operations from inside the VM without copying the private key there.

Check the host's agent:

```bash
ssh-add -l
ssh-add -L
```

Connect with forwarding enabled:

```bash
ssh -A -p 2222 <VM_USER>@127.0.0.1
```

Inside the VM, test access to the relevant Git service:

```bash
ssh-add -l
ssh -T git@github.com
```

For a 42 Vogsphere repository, use the appropriate 42 Git endpoint:

```bash
ssh -T git@vogsphere.42porto.com
```

The exact endpoint and authentication requirements depend on the repository.

Agent forwarding is optional. Use it only when the VM is trusted, because processes running there may be able to request authentication operations from your forwarded agent. Never copy your private SSH key into the repository or commit it to Git.

If agent forwarding is unavailable, configure a separate SSH key on the VM or use the Git service's supported HTTPS authentication method.

### 6.4. Clone the repository and transfer local configuration files

Clone the repository from inside the VM:

```bash
git clone <REPOSITORY_URL>
cd 42-Inception
```

If the repository is private, make sure the VM has an appropriate authentication method configured (for example, agent forwarding or a dedicated SSH key).

If `.env` and `secrets/` already exist on the host machine, transfer them to the VM using `scp` over the SSH connection. Run these commands **on the host**, not inside the VM.

Copy the secrets directory:

```bash
scp -P 2222 -r secrets/ <VM_USER>@127.0.0.1:~/42-Inception/
```

Copy the environment file:

```bash
scp -P 2222 srcs/.env <VM_USER>@127.0.0.1:~/42-Inception/srcs/
```

For example:

```bash
scp -P 2222 -r secrets/ gtretiak@127.0.0.1:~/42-Inception/
scp -P 2222 srcs/.env gtretiak@127.0.0.1:~/42-Inception/srcs/
```

`scp` uses SSH encryption and authentication to transfer files. The uppercase `-P` specifies the SSH port.

On the VM, restrict access to the transferred credentials:

```bash
cd ~/42-Inception
chmod 700 secrets
chmod 600 secrets/*.txt
chmod 600 srcs/.env
```

Verify that all required files exist, but do not print their contents into shared logs or terminal recordings:

```bash
find secrets -maxdepth 1 -type f -printf '%f\n'
test -f srcs/.env && echo ".env exists"
```

Make sure `.env` and `secrets/` remain excluded by `.gitignore`. Never commit passwords or private keys.

### 6.5. Configure domain resolution

The domain must resolve to the machine on which the browser or test command is running.

For tests and browser access **inside the VM**, add this entry to the VM's `/etc/hosts`:

```text
127.0.0.1 gtretiak.42.fr
```

Edit the file:

```bash
sudo nano /etc/hosts
```

Then test resolution:

```bash
getent hosts gtretiak.42.fr
```

For access **from the host machine**, the host must resolve the same domain to `127.0.0.1` when using VirtualBox's forwarded HTTPS port. If you can edit the host's hosts file, add the corresponding entry there as well. If you cannot, use `curl --resolve` for command-line tests or use a browser inside the VM.

### 6.6. Test the website and network connectivity

#### Test from inside the VM

Check that the HTTPS endpoint responds:

```bash
curl -kI --resolve gtretiak.42.fr:443:127.0.0.1 \
  https://gtretiak.42.fr
```

The `-k` option tells curl to accept the self-signed certificate for this test. A successful response should contain an HTTP status such as `200`, or an expected redirect.

Check that port 443 is reachable:

```bash
nc -vz 127.0.0.1 443
```

Check that HTTP on port 80 is not served:

```bash
curl --connect-timeout 3 -I http://gtretiak.42.fr
```

This should fail to connect if no service is listening on port 80. Do not confuse a browser automatically upgrading HTTP to HTTPS with an HTTP redirect from NGINX.

#### Test VirtualBox forwarding from the host

Check the forwarded SSH and HTTPS ports:

```bash
nc -vz 127.0.0.1 2222
nc -vz 127.0.0.1 8443
```

Test HTTPS through the forwarded port:

```bash
curl -kI --resolve gtretiak.42.fr:8443:127.0.0.1 \
  https://gtretiak.42.fr:8443
```

The expected path is host port `8443` → VM port `443` → NGINX container port `443`.

#### Test with a browser

When using a browser inside the VM, open:

```text
https://gtretiak.42.fr
```

The browser will normally display a warning because the project uses a self-signed certificate. This is expected in the development environment; inspect the certificate before accepting the warning.

When using a browser on the host, open:

```text
https://gtretiak.42.fr:8443
```

This requires the host to resolve `gtretiak.42.fr` to `127.0.0.1`. If that is not possible, use a browser inside the VM or use the command-line test with `curl --resolve`.

### 6.7. Optional: Install a graphical desktop and browser in the VM

A minimal Debian installation may not include a desktop environment. If a browser inside the VM is useful, install XFCE and Firefox ESR:

```bash
sudo apt update
sudo apt install --no-install-recommends xfce4 firefox-esr -y
```

Install LightDM and its GTK greeter:

```bash
sudo apt install lightdm lightdm-gtk-greeter -y
```

If prompted, select `lightdm` as the display manager. Otherwise, configure it afterwards:

```bash
sudo dpkg-reconfigure lightdm
```

Enable and start the graphical login manager:

```bash
sudo systemctl enable --now lightdm
```

In VirtualBox, check that the graphics controller and video memory are configured appropriately if the graphical desktop does not appear. A common configuration is the VMSVGA controller with sufficient video memory.

After logging into XFCE, open Firefox and visit:

```text
https://gtretiak.42.fr
```

This browser uses the VM's own `/etc/hosts` configuration and connects directly to the VM's port 443.

### 6.8. Inspect containers, services and processes

Display all containers, including stopped ones:

```bash
docker ps -a
```

Display the Compose service status:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml ps
```

Follow the logs of all services:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs -f
```

Display logs for an individual service:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs nginx
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs wordpress
docker compose --env-file srcs/.env -f srcs/docker-compose.yml logs mariadb
```

Inspect processes running inside each container:

```bash
docker top nginx
docker top wordpress
docker top mariadb
```

Inspect the main process command line (PID 1):

```bash
docker exec wordpress cat /proc/1/cmdline | tr '\0' ' '
echo
```

For this project, PHP-FPM should be the main process in the WordPress container. Each service should run its actual foreground process rather than an artificial keep-alive command.

### 6.9. Inspect ports and network configuration

Display the ports published by each container:

```bash
docker port nginx
docker port wordpress
docker port mariadb
```

Only NGINX should publish a port to the VM's external interfaces. WordPress/PHP-FPM and MariaDB should remain accessible through the internal Docker network.

Display listening ports on the VM:

```bash
sudo ss -tlnp
```

Inspect the project network:

```bash
docker network ls
docker network inspect inception
```

Inspect the network configuration of an individual container:

```bash
docker inspect nginx
docker inspect wordpress
docker inspect mariadb
```

Inspect the effective NGINX configuration:

```bash
docker exec nginx nginx -T
```

Check the NGINX configuration syntax:

```bash
docker exec nginx nginx -t
```

Inspect Docker Compose's resolved configuration:

```bash
docker compose --env-file srcs/.env -f srcs/docker-compose.yml config
```

Be careful when sharing the output of this command: resolved configuration may contain sensitive values, depending on how variables are supplied.

### 6.10. Inspect images and volumes

Display images:

```bash
docker images
```

Inspect image layers:

```bash
docker image history nginx:inception
```

Inspect image configuration:

```bash
docker image inspect nginx:inception
```

Display volumes:

```bash
docker volume ls
```

Inspect the persistent volumes:

```bash
docker volume inspect inception_mariadb_data
docker volume inspect inception_wordpress_data
```

Check the data directories on the VM:

```bash
sudo ls -lah /home/<VM_USER>/data/
sudo ls -lah /home/<VM_USER>/data/mariadb/
sudo ls -lah /home/<VM_USER>/data/wordpress/
```

The Docker volume inspection output should show the configured local driver options and the corresponding data directory. Do not manually delete Docker's internal data-root or its metadata directories.

### 6.11. Inspect the TLS certificate

Display the certificate presented by NGINX:

```bash
openssl s_client -connect gtretiak.42.fr:443 \
  -servername gtretiak.42.fr
```

Test TLS 1.2:

```bash
openssl s_client -connect gtretiak.42.fr:443 \
  -servername gtretiak.42.fr -tls1_2
```

Test TLS 1.1:

```bash
openssl s_client -connect gtretiak.42.fr:443 \
  -servername gtretiak.42.fr -tls1_1
```

TLS 1.2 should succeed; TLS 1.1 should fail if the NGINX configuration allows only TLS 1.2 and TLS 1.3.

To inspect certificate details, including its subject, issuer and validity dates:

```bash
openssl s_client -connect gtretiak.42.fr:443 \
  -servername gtretiak.42.fr </dev/null 2>/dev/null \
  | openssl x509 -noout -subject -issuer -dates
```

### 6.12. Inspect WordPress users and configuration

List WordPress accounts:

```bash
docker exec wordpress wp user list --allow-root \
  --fields=ID,user_login,user_email,roles
```

List administrator accounts:

```bash
docker exec wordpress wp user list --allow-root \
  --role=administrator --fields=ID,user_login,user_email
```

Inspect the WordPress configuration file:

```bash
docker exec wordpress cat /var/www/html/wp-config.php
```

Be careful not to share the output of `wp-config.php`: it may contain database credentials and authentication keys.

The administrator username is configured through `WP_ADMIN_USER` and its password is stored in `secrets/wp_credentials_admin.txt`. The regular WordPress user is configured through `WP_USER`, with its password in `secrets/wp_credentials_user.txt`.

### 6.13. Connect to MariaDB and inspect the database

Connect as the WordPress database user:

```bash
docker exec -it mariadb mariadb -u wp_user -p
```

Enter the password stored in `secrets/db_password.txt` when prompted.

Alternatively, connect as the database root user:

```bash
docker exec -it mariadb mariadb -u root -p
```

Enter the password stored in `secrets/db_root_password.txt`.

Useful SQL commands:

```sql
SHOW DATABASES;
USE wordpress;
SHOW TABLES;

SELECT user, host FROM mysql.user;

SELECT COUNT(*) FROM wp_posts;
SELECT COUNT(*) FROM wp_users;
```

Exit the MariaDB client:

```sql
EXIT;
```

The database name may