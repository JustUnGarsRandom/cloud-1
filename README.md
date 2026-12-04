# Cloud-1

Automated deployment of a WordPress infrastructure on remote cloud servers, inspired by the 42 project *Inception*.

**Terraform** creates the AWS servers and their firewall, then one Ansible command turns them into secured HTTPS websites running **WordPress**, **MariaDB** and **phpMyAdmin**, with one process per container.

```bash
cd terraform && terraform apply      # 1. create the servers
cd ../ansible && ansible-playbook -J site.yml   # 2. configure them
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

We host the project on **AWS EC2** instances (region `eu-north-1`) running **Ubuntu 24.04**, created by Terraform (see [Provisioning with Terraform](#provisioning-with-terraform)).

- **Access:** SSH with a private key, as the `ubuntu` user. Ansible uses `sudo` to run tasks as root.
- **Security Group:** created by Terraform. Inbound traffic is limited to TCP `22` (SSH, only from the allowed IPs), `80` (HTTP) and `443` (HTTPS).
- **DNS:** each domain must point to the public IP of its instance.
- **Public IP:** without an Elastic IP, it changes after a stop/start, so DNS records must be updated.
- **Costs:** stop unused instances, and check which resources are still billed. `terraform destroy` removes everything it created.

## Multi-server hosting

The playbook deploys to every host of the `cloud1` group **in parallel**. Each server has its own domains, database and content.

The hosts are not listed by hand: the inventory is **dynamic**. The `amazon.aws.aws_ec2` plugin (`ansible/inventory/production/aws_ec2.yml`) asks AWS for the instances that are `running` and whose `Name` tag matches `cloud*alegrix.fr`, uses the tag as the hostname and the public IP as `ansible_host`, and puts them all in the `cloud1` group. Terraform sets that tag, so a new server is picked up automatically.

| Server | Website                      | phpMyAdmin                |
|--------|------------------------------|---------------------------|
| 1      | <https://cloud.alegrix.fr>   | <https://pma1.alegrix.fr> |
| 2      | <https://cloud2.alegrix.fr>  | <https://pma2.alegrix.fr> |

Shared settings live in `group_vars/`, per-server settings (domain, routes) in `host_vars/`.

## Provisioning with Terraform

The `terraform/` directory creates what Ansible needs: the EC2 instances and their firewall.

| File                     | Content                                                              |
|--------------------------|----------------------------------------------------------------------|
| `terraform.tf`           | Terraform settings, AWS provider `~> 6.0`                            |
| `providers.tf`           | AWS provider, region `eu-north-1`                                    |
| `compute.tf`             | Latest Ubuntu 24.04 AMI (Canonical), existing key pair, one `aws_instance` per host name |
| `network.tf`             | Security Group `nuagedistant-web`: SSH from `ssh_ips`, HTTP/HTTPS from anywhere, all outbound |
| `variables.tf`           | Inputs (below)                                                       |
| `outputs.tf`             | AMI id and name, public IP of each instance                          |

| Variable        | Default                                  | Meaning                                         |
|-----------------|------------------------------------------|-------------------------------------------------|
| `hosts_names`   | `cloud.alegrix.fr`, `cloud2.alegrix.fr`  | One instance per name, used as its `Name` tag   |
| `instance_type` | `t3.micro`                               | EC2 instance type                               |
| `ssh_ips`       | `81.255.67.28/32`                        | CIDR blocks allowed to connect in SSH, **set your own IP** |

Notes:

- The SSH key pair `test1-cloud` must already exist in AWS (it is read, not created). Its private key is the one Ansible uses.
- `lifecycle { ignore_changes = [ami] }`: when Canonical publishes a new image, existing instances are **not** destroyed and recreated.
- State files (`*.tfstate`) and `*.tfvars` are git-ignored.

## Project structure

```text
.
├── terraform/                  # Infrastructure: servers and firewall
│   ├── terraform.tf  providers.tf
│   ├── compute.tf  network.tf
│   └── variables.tf  outputs.tf
└── ansible/                    # Configuration of the servers
    ├── ansible.cfg             # Default inventory and roles path
    ├── site.yml                # Main playbook
    ├── collections/
    │   └── requirements.yml    # Ansible collections (pinned versions)
    ├── inventory/production/
    │   ├── aws_ec2.yml         # Dynamic inventory: running EC2 instances
    │   ├── group_vars/all/     # Shared variables and encrypted vault
    │   └── host_vars/          # One file per server
    └── roles/
        ├── ufw/                # Firewall: allow 22, 80, 443, default deny
        ├── docker/             # Docker, Compose and networks
        ├── mariadb/            # Database
        ├── wordpress/          # WordPress and WP-CLI setup
        ├── phpmyadmin/         # Database interface
        └── caddy/              # Reverse proxy and TLS
```

Roles run in the order set in `site.yml`: `ufw`, `docker`, `mariadb`, `wordpress`, `phpmyadmin`, `caddy`.

Each service role renders its own `docker-compose.yml` from a Jinja2 template into `/opt/<service>/` on the server.

## Getting started

### Prerequisites

| Where            | What is needed                                                    |
|------------------|-------------------------------------------------------------------|
| Your machine     | Terraform, Ansible (and `ansible-lint` for linting), AWS CLI (`awscli` package) |
| AWS              | An account, credentials configured with the AWS CLI (`aws configure`), and the key pair `test1-cloud` in `eu-north-1` |
| Network          | DNS records pointing to the instances, ports 22, 80 and 443 open  |

Docker and every other dependency are installed on the servers by the playbook. The same AWS credentials are used by Terraform and by the Ansible inventory.

### 1. Create the servers with Terraform

```bash
cd terraform
terraform init
terraform plan
terraform apply
```

Override the defaults in a `terraform.tfvars` file if needed, at least `ssh_ips` with your own IP:

```hcl
ssh_ips = ["203.0.113.4/32"]
```

`terraform output cloud_public_ip` shows the public IP of each instance. Point the matching DNS records (website and phpMyAdmin) to them.

### 2. Install the Ansible collections

The following steps run in the `ansible/` directory.

```bash
cd ../ansible
ansible-galaxy collection install -r collections/requirements.yml
```

### 3. Add the SSH key

Set `ansible_ssh_private_key_file` in `inventory/production/group_vars/all/cloud1.yml` to the path of your private key (`/path/to/secret`), and restrict its permissions:

```bash
chmod 400 /path/to/secret
```

Connect to each server once to accept its host key:

```bash
ssh -i /path/to/secret ubuntu@cloud.alegrix.fr
ssh -i /path/to/secret ubuntu@cloud2.alegrix.fr
```

### 4. Configure the secrets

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

### 5. Deploy

```bash
ansible-playbook -J site.yml
```

Check which servers Ansible found before deploying:

```bash
ansible-inventory --graph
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
  - the **AWS Security Group** (created by Terraform), limiting inbound traffic to ports `22` (from `ssh_ips` only), `80` and `443`;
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

1. Add its name to `hosts_names` in `terraform/terraform.tfvars` and run `terraform apply`. The instance gets the same SSH key and firewall.
2. Point two DNS records to it (website and phpMyAdmin).
3. Create `ansible/inventory/production/host_vars/<hostname>.yml`, based on an existing one. The inventory finds the host by itself, as long as its name matches `cloud*alegrix.fr` (otherwise adjust the `tag:Name` filter in `aws_ec2.yml`).
4. Run `ansible-playbook -J site.yml --limit <hostname>` from `ansible/`.

### Destroy the servers

```bash
cd terraform && terraform destroy
```

This deletes the instances **and their Docker volumes** (database, uploads, certificates).

## Use of AI

We used AI for **fixing bugs**, **documentation** (including writing this README) and advice. We remain responsible for the technical choices of the project.

## Authors

- **alegrix** (Arthur Legrix)
- **artgirar** (Arthur Girard)
