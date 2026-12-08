*This project has been created as part of the 42 curriculum by gtretiak*
# Inception

## Description
The project is about building and orchestrating multiple services, comprising a small web infrastructure, using Docker and Docker Compose, inside a virtual machine. Each service runs in its own container and has a single responsibility. All images are built from our own Dockerfiles (no ready-made images from Docker Hub, only the Debian base image).

## The problem we solve
Each application needs third-party software and packages. In order to collaborate and work together, every user (developer) should configure their local development environment. However, setting up the environment is a tedious process. The installation steps can be potentially different depending on the operating system and system configurations. Different applications might also require different versions of the same software, so managing dependencies becomes difficult. A container packages an application together with everything it needs to run, so it behaves the same everywhere.

## The stack
The goal is to create a LEMP stack:
    L stands for Linux as the operating system of the containers (Debian)
    E for Engine X (Nginx) as the web server
    M for Mariadb as the database
    P for PHP as a server-side scripting language that communicates with server and database, running WordPress.

Every component of the stack communicates with each other.

## Architecture (three-tier web system):
```User Browser
     |
     | HTTPS (public port 443)
     v
1) NGINX - edge layer - traffic router (entry point; HTTP request parsing; TLS termination (HTTPS decryption); static file serving (if any); reverse proxy)
     |
     | FastCGI (private port 9000)
     v
2) WordPress + PHP-FPM - application layer (PHP-FastCGI Process Manager; handles application logic, executing PHP scripts via its interpreter; it contains WP source files)
     |
     | SQL protocol (private port 3306)
     v
3) MariaDB - data layer (database, storage and SQL parsing)
```
## Responsibilities:
NGINX handles external communication and TLS
WordPress and PHP-FPM handle application logic
MariaDB handles persistent data
Docker network handles internal communication between containers
Volumes handle persistence of the database and the website files
PID 1 defines container lifecycle

Two named volumes are used: mariadb_data (the database) and wordpress_data (the website files, mounted in both the WordPress and NGINX containers). Their data is stored on the host in /home/gtretiak/data/.

## Instructions

### Prerequisites
- A Linux virtual machine with Docker Engine, the Docker Compose plugin, make and git
- The line 127.0.0.1 gtretiak.42.fr in /etc/hosts

### Run the project
1. Clone the repository.
2. Create the secrets in secrets/ and fill in srcs/.env (both are git-ignored; see DEV_DOC.md).
3. Run make to build the images and start the containers.
4. Open https://gtretiak.42.fr (accept the self-signed certificate warning).

Other useful targets: make build, make up, make down, make stop, make start, make clean, make fclean, make re.

### Documentation
USER_DOC.md: how to use and check the stack (for users and administrators)
DEV_DOC.md: how to set up, build, and maintain the project (for developers)
### Project description
```
Makefile - builds and manages the whole stack
secrets/ - passwords (git-ignored)
srcs/
    docker-compose.yml - services, network, volumes, secrets
    .env - non-sensitive variables (git-ignored)
    requirements/
        mariadb/ - Dockerfile, conf/, tools/ (init script)
        nginx/ - Dockerfile, conf/, tools/
        wordpress/ - Dockerfile, conf/, tools/ (setup script)
```
### Main design choices
- Base image: Debian 12 "bookworm", the penultimate stable Debian release, pinned explicitly (never latest). Debian was chosen for its larger documentation base and standard apt packages.
- One service per container, one Dockerfile per service, image name equal to service name.
- PID 1 done properly: each entrypoint script prepares the service and then ends with exec <daemon>, so the daemon runs in the foreground as PID 1 and receives stop signals. No tail -f, sleep infinity, or while true.
- Restart policy: restart: unless-stopped so containers come back after a crash.
- Single entrypoint: only NGINX publishes a port (443).
- WordPress is installed automatically with WP-CLI on first start, and the script skips installation if it is already done, so restarts are idempotent.
- Credentials are never written in Dockerfiles or committed to Git: passwords are Docker secrets, other settings are in .env.
- User-defined bridge network instead of host networking: containers communicate through an isolated Docker network and Docker's embedded DNS, using service names such as `mariadb` and `wordpress`. This provides network isolation and avoids exposing internal services directly on the VM's network. Only explicitly published ports are accessible from outside the Docker network.
- Service-name DNS instead of `links`: Docker Compose automatically registers services on the user-defined network in its embedded DNS. Containers can reach each other by service name, so legacy `links` configuration is unnecessary.
- One foreground process per container: each entrypoint performs initialization and finishes with `exec <service-command>`. This replaces the entrypoint shell with the actual service process, making it PID 1. Docker can then deliver stop signals directly to the application, allowing graceful shutdown.
- No artificial keep-alive processes: commands such as `tail -f /dev/null`, `sleep infinity`, `while true` loops, or an idle shell are not used to keep containers alive. They would hide application startup failures instead of making the actual service responsible for the container lifecycle.
- Shell scripts are initialization tools, not container services: `sh` or `bash` may be used to execute entrypoint and initialization scripts, but the shell should not remain as an artificial main process after initialization. The final `exec` starts the actual service.

## Resources
### to read:

Docker vs Virtual Machine (VM) - https://www.freecodecamp.org/news/docker-vs-vm-key-differences-you-should-know/
Docker Fundamentals - https://araq.notion.site/Docker-Fundamentals-266a28f6376749b1935e3c2c91bf0333
Docker Commands - https://ostechnix.com/getting-started-with-docker/
How To Build Custom Docker Image Using Dockerfile - https://ostechnix.com/a-brief-introduction-to-dockerfile/
Docker Networking - https://tomd.xyz/why-containers-wont-talk/
Docker Networking Concepts - https://ostechnix.com/explaining-docker-networking-concepts/
Docker Volumes - https://ostechnix.com/explaining-docker-volumes-with-examples/
Docker Compose - https://ostechnix.com/introduction-to-docker-compose/

### guides:
Docker NGINX + WordPress + MariaDB Tutorial - https://dev.to/alejiri/docker-nginx-wordpress-mariadb-tutorial-inception42-1eok
Inception (42 project) - https://github.com/azedineouhadou/inception-42#docker
A Guide to Dockerizing Your First Infrastructure( PART I) - https://devabdilah.medium.com/inception-42-a-comprehensive-guide-to-dockerizing-your-first-infrastructure-part-i-bd7d4bdc13e6
A Guide to Dockerizing Your First Infrastructure( PART II) - https://devabdilah.medium.com/inception-42-a-comprehensive-guide-to-dockerizing-your-first-infrastructure-part-ii-bed64a739bf4
A Guide to Dockerizing Your First Infrastructure( PART III) - https://devabdilah.medium.com/inception-42-a-comprehensive-guide-to-dockerizing-your-first-infrastructure-part-iii-a10e93e9d922

### to watch:
Docker Crash Course for Absolute Beginners [NEW] - https://youtu.be/pg19Z8LL06w?si=ZXg9TU0vnBTC6LKP
Learn Docker in 2026 - Complete Roadmap Beginner to Pro - https://youtu.be/zFa9_K8BS8I?si=Z9_QHGxscHa8GFFH
Docker Explained - https://youtu.be/WoZobj2Ruj0?si=6DISNgKWCKIDJ5lU
Learn Docker in 7 Easy Steps - Full Beginner's Tutorial - https://youtu.be/gAkwW2tuIqE?is=7JA6A-R2NpDayQcV
The Only Docker Tutorial You Need To Get Started - https://youtu.be/DQdB7wFEygo?is=VAFAkzaFsVtO48ES
Docker Compose Tutorial - https://youtu.be/HG6yIjZapSA?si=5nEqIeqBXWQYc3P1
Docker Volumes explained in 6 minutes (-v /home/gtretiak/data:/var/lib/mysql/data; named volumes; anonymous volumes)- https://youtu.be/p2PH_YPCsis?si=5rKoA0AfDpefRU_1
What Is a Docker Container? (Docker Demystified Part 1) - https://youtu.be/y2Pk5j2l-gI?si=QvS1iWrBxr_Xaeki
Docker Storage | Docker Demystified Part 2 - https://youtu.be/ozR7UZ5Jwp8?si=m2ZwI7olvXbj7t2I
Docker Settings: Networking, GPUs, USB | Docker Demystified Part 3 - https://youtu.be/LWn5ZJeFlsg?si=HaKJMXbpUYL2_aw3

### use of AI:
AI (Claude, ChatGPT) was used to:
get an overview of the project and to clarify concepts (PID 1, daemons, ENTRYPOINT vs CMD, named volumes with driver_opts, secrets);
review the README and draft the structure of USER_DOC.md and DEV_DOC.md.

## Comparisons 

### Virtual Machines vs Docker
Both simulate isolated environments to run applications while managing their dependencies and configurations.

However:
1a) VM boots its own guest OS (with its own kernel) on virtualized hardware provided by a hypervisor.
1b) A container shares the host's kernel and virtualizes only at the OS level: isolating comes from Linux kernel features (namespaces for isolation, cgroups for resource limits), and the Docker daemon (dockerd) creates and manages the containers. 
2a) VM might be several GB in size. Therefore, starting a VM is equivalent to boot a standalone machine. 
2b) Because the kernel is shared, containers are lighter (Docker image is typically tens to hundreds of MB). Therefore, a container starts in about a second, with near-native performance.
3a) VMs have stronger boundaries - the hypervisor isolates the OS's guests.
3b) The shared kernel also means weaker isolation: a kernel vulnerability affects every container on the host. 

### Secrets vs Environment Variables

- Environment variables are key/value pairs injected into a container. They are simple and perfect for non-sensitive configuration (domain name, database name, usernames). But they are visible in docker inspect, can leak through logs, crash dumps, or child processes, and are easy to commit by accident.
- Docker secrets are files (here secrets/*.txt) mounted read-only in memory at /run/secrets/<name> inside only the containers that were granted access. They do not appear in docker inspect or in image layers, so they suit passwords and keys.

In this project:
- .env holds non-sensitive settings
- secrets hold passwords, and the scripts read them with cat /run/secrets/....

### Docker Network vs Host Network.
Docker Networking is about how containers communicate. There are following network types (drivers):
1) Host: the container shares the host machine's network stack with its IP address directly: no isolation for containers, no port mapping, and port conflicts with the host.   Forbidden in this project.
2) None: no network at all. Containers are not attached to any network and therefore don't have access to the external network or other containers.
3) Bridge (default): containers, when created by Docker, get a private virtual network with their own non physical IPs - every container that starts gets automatically added to this network.
4) Bridge (user-defined with --net NAME flag on creating a container): containers get a private virtual network with their own IPs and an embedded DNS server, so they reach each other by service name (WordPress connects to host mariadb). Container groups are isolated from each other. Only explicitly published ports are reachable from outside.
5) Overlay: containers across several Docker hosts can communicate with each other or with a docker swarm service.
6) Macvlan: a container receives its own MAC address so it appears as a physical device on the LAN - some legacy applications require to be directly connected to the physical network, assigned with MAC addresses making their virtual network interfaces appear to be a physical one.
7) IPvlan: l2 - with focus on layer 2 (mac address) and l3 - with focus on layer 3 (acting as a router)

In this project, a user-defined bridge network is used rather than the host network. It provides automatic service discovery through Docker DNS, isolates internal services from the VM's external network, and allows explicit control over which container ports are published. The legacy links mechanism is unnecessary because containers can resolve each other by their Compose service names.

### Docker Volumes vs Bind Mounts
A container's writable filesystem and environment are ephemeral: they are lost when the container is restarted, shut down or removed.

Volumes store data (installation files, themes, uploads, configuration, database state, etc.) beyond container lifecycle in an abstract physical location. Each service has the respective volume which is basically a virtual disk that can be shared with other containers.

Named volumes are created and managed by Docker (docker volume ...). We can:
1) attach or detach volume to the containers
2) share volumes among different containers
3) decouple containers from storage
4) store volume on remote host or cloud

Bind Mounts expose host filesystem directly, meaning we specify inside a container a path (directory) on the host machine to store data, which breaks portability and introduces host dependency - a container depends on the host's directory structure and permissions.

For the assignment, we need volumes for the database and for the WordPress files.

The subject requires named volumes whose data lands in /home/gtretiak/data. This is done with a named volume using the local driver with driver_opts (type: none, o: bind, device: <path>): it is still managed as a Docker volume, but stored at a chosen location.