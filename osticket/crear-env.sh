#!/bin/bash
# Genera ~/stacks/osticket/.env con secretos aleatorios (el .env real NO se entrega)
cd ~/stacks/osticket
cat > .env <<EOT
DB_PASS=$(openssl rand -hex 16)
DB_ROOT_PASS=$(openssl rand -hex 16)
INSTALL_SECRET=$(openssl rand -hex 32)
EOT
read -p 'Usuario admin de osTicket: ' U && echo "ADMIN_USER=$U" >> .env
read -p 'Correo del admin: ' M && echo "ADMIN_EMAIL=$M" >> .env
read -s -p 'Contraseña admin osTicket: ' P && echo && echo "ADMIN_PASS=$P" >> .env && unset P
chmod 600 .env
docker compose config --quiet && echo "compose OK"
docker compose up -d
