# Cloud-1

Automated deployment of a WordPress infrastructure on remote cloud servers, inspired by the 42 project *Inception*.

One Ansible command turns fresh Ubuntu instances into secured HTTPS websites running **WordPress**, **MariaDB** and **phpMyAdmin**, with one process per container.

```bash
ansible-playbook -J site.yml
```

## Architecture

Each server runs its own complete and independent stack:

```text
                    Internet
                       │
          AWS Security Group + UFW
               22 · 80 · 443
                       │
 ┌─ EC2 instance ──────┼───────────────────────────┐
 │                ┌────▼────┐                      │
 │                │  Caddy  │  TLS, redirects      │
 │                └──┬───┬──┘                      │
 │          FastCGI  │   │  HTTP + basic auth      │
 │          ┌────────▼┐ ┌▼───────────┐             │
 │          │WordPress│ │ phpMyAdmin │             │
 │          │ PHP-FPM │ └─────┬──────┘             │
 │          └────┬────┘       │                    │
 │               └─────┬──────┘                    │
 │                ┌────▼────┐                      │
 │                │ MariaDB │  never published     │
 │                └─────────┘                      │
 └─────────────────────────────────────────────────┘
```

| Service    | Image             | Role                              | Docker networks            |
|------------|-------------------|-----------------------------------|----------------------------|
| Caddy      | `caddy:2`         | Web server, reverse proxy, TLS    | `dot-network`              |
| WordPress  | `wordpress:6-fpm` | Website (PHP-FPM)                 | `dot-network`, `db-network` |
| phpMyAdmin | `phpmyadmin:5`    | Database administration           | `dot-network`, `db-network` |
| MariaDB    | `mariadb:11`      | Database                          | `db-network`               |
| WP-CLI     | `wordpress:cli`   | One-shot WordPress initialization | `db-network`               |

All images are official Docker images.

## Hosting on AWS

We host the project on **AWS EC2** instances running **Ubuntu 24.04**.

- **Access:** SSH with a private key, as the `ubuntu` user. Ansible uses `sudo` to run tasks as root.
- **Security Group:** inbound traffic must be limited to TCP `22` (SSH), `80` (HTTP) and `443` (HTTPS).
- **DNS:** each domain must point to the public IP of its instance.
- **Public IP:** without an Elastic IP, it changes after a stop/start, so DNS records must be updated.
- **Costs:** stop unused instances, and check which resources are still billed.

## Multi-server hosting

The playbook deploys to every host of the `cloud1` group **in parallel**. Each server has its own domains, database and content.

| Server | Website                      | phpMyAdmin                |
|--------|------------------------------|---------------------------|
| 1      | <https://cloud.alegrix.fr>   | <https://pma1.alegrix.fr> |
| 2      | <https://cloud2.alegrix.fr>  | <https://pma2.alegrix.fr> |

Shared settings live in `group_vars/`, per-server settings (domain, routes) in `host_vars/`.

## Project structure

```text
.
├── ansible.cfg                 # Default inventory and roles path
├── site.yml                    # Main playbook
├── collections/
│   └── requirements.yml        # Ansible collections (pinned versions)
├── inventory/production/
│   ├── hosts.yml               # Target servers
│   ├── group_vars/all/         # Shared variables and encrypted vault
│   └── host_vars/              # One file per server
└── roles/
    ├── ufw/                    # Firewall: allow 22, 80, 443, default deny
    ├── docker/                 # Docker, Compose and networks
    ├── mariadb/                # Database
    ├── wordpress/              # WordPress and WP-CLI setup
    ├── phpmyadmin/             # Database interface
    └── caddy/                  # Reverse proxy and TLS
```

Roles run in the order set in `site.yml`: `ufw`, `docker`, `mariadb`, `wordpress`, `phpmyadmin`, `caddy`.

Each service role renders its own `docker-compose.yml` from a Jinja2 template into `/opt/<service>/` on the server.

## Getting started

### Prerequisites

| Where            | What is needed                                                    |
|------------------|-------------------------------------------------------------------|
| Your machine     | Ansible (and `ansible-lint` for linting)                          |
| Target servers   | Ubuntu 22.04 LTS-like OS, SSH daemon, Python 3, `sudo` access     |
| Network          | DNS records set, ports 22, 80 and 443 open                        |

Docker and every other dependency are installed by the playbook.

### 1. Install the Ansible collections

```bash
ansible-galaxy collection install -r collections/requirements.yml
```

### 2. Add the SSH key

The inventory expects the key at `~/.ssh/secret-ssh.pem`:

```bash
chmod 400 ~/.ssh/secret-ssh.pem
```

Connect to each server once to accept its host key:

```bash
ssh -i /path/to/secret ubuntu@cloud.alegrix.fr
ssh -i /path/to/secret ubuntu@cloud2.alegrix.fr
```

### 3. Configure the secrets

Secrets are stored in an **Ansible Vault** encrypted file. To edit it:

```bash
ansible-vault edit inventory/production/group_vars/all/vault.yml
```

It must define:

| Variable                         | Purpose                               |
|----------------------------------|---------------------------------------|
| `vault_mariadb_root_password`    | MariaDB root password                 |
| `vault_wordpress_db_password`    | WordPress database user password      |
| `vault_wordpress_admin_password` | WordPress administrator password      |
| `vault_wordpress_user_password`  | WordPress author password             |
| `vault_pma_auth_user`            | phpMyAdmin HTTP authentication user   |
| `vault_pma_auth_hash`            | Hash of the HTTP authentication password |

To generate the hash:

```bash
docker run --rm -it caddy:2 caddy hash-password
```

Without our vault password, delete `vault.yml` and create your own:

```bash
ansible-vault create inventory/production/group_vars/all/vault.yml
```

### 4. Deploy

```bash
ansible-playbook -J site.yml
```

To deploy a single server:

```bash
ansible-playbook -J site.yml --limit cloud2.alegrix.fr
```

| Option | Meaning                       | When to use it                        |
|--------|-------------------------------|---------------------------------------|
| `-J`   | Ask for the vault password    | Always                                |
| `-b`   | Become root                   | Already enabled in `site.yml`         |
| `-K`   | Ask for the `sudo` password   | Only if the server requires one       |

## Using the services

| Service         | URL                                     | Credentials                                  |
|-----------------|-----------------------------------------|----------------------------------------------|
| Website         | `https://<domain>`                      | Public                                       |
| WordPress admin | `https://<domain>/wp-admin`             | `arlegir` + admin password                   |
| phpMyAdmin      | `https://pma1.alegrix.fr` or `pma2`     | HTTP authentication, then the database user `arlegir` |

The first deployment installs WordPress automatically and creates two accounts: an administrator (`arlegir`) and an author (`rigelra`).

## Security

- **Two firewall layers:**
  - the **AWS Security Group**, limiting inbound traffic to ports `22`, `80` and `443`;
  - **UFW**, configured by Ansible (`ufw` role) to allow TCP `22`, `80` and `443` and to **deny all other incoming traffic by default**.
- **Single entry point:** only Caddy publishes ports (80 and 443). This matters because ports published by Docker bypass UFW.
- **Private database:** MariaDB publishes no port and Caddy cannot reach its network. Remote root login is disabled.
- **TLS:** Caddy obtains and renews certificates automatically, and redirects HTTP to HTTPS.
- **Protected phpMyAdmin:** HTTP authentication in front of the database login.
- **Secrets:** kept in Ansible Vault. Compose files containing passwords are readable by their owner only (`0600`).

## Reliability

**Automatic restart:** Docker starts at boot, and services use `restart: unless-stopped`.

**Data persistence:** data lives in Docker volumes, which survive reboots and container recreation.

| Volume (Compose name) | Content                              |
|-----------------------|--------------------------------------|
| `db_data`             | Database: posts, users, settings     |
| `wordpress_data`      | WordPress files, uploads, themes     |
| `caddy_data`          | TLS certificates                     |

**Idempotency:** the playbook can be run several times. WordPress and its users are only created if missing, and containers are updated when their configuration requires it.

> **Note:** database and WordPress passwords are set at first initialization. Editing them in the vault afterwards does not change existing accounts.

## Maintenance

### Lint

```bash
ansible-lint --profile=production
```

### Inspect a server

```bash
ssh -i /path/to/secret ubuntu@cloud.alegrix.fr   # or cloud2.alegrix.fr
docker ps                                        # Running containers
docker logs caddy                                # Logs of a container
```

### Stop the services

Data volumes are kept. Run the normal deploy command to bring the services back.

```bash
ansible-playbook -J site.yml -e "caddy_state=absent phpmyadmin_state=absent wordpress_state=absent mariadb_state=absent"
```

Adding `mariadb_remove_volumes=true` also **permanently deletes the database**.

### Add a server

1. Launch an Ubuntu instance with the same SSH key and firewall rules.
2. Point two DNS records to it (website and phpMyAdmin).
3. Add the host to `inventory/production/hosts.yml`.
4. Create `inventory/production/host_vars/<hostname>.yml`, based on an existing one.
5. Run `ansible-playbook -J site.yml --limit <hostname>`.

## Use of AI

We used AI for **fixing bugs**, **documentation** (including writing this README) and advice. We remain responsible for the technical choices of the project.

## Authors

- **alegrix** (Arthur Legrix)
- **artgirar** (Arthur Girard)
