## Passwords

vault_wordpress_db_password: very_secret_password
vault_mariadb_root_password: very_strong_password

vault = BECOME

## Arguments on ansible-playbooks

-b become BECOME
-K ask for BECOME
-J ask for vault

BECOME = root
