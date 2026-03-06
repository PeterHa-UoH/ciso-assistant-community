#!/bin/bash
###############################################################################
# CISO Assistant - Fresh Deployment Base Setup
# EC2: Amazon Linux 2023, t3.xlarge
# Public IP: 13.251.15.11
# Internal IP: 10.0.2.99
#
# This script prepares the base system for CISO Assistant deployment
# Design: IP-agnostic configuration for easy migration
###############################################################################

set -e

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Get IPs dynamically
get_current_ips() {
    TOKEN=$(curl -sS -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null || echo "")
    if [ -n "$TOKEN" ]; then
        PUBLIC_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null)
        PRIVATE_IP=$(curl -sS -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/local-ipv4 2>/dev/null)
    else
        PUBLIC_IP="13.251.15.11"
        PRIVATE_IP="10.0.2.99"
    fi
}

echo -e "${BLUE}================================================================${NC}"
echo -e "${BLUE}  CISO Assistant - Fresh Deployment (Phase 1: Base Setup)${NC}"
echo -e "${BLUE}================================================================${NC}"
echo ""

if [[ $EUID -ne 0 ]]; then
   echo -e "${RED}Error: Must run as root or with sudo${NC}"
   exit 1
fi

get_current_ips
echo -e "${GREEN}Current Configuration:${NC}"
echo -e "  Public IP:  ${YELLOW}$PUBLIC_IP${NC}"
echo -e "  Private IP: ${YELLOW}$PRIVATE_IP${NC}"
echo ""

#######################################
# 1. System Updates
#######################################
echo -e "${YELLOW}[1/10] Updating System Packages...${NC}"
dnf update -y
echo -e "${GREEN}✓${NC} System updated"

#######################################
# 2. Install Base Dependencies
#######################################
echo -e "\n${YELLOW}[2/10] Installing Base Dependencies...${NC}"
dnf install -y git wget vim jq htop tree

echo -e "${GREEN}✓${NC} Base tools installed (curl already present)"

#######################################
# 3. Install Python 3.12
#######################################
echo -e "\n${YELLOW}[3/10] Installing Python 3.12...${NC}"
dnf install -y python3.12 python3.12-pip python3.12-devel
python3.12 -m pip install --upgrade pip
echo -e "${GREEN}✓${NC} Python 3.12 installed: $(python3.12 --version)"

#######################################
# 4. Install Node.js 20 LTS
#######################################
echo -e "\n${YELLOW}[4/10] Installing Node.js 20 LTS...${NC}"
curl -fsSL https://rpm.nodesource.com/setup_20.x | bash - >/dev/null 2>&1
dnf install -y nodejs >/dev/null 2>&1
npm install -g npm@latest >/dev/null 2>&1
echo -e "${GREEN}✓${NC} Node.js installed: $(node --version)"
echo -e "${GREEN}✓${NC} NPM installed: $(npm --version)"

#######################################
# 5. Install PostgreSQL 15
#######################################
echo -e "\n${YELLOW}[5/10] Installing PostgreSQL 15...${NC}"
dnf install -y postgresql15 postgresql15-server postgresql15-contrib >/dev/null 2>&1

# Only init if not already initialized
if [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
    postgresql-setup --initdb >/dev/null 2>&1
    echo -e "${GREEN}✓${NC} PostgreSQL database initialized"
else
    echo -e "${GREEN}✓${NC} PostgreSQL already initialized"
fi

systemctl enable postgresql >/dev/null 2>&1
systemctl start postgresql >/dev/null 2>&1
echo -e "${GREEN}✓${NC} PostgreSQL 15 installed and running"

#######################################
# 6. Install Caddy
#######################################
echo -e "\n${YELLOW}[6/10] Installing Caddy Web Server...${NC}"
# Amazon Linux 2023 - install from Caddy's official binary
CADDY_VERSION="2.7.6"
wget -q "https://github.com/caddyserver/caddy/releases/download/v${CADDY_VERSION}/caddy_${CADDY_VERSION}_linux_amd64.tar.gz" -O /tmp/caddy.tar.gz
tar -xzf /tmp/caddy.tar.gz -C /tmp
mv /tmp/caddy /usr/bin/caddy
chmod +x /usr/bin/caddy
rm /tmp/caddy.tar.gz

# Create Caddy user and directories
groupadd --system caddy 2>/dev/null || true
useradd --system --gid caddy --create-home --home-dir /var/lib/caddy --shell /usr/sbin/nologin caddy 2>/dev/null || true
mkdir -p /etc/caddy /var/lib/caddy /var/log/caddy
chown -R caddy:caddy /etc/caddy /var/lib/caddy /var/log/caddy

# Create systemd service
cat > /etc/systemd/system/caddy.service << 'EOFCADDY'
[Unit]
Description=Caddy
Documentation=https://caddyserver.com/docs/
After=network.target network-online.target
Requires=network-online.target

[Service]
Type=notify
User=caddy
Group=caddy
ExecStart=/usr/bin/caddy run --environ --config /etc/caddy/Caddyfile
ExecReload=/usr/bin/caddy reload --config /etc/caddy/Caddyfile --force
TimeoutStopSec=5s
LimitNOFILE=1048576
PrivateTmp=true
ProtectSystem=full
AmbientCapabilities=CAP_NET_BIND_SERVICE

[Install]
WantedBy=multi-user.target
EOFCADDY

systemctl daemon-reload
systemctl enable caddy
echo -e "${GREEN}✓${NC} Caddy installed: $(caddy version)"

#######################################
# 7. Create Application User
#######################################
echo -e "\n${YELLOW}[7/10] Creating Application User...${NC}"
if ! id cisoapp &>/dev/null; then
    useradd -r -m -s /bin/bash cisoapp
    echo -e "${GREEN}✓${NC} User 'cisoapp' created"
else
    echo -e "${YELLOW}⚠${NC} User 'cisoapp' already exists"
fi

#######################################
# 8. Create Directory Structure
#######################################
echo -e "\n${YELLOW}[8/10] Creating Directory Structure...${NC}"
mkdir -p /opt/ciso-assistant
mkdir -p /opt/ciso-assistant/.deployment-log
mkdir -p /opt/ciso-assistant/backups
mkdir -p /var/log/ciso-assistant

chown -R cisoapp:cisoapp /opt/ciso-assistant
chown -R cisoapp:cisoapp /var/log/ciso-assistant

echo -e "${GREEN}✓${NC} Directory structure created"

#######################################
# 9. Clone Repository
#######################################
echo -e "\n${YELLOW}[9/10] Cloning CISO Assistant Repository...${NC}"
cd /opt/ciso-assistant

if [ -d "ciso-assistant-community" ]; then
    echo -e "${YELLOW}⚠${NC} Repository already exists, pulling latest..."
    cd ciso-assistant-community
    sudo -u cisoapp git pull
else
    sudo -u cisoapp git clone https://github.com/intuitem/ciso-assistant-community.git
    echo -e "${GREEN}✓${NC} Repository cloned"
fi

# Fix ownership and git safe directory warning
chown -R cisoapp:cisoapp /opt/ciso-assistant/ciso-assistant-community
cd /opt/ciso-assistant/ciso-assistant-community
sudo -u cisoapp git config --global --add safe.directory /opt/ciso-assistant/ciso-assistant-community 2>/dev/null || true
REPO_VERSION=$(sudo -u cisoapp git describe --tags --always 2>/dev/null || echo "latest")
echo -e "${GREEN}✓${NC} Repository version: $REPO_VERSION"

#######################################
# 10. Create IP Configuration File
#######################################
echo -e "\n${YELLOW}[10/10] Creating IP Configuration...${NC}"

cat > /opt/ciso-assistant/.ip-config << EOF
# CISO Assistant IP Configuration
# Auto-generated on $(date)
# This file is sourced by all deployment scripts

PUBLIC_IP=$PUBLIC_IP
PRIVATE_IP=$PRIVATE_IP

# Current active IP (change this when migrating to internal network)
ACTIVE_IP=\$PUBLIC_IP

# Future internal network IP (update when migrating)
INTERNAL_REGION_IP=""

# Helper function to get current IP
get_active_ip() {
    if [ -n "\$INTERNAL_REGION_IP" ]; then
        echo "\$INTERNAL_REGION_IP"
    else
        echo "\$ACTIVE_IP"
    fi
}

export PUBLIC_IP PRIVATE_IP ACTIVE_IP INTERNAL_REGION_IP
EOF

chmod 644 /opt/ciso-assistant/.ip-config
echo -e "${GREEN}✓${NC} IP configuration created: /opt/ciso-assistant/.ip-config"

#######################################
# Documentation: Base Setup
#######################################
echo -e "\n${YELLOW}Creating Base Setup Documentation...${NC}"

cat > /opt/ciso-assistant/.deployment-log/00-infrastructure.md << EOF
# CISO Assistant Deployment - Infrastructure

## EC2 Instance Details
- **Instance Type**: t3.xlarge
- **OS**: Amazon Linux 2023
- **RAM**: 8GB
- **Storage**: 100GB GP3
- **Region**: ap-southeast-1

## Network Configuration
- **Elastic IP**: $PUBLIC_IP
- **Private IP**: $PRIVATE_IP
- **Security Group Ports**: 22, 80, 443

## IP Migration Strategy
- Configuration stored in: \`/opt/ciso-assistant/.ip-config\`
- To migrate to internal network:
  1. Update \`INTERNAL_REGION_IP\` in \`.ip-config\`
  2. Run: \`sudo /opt/ciso-assistant/scripts/update-ip.sh\`
  3. Restart services

## Created: $(date)
EOF

cat > /opt/ciso-assistant/.deployment-log/01-base-system.md << EOF
# CISO Assistant Deployment - Base System

## Installed Packages

### System Tools
- git, wget, curl, vim, jq
- htop, ncdu, tree

### Python
- Version: $(python3.12 --version)
- Package Manager: pip $(python3.12 -m pip --version | awk '{print $2}')

### Node.js
- Version: $(node --version)
- NPM: $(npm --version)

### PostgreSQL
- Version: PostgreSQL 15
- Service: Enabled and started

### Caddy
- Version: $(caddy version | head -1)
- Service: Enabled (not started yet)

## Directory Structure
\`\`\`
/opt/ciso-assistant/
├── .ip-config                    # IP configuration
├── .deployment-log/              # Deployment documentation
├── backups/                      # Backup directory
├── ciso-assistant-community/     # Git repository
│   ├── backend/                  # Django backend
│   └── frontend/                 # SvelteKit frontend
└── scripts/                      # Utility scripts

/var/log/ciso-assistant/          # Application logs
\`\`\`

## Application User
- Username: cisoapp
- Home: /home/cisoapp
- Owns: /opt/ciso-assistant, /var/log/ciso-assistant

## Repository
- Source: https://github.com/intuitem/ciso-assistant-community
- Version: $REPO_VERSION
- Location: /opt/ciso-assistant/ciso-assistant-community

## Created: $(date)
EOF

echo -e "${GREEN}✓${NC} Documentation created"

#######################################
# Summary
#######################################
echo -e "\n${GREEN}================================================================${NC}"
echo -e "${GREEN}✅ BASE SETUP COMPLETE!${NC}"
echo -e "${GREEN}================================================================${NC}"
echo ""
echo -e "${BLUE}What was installed:${NC}"
echo -e "  ✓ System packages updated"
echo -e "  ✓ Python 3.12 with pip"
echo -e "  ✓ Node.js 20 LTS with npm"
echo -e "  ✓ PostgreSQL 15"
echo -e "  ✓ Caddy web server"
echo -e "  ✓ Application user (cisoapp)"
echo -e "  ✓ Directory structure"
echo -e "  ✓ CISO Assistant repository cloned"
echo -e "  ✓ IP configuration system"
echo -e "  ✓ Documentation initialized"
echo ""
echo -e "${BLUE}Network Configuration:${NC}"
echo -e "  Public IP:  ${YELLOW}$PUBLIC_IP${NC}"
echo -e "  Private IP: ${YELLOW}$PRIVATE_IP${NC}"
echo -e "  Config File: ${YELLOW}/opt/ciso-assistant/.ip-config${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "  1. Backend deployment (PostgreSQL, Django, Gunicorn)"
echo -e "  2. Frontend deployment (Node.js, SvelteKit build)"
echo -e "  3. Caddy configuration (reverse proxy)"
echo -e "  4. Service integration and testing"
echo ""
echo -e "${GREEN}Ready for Phase 2: Component Deployment${NC}"
echo -e "${GREEN}Documentation: /opt/ciso-assistant/.deployment-log/${NC}"
echo ""
EOF

chmod +x /opt/ciso-assistant/ciso-assistant-community/deployment/fresh-deploy-base-setup.sh
