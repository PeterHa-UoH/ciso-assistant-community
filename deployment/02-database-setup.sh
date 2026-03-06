#!/bin/bash
###############################################################################
# CISO Assistant - Phase 2.1: Database Setup
# PostgreSQL configuration and database creation
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

echo -e "${BLUE}========================================${NC}"
echo -e "${BLUE}  Phase 2.1: Database Setup${NC}"
echo -e "${BLUE}========================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

# Source IP config
source /opt/ciso-assistant/.ip-config

DB_NAME="ciso_assistant"
DB_USER="ciso_assistant_user"
DB_PASSWORD="$(openssl rand -base64 24)"

echo -e "${YELLOW}[1/5] Configuring PostgreSQL...${NC}"
# Allow local connections
sed -i "s/#listen_addresses = 'localhost'/listen_addresses = 'localhost'/" /var/lib/pgsql/data/postgresql.conf

# Configure authentication
if ! grep -q "ciso_assistant" /var/lib/pgsql/data/pg_hba.conf; then
    echo "local   $DB_NAME   $DB_USER   md5" >> /var/lib/pgsql/data/pg_hba.conf
fi

systemctl restart postgresql
echo -e "${GREEN}✓${NC} PostgreSQL configured"

echo -e "\n${YELLOW}[2/5] Creating database and user...${NC}"
sudo -u postgres psql << EOF
-- Drop if exists (for clean install)
DROP DATABASE IF EXISTS $DB_NAME;
DROP USER IF EXISTS $DB_USER;

-- Create user and database
CREATE USER $DB_USER WITH PASSWORD '$DB_PASSWORD';
CREATE DATABASE $DB_NAME OWNER $DB_USER;
GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;

-- Grant schema permissions
\c $DB_NAME
GRANT ALL ON SCHEMA public TO $DB_USER;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON TABLES TO $DB_USER;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT ALL ON SEQUENCES TO $DB_USER;
EOF

echo -e "${GREEN}✓${NC} Database created: $DB_NAME"
echo -e "${GREEN}✓${NC} User created: $DB_USER"

echo -e "\n${YELLOW}[3/5] Saving database credentials...${NC}"
cat > /opt/ciso-assistant/.db-credentials << EOF
# Database Credentials - Created $(date)
DB_NAME=$DB_NAME
DB_USER=$DB_USER
DB_PASSWORD=$DB_PASSWORD
DB_HOST=localhost
DB_PORT=5432

# Connection string for Django
DATABASE_URL=postgresql://$DB_USER:$DB_PASSWORD@localhost:5432/$DB_NAME
EOF

chmod 600 /opt/ciso-assistant/.db-credentials
chown cisoapp:cisoapp /opt/ciso-assistant/.db-credentials
echo -e "${GREEN}✓${NC} Credentials saved: /opt/ciso-assistant/.db-credentials"

echo -e "\n${YELLOW}[4/5] Testing database connection...${NC}"
if sudo -u postgres psql -d $DB_NAME -c "SELECT version();" >/dev/null 2>&1; then
    echo -e "${GREEN}✓${NC} Database connection successful"
else
    echo -e "${RED}✗${NC} Database connection failed"
    exit 1
fi

echo -e "\n${YELLOW}[5/5] Creating documentation...${NC}"
cat > /opt/ciso-assistant/.deployment-log/02-database.md << EOF
# Database Setup

## PostgreSQL Configuration
- Version: PostgreSQL 15
- Service: Running and enabled
- Listen: localhost only (secure)

## Database Details
- Name: $DB_NAME
- User: $DB_USER
- Host: localhost
- Port: 5432

## Credentials Location
- File: /opt/ciso-assistant/.db-credentials
- Permissions: 600 (owner read/write only)
- Owner: cisoapp

## Connection String
\`\`\`
postgresql://$DB_USER:PASSWORD@localhost:5432/$DB_NAME
\`\`\`

## Backup Command
\`\`\`bash
sudo -u postgres pg_dump $DB_NAME > /opt/ciso-assistant/backups/db-backup-\$(date +%Y%m%d-%H%M%S).sql
\`\`\`

## Restore Command
\`\`\`bash
sudo -u postgres psql $DB_NAME < /opt/ciso-assistant/backups/db-backup-TIMESTAMP.sql
\`\`\`

## Deployed: $(date)
EOF

echo -e "${GREEN}✓${NC} Documentation created"

echo -e "\n${GREEN}========================================${NC}"
echo -e "${GREEN}✅ DATABASE SETUP COMPLETE!${NC}"
echo -e "${GREEN}========================================${NC}"
echo -e "Database: ${YELLOW}$DB_NAME${NC}"
echo -e "User: ${YELLOW}$DB_USER${NC}"
echo -e "Credentials: ${YELLOW}/opt/ciso-assistant/.db-credentials${NC}"
echo ""
