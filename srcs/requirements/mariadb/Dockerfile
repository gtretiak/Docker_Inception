# Every instruction (FROM, RUN, COPY...) adds a layer to the image cached by Docker
# Rarely-changing steps (like installing packages) come first
# Often-changing steps (scripts and config) come last: it led to rebuilding the last layers only, not the whole image.

# MariaDB is a normal Linux program that needs as its base image a minimal Debian root filesystem with libraries, shell tools, and apt package manager
FROM debian:bookworm

# 1st layer - Refreshing the package, installing MariaDB server
# -y stands for immediate "yes" to all apt's questions
# we clean up apt cache with all package names and versions to reduce image size, because we need this to install the program only
RUN apt-get update && apt-get install -y mariadb-server && rm -rf /var/lib/apt/lists/*

# 2nd layer - creating the directory for MariaDB server to store its socket and PID file + changing ownership + setting permissions
RUN mkdir -p /var/run/mysqld && chown -R mysql:mysql /var/run/mysqld && chmod 755 /var/run/mysqld

# 3rd layer - replacing the configuration file: first goes SOURCE (our file), then - DESTINATION (shipped by the base image)
COPY conf/50-server.cnf /etc/mysql/mariadb.conf.d/

# 4th layer - placing our initialization script into the container with locally added programs
COPY tools/init-db.sh /usr/local/bin/

# 5th layer - making the script executable
RUN chmod +x /usr/local/bin/init-db.sh

# Running the script directly through the exec form (script runs on the container startup and exists on its stop)
# Script becomes the container's main process (PID 1).
# Without square brackets it'd be executed through shell, so PID 1 would be shell, not MariaDB server which would miss signals
ENTRYPOINT ["init-db.sh"]

# documenting the default port (internally only, it's not published)
EXPOSE 3306

# Usually filesystem layers:
# RUN - executes commands in the container during the image build process, such as installing packages or creating directories.
# COPY - copies files or directories (with configuration files or scripts) from the host machine into the container.
# ADD - similar to COPY, but can also handle remote URLs and automatically extract compressed files.

# Sometimes might create a filesystem (if directory doesn't exist):
# WORKDIR - sets the working directory for subsequent commands in the Dockerfile, making it easier to manage file paths.

# Usually not filesystem layers, but make changes to image configuration:
# FROM - base image as a starting point for the Dockerfile, specifying the operating system and version to use for the container.
# CMD - provides default arguments for the ENTRYPOINT command, allowing you to specify additional options or parameters when starting the container.
# ARG - defines a variable that can be passed at build time to customize the image.
# USER - sets the user and group for running commands in the container, enhancing security by avoiding running processes as the root user.
# VOLUME - creates a mount point for external storage persistent data outside the container's filesystem.
# LABEL - adds metadata to the image, such as author information or version details, which can be useful for documentation and management.
# EXPOSE - informs Docker that the container listens on the specified network ports at runtime, allowing other containers or services to connect to it.
# ENTRYPOINT - sets the command that will be executed when the container starts, defining the main process for the container.
# ENV - sets environment variables that can be used by the container and its processes, allowing you to configure the container's behavior without modifying the Dockerfile.
