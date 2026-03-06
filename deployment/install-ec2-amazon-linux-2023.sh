#!/bin/bash
###############################################################################
# CISO Assistant Community - Amazon Linux 2023 Installation Script
# 
# This script installs CISO Assistant on Amazon Linux 2023 without Docker.
# It sets up:
# - PostgreSQL database
# - Python backend (Django)
# - Node.js frontend (SvelteKit)
# - Caddy reverse proxy
# - Systemd services for auto-start
#
# Usage:
#   1. Copy this script to S3: aws s3 cp install-ec2-amazon-linux-2023.sh s3://your-bucket/
#   2. On EC2: aws s3 cp s3://your-bucket/install-ec2-amazon-linux-2023.sh .
#   3. Run: chmod +x install-ec2-amazon-linux-2023.sh && sudo ./install-ec2-amazon-linux-2023.sh
#
###############################################################################

set -e

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    log_error "Please run as root or with sudo"
    exit 1
fi

# Configuration variables
INSTALL_DIR="/opt/ciso-assistant"
APP_USER="cisoapp"
DB_NAME="ciso_assistant"
DB_USER="ciso_assistant"
DB_PASSWORD=$(openssl rand -base64 32)
DJANGO_SECRET_KEY=$(openssl rand -base64 48)
PUBLIC_URL="${PUBLIC_URL:-http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)}"

log_info "Starting CISO Assistant installation..."
log_info "Installation directory: $INSTALL_DIR"
log_info "Public URL: $PUBLIC_URL"

###############################################################################
# 1. System Update and Dependencies
###############################################################################
log_info "Updating system and installing dependencies..."

dnf update -y

# Fix curl/curl-minimal conflict by using --allowerasing
log_info "Installing system dependencies (resolving curl conflicts)..."
dnf install -y --allowerasing \
    git \
    python3.11 \
    python3.11-pip \
    python3.11-devel \
    postgresql15 \
    postgresql15-server \
    postgresql15-devel \
    gcc \
    gcc-c++ \
    make \
    cairo \
    pango \
    gdk-pixbuf2 \
    libffi-devel \
    shared-mime-info \
    openssl \
    openssl-devel \
    libxml2-devel \
    libxslt-devel \
    xmlsec1-devel \
    libtool-ltdl-devel \
    file-libs \
    wget

# Ensure curl is installed (curl-minimal is typically sufficient)
if ! command -v curl &> /dev/null; then
    log_warn "curl not found, installing..."
    dnf install -y curl || log_warn "curl installation failed, continuing with wget only"
fi

###############################################################################
# 2. Create Application User
###############################################################################
log_info "Creating application user..."

if ! id "$APP_USER" &>/dev/null; then
    useradd -r -m -s /bin/bash $APP_USER
    log_info "User $APP_USER created"
else
    log_warn "User $APP_USER already exists"
fi

###############################################################################
# 3. PostgreSQL Setup
###############################################################################
log_info "Setting up PostgreSQL..."

# Initialize PostgreSQL if not already done
if [ ! -f /var/lib/pgsql/data/PG_VERSION ]; then
    postgresql-setup --initdb
fi

# Start and enable PostgreSQL
systemctl start postgresql
systemctl enable postgresql

# Wait for PostgreSQL to be ready
sleep 5

# Create database and user
sudo -u postgres psql -tc "SELECT 1 FROM pg_database WHERE datname = '$DB_NAME'" | grep -q 1 || \
sudo -u postgres psql <<EOF
CREATE DATABASE $DB_NAME;
CREATE USER $DB_USER WITH PASSWORD '$DB_PASSWORD';
ALTER ROLE $DB_USER SET client_encoding TO 'utf8';
ALTER ROLE $DB_USER SET default_transaction_isolation TO 'read committed';
ALTER ROLE $DB_USER SET timezone TO 'UTC';
GRANT ALL PRIVILEGES ON DATABASE $DB_NAME TO $DB_USER;
\c $DB_NAME
GRANT ALL ON SCHEMA public TO $DB_USER;
EOF

log_info "PostgreSQL database and user created"

###############################################################################
# 4. Install Poetry for Python dependency management
###############################################################################
log_info "Installing Poetry..."

sudo -u $APP_USER bash -c "curl -sSL https://install.python-poetry.org | python3.11 -"
export PATH="/home/$APP_USER/.local/bin:$PATH"

###############################################################################
# 5. Clone or Extract Application
###############################################################################
log_info "Setting up application directory..."

mkdir -p $INSTALL_DIR
cd $INSTALL_DIR

# If running from a git repo, copy files
if [ -d "/tmp/ciso-assistant-community" ]; then
    log_info "Copying application from /tmp..."
    cp -r /tmp/ciso-assistant-community/* $INSTALL_DIR/
else
    log_warn "No application files found in /tmp. Please provide application source."
    log_info "Expected location: /tmp/ciso-assistant-community/"
    log_info "You can download from: https://github.com/intuitem/ciso-assistant-community"
    exit 1
fi

# Create necessary directories
mkdir -p $INSTALL_DIR/db
mkdir -p $INSTALL_DIR/logs
mkdir -p $INSTALL_DIR/static
mkdir -p $INSTALL_DIR/media

chown -R $APP_USER:$APP_USER $INSTALL_DIR

###############################################################################
# 6. Backend Setup
###############################################################################
log_info "Setting up backend..."

cd $INSTALL_DIR/backend

# Create environment file
cat > $INSTALL_DIR/backend/.env <<EOF
# Database Configuration
DB_ENGINE=django.db.backends.postgresql
POSTGRES_NAME=$DB_NAME
POSTGRES_USER=$DB_USER
POSTGRES_PASSWORD=$DB_PASSWORD
POSTGRES_HOST=localhost
POSTGRES_PORT=5432

# Django Configuration
DJANGO_SECRET_KEY=$DJANGO_SECRET_KEY
DJANGO_SETTINGS_MODULE=ciso_assistant.settings
DJANGO_DEBUG=False
ALLOWED_HOSTS=localhost,127.0.0.1,$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4),$(curl -s http://169.254.169.254/latest/meta-data/public-hostname)
CISO_ASSISTANT_URL=$PUBLIC_URL

# Security
CSRF_COOKIE_SECURE=False
SESSION_COOKIE_SECURE=False

# Authentication
AUTH_TOKEN_TTL=7200

# Gunicorn
GUNICORN_WORKERS=3
GUNICORN_TIMEOUT=100
EOF

chown $APP_USER:$APP_USER $INSTALL_DIR/backend/.env

# Install Python dependencies
log_info "Installing Python dependencies..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/backend && /home/$APP_USER/.local/bin/poetry install --no-dev --no-root"

# Run migrations and setup
log_info "Running database migrations..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/backend && source .env && /home/$APP_USER/.local/bin/poetry run python manage.py migrate"

log_info "Loading libraries..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/backend && source .env && /home/$APP_USER/.local/bin/poetry run python manage.py storelibraries"

log_info "Collecting static files..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/backend && source .env && /home/$APP_USER/.local/bin/poetry run python manage.py collectstatic --noinput"

###############################################################################
# 7. Install Node.js and pnpm
###############################################################################
log_info "Installing Node.js 20..."

curl -fsSL https://rpm.nodesource.com/setup_20.x | bash -
dnf install -y nodejs

# Install pnpm
npm install -g pnpm@10.16.1

###############################################################################
# 8. Frontend Setup
###############################################################################
log_info "Setting up frontend..."

cd $INSTALL_DIR/frontend

# Create environment file
cat > $INSTALL_DIR/frontend/.env <<EOF
PUBLIC_BACKEND_API_URL=http://localhost:8000/api
ORIGIN=$PUBLIC_URL
EOF

chown $APP_USER:$APP_USER $INSTALL_DIR/frontend/.env

# Install dependencies
log_info "Installing frontend dependencies..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/frontend && pnpm install"

# Build frontend
log_info "Building frontend (this may take a few minutes)..."
sudo -u $APP_USER bash -c "cd $INSTALL_DIR/frontend && pnpm run build"

###############################################################################
# 9. Install Caddy
###############################################################################
log_info "Installing Caddy web server..."

dnf install -y 'dnf-command(copr)'
dnf copr enable -y @caddy/caddy
dnf install -y caddy

# Create Caddyfile
cat > /etc/caddy/Caddyfile <<EOF
{
    auto_https off
}

:80 {
    reverse_proxy /api/* localhost:8000
    reverse_proxy /* localhost:3000
    
    encode gzip
    
    log {
        output file /var/log/caddy/access.log
        format json
    }
}
EOF

systemctl enable caddy

###############################################################################
# 10. Create Systemd Services
###############################################################################
log_info "Creating systemd services..."

# Backend service
cat > /etc/systemd/system/ciso-backend.service <<EOF
[Unit]
Description=CISO Assistant Backend (Gunicorn)
After=network.target postgresql.service
Requires=postgresql.service

[Service]
Type=notify
User=$APP_USER
Group=$APP_USER
WorkingDirectory=$INSTALL_DIR/backend
EnvironmentFile=$INSTALL_DIR/backend/.env
ExecStart=/home/$APP_USER/.local/bin/poetry run gunicorn \\
    --chdir $INSTALL_DIR/backend/ciso_assistant \\
    --bind 127.0.0.1:8000 \\
    --workers 3 \\
    --timeout 100 \\
    --keep-alive 30 \\
    --limit-request-line 5120 \\
    --access-logfile $INSTALL_DIR/logs/gunicorn-access.log \\
    --error-logfile $INSTALL_DIR/logs/gunicorn-error.log \\
    --log-level info \\
    ciso_assistant.wsgi:application
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Huey worker service (background tasks)
cat > /etc/systemd/system/ciso-huey.service <<EOF
[Unit]
Description=CISO Assistant Background Worker (Huey)
After=network.target postgresql.service ciso-backend.service
Requires=postgresql.service

[Service]
Type=simple
User=$APP_USER
Group=$APP_USER
WorkingDirectory=$INSTALL_DIR/backend
EnvironmentFile=$INSTALL_DIR/backend/.env
ExecStart=/home/$APP_USER/.local/bin/poetry run python manage.py run_huey -w 2 --scheduler-interval 60
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Frontend service
cat > /etc/systemd/system/ciso-frontend.service <<EOF
[Unit]
Description=CISO Assistant Frontend (SvelteKit)
After=network.target

[Service]
Type=simple
User=$APP_USER
Group=$APP_USER
WorkingDirectory=$INSTALL_DIR/frontend
Environment="NODE_ENV=production"
Environment="PORT=3000"
Environment="HOST=127.0.0.1"
EnvironmentFile=$INSTALL_DIR/frontend/.env
ExecStart=/usr/bin/node $INSTALL_DIR/frontend/build/index.js
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
EOF

# Reload systemd
systemctl daemon-reload

###############################################################################
# 11. Configure Firewall
###############################################################################
log_info "Configuring firewall..."

if systemctl is-active --quiet firewalld; then
    firewall-cmd --permanent --add-service=http
    firewall-cmd --permanent --add-service=https
    firewall-cmd --reload
    log_info "Firewall configured"
else
    log_warn "Firewalld not active, skipping firewall configuration"
fi

###############################################################################
# 12. Start Services
###############################################################################
log_info "Starting services..."

systemctl start ciso-backend
systemctl enable ciso-backend

systemctl start ciso-huey
systemctl enable ciso-huey

systemctl start ciso-frontend
systemctl enable ciso-frontend

systemctl restart caddy

###############################################################################
# 13. Health Check
###############################################################################
log_info "Performing health check..."

sleep 10

# Check backend
if curl -f http://localhost:8000/api/build &>/dev/null; then
    log_info "Backend is responding ✓"
else
    log_error "Backend health check failed"
fi

# Check frontend
if curl -f http://localhost:3000 &>/dev/null; then
    log_info "Frontend is responding ✓"
else
    log_error "Frontend health check failed"
fi

# Check Caddy
if curl -f http://localhost/ &>/dev/null; then
    log_info "Caddy reverse proxy is responding ✓"
else
    log_error "Caddy health check failed"
fi

###############################################################################
# 14. Create Installation Summary
###############################################################################

cat > $INSTALL_DIR/INSTALLATION_INFO.txt <<EOF
================================================================================
CISO Assistant Installation Summary
================================================================================

Installation Date: $(date)
Installation Directory: $INSTALL_DIR

Database Configuration:
  - Database Name: $DB_NAME
  - Database User: $DB_USER
  - Database Password: $DB_PASSWORD
  - PostgreSQL Version: $(sudo -u postgres psql --version | head -n1)

Application URLs:
  - Public URL: $PUBLIC_URL
  - Backend API: http://localhost:8000/api
  - Frontend: http://localhost:3000

Services:
  - Backend: ciso-backend.service
  - Background Worker: ciso-huey.service
  - Frontend: ciso-frontend.service
  - Reverse Proxy: caddy.service

Useful Commands:
  - Check backend status: systemctl status ciso-backend
  - Check frontend status: systemctl status ciso-frontend
  - View backend logs: journalctl -u ciso-backend -f
  - View frontend logs: journalctl -u ciso-frontend -f
  - Restart all services: systemctl restart ciso-backend ciso-huey ciso-frontend caddy

Create Superuser:
  sudo -u $APP_USER bash -c "cd $INSTALL_DIR/backend && source .env && /home/$APP_USER/.local/bin/poetry run python manage.py createsuperuser"

Backup Database:
  sudo -u postgres pg_dump $DB_NAME > backup.sql

Restore Database:
  sudo -u postgres psql $DB_NAME < backup.sql

================================================================================
EOF

chown $APP_USER:$APP_USER $INSTALL_DIR/INSTALLATION_INFO.txt

###############################################################################
# 15. Display Summary
###############################################################################

log_info "========================================================================"
log_info "Installation completed successfully!"
log_info "========================================================================"
echo ""
log_info "Access CISO Assistant at: $PUBLIC_URL"
echo ""
log_info "To create an admin user, run:"
echo "  sudo -u $APP_USER bash -c \"cd $INSTALL_DIR/backend && source .env && /home/$APP_USER/.local/bin/poetry run python manage.py createsuperuser\""
echo ""
log_info "Installation details saved to: $INSTALL_DIR/INSTALLATION_INFO.txt"
echo ""
log_info "Service status:"
systemctl status ciso-backend --no-pager -l | grep "Active:"
systemctl status ciso-frontend --no-pager -l | grep "Active:"
systemctl status ciso-huey --no-pager -l | grep "Active:"
systemctl status caddy --no-pager -l | grep "Active:"
echo ""
log_info "========================================================================"
