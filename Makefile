LOGIN ?= $(shell sed -n 's/^LOGIN=//p' srcs/.env 2>/dev/null)
# conditional assignment '?' is to avoid overriding a value supplied by the user in the environment or on the command line, otherwise, it will be set to the value found in srcs/.env by using the shell-based 'sed' command extracts the value of LOGIN from the .env file, and the 2>/dev/null part suppresses any error messages if the file doesn't exist or if the LOGIN variable is not found.	
# if equal to empty string, then the LOGIN variable is either not set or is empty, and the make process will be stopped with an error message.
# error directive is used to display an error message and stop the make process.
ifeq ($(strip $(LOGIN)),)
$(error LOGIN is missing or empty in srcs/.env) 
endif

COMPOSE_FILE = srcs/docker-compose.yml
DATA_DIR = /home/$(LOGIN)/data
COMPOSE = docker compose --env-file srcs/.env -f $(COMPOSE_FILE)
# loading environment variables from .env

.PHONY: all build up down start stop clean fclean re

all: up

# Build the service images, but doesn't start containers.
build:
	$(COMPOSE) build

# Build and start the stack in the detached mode (in the background).
up:
	mkdir -p "$(DATA_DIR)/mariadb" "$(DATA_DIR)/wordpress"
	$(COMPOSE) up -d --build

# Start containers without rebuilding.
start:
	$(COMPOSE) start

# Stop and remove containers and network while keeping data.
down:
	$(COMPOSE) down

# Stop containers without removing them.
stop:
	$(COMPOSE) stop

# Remove containers, networks, images, and named volumes.
clean:
	$(COMPOSE) down --rmi all --volumes

# Remove the project's persisted data.
fclean: clean
	sudo rm -rf -- "$(DATA_DIR)/mariadb" "$(DATA_DIR)/wordpress"

# Rebuild the stack from scratch.
re: fclean all