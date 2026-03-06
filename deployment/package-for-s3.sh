#!/bin/bash
###############################################################################
# CISO Assistant - Package Script for S3 Deployment
#
# This script packages the CISO Assistant application for S3 upload and
# EC2 deployment without Docker.
#
# Usage:
#   ./package-for-s3.sh
#
# Output:
#   ciso-assistant-ec2-package-<timestamp>.tar.gz
#
# Upload to S3:
#   aws s3 cp ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/
#
###############################################################################

set -e

# Color output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

log_info() {
    echo -e "${GREEN}[INFO]${NC} $1"
}

log_warn() {
    echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# Get script directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

log_info "Project root: $PROJECT_ROOT"

# Create temporary packaging directory
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
PACKAGE_NAME="ciso-assistant-ec2-package-${TIMESTAMP}"
TEMP_DIR="/tmp/${PACKAGE_NAME}"

log_info "Creating package directory: $TEMP_DIR"

rm -rf $TEMP_DIR
mkdir -p $TEMP_DIR

###############################################################################
# 1. Copy Application Files
###############################################################################
log_info "Copying application files..."

# Copy backend
log_info "  - Backend files"
mkdir -p $TEMP_DIR/backend
rsync -a --exclude='__pycache__' \
         --exclude='*.pyc' \
         --exclude='*.pyo' \
         --exclude='.pytest_cache' \
         --exclude='*.egg-info' \
         --exclude='db/*.sqlite3' \
         --exclude='db/django_secret_key' \
         --exclude='.venv' \
         --exclude='venv' \
         $PROJECT_ROOT/backend/ $TEMP_DIR/backend/

# Copy frontend
log_info "  - Frontend files"
mkdir -p $TEMP_DIR/frontend
rsync -a --exclude='node_modules' \
         --exclude='build' \
         --exclude='.svelte-kit' \
         --exclude='dist' \
         --exclude='.pnpm-store' \
         $PROJECT_ROOT/frontend/ $TEMP_DIR/frontend/

# Copy deployment scripts
log_info "  - Deployment scripts"
cp "$SCRIPT_DIR/install-ec2-amazon-linux-2023.sh" $TEMP_DIR/
cp "$SCRIPT_DIR/test-installation.sh" $TEMP_DIR/ 2>/dev/null || log_warn "test-installation.sh not found"

# Copy documentation
log_info "  - Documentation"
cp $PROJECT_ROOT/README.md $TEMP_DIR/ 2>/dev/null || true
cp $PROJECT_ROOT/LICENSE* $TEMP_DIR/ 2>/dev/null || true

###############################################################################
# 2. Create deployment guide
###############################################################################
log_info "Creating deployment guide..."

cat > $TEMP_DIR/DEPLOYMENT_GUIDE.md <<'EOF'
# CISO Assistant - EC2 Deployment Guide (Amazon Linux 2023)

## Prerequisites

1. **EC2 Instance Requirements:**
   - Instance Type: t3.medium or larger (minimum 2 vCPU, 4 GB RAM)
   - OS: Amazon Linux 2023
   - Storage: 20 GB minimum (30 GB recommended)
   - Security Group: Allow inbound HTTP (80) and HTTPS (443)

2. **AWS CLI Configuration:**
   - Ensure AWS CLI is installed on your EC2 instance
   - Configure IAM role or credentials for S3 access

## Deployment Steps

### Step 1: Upload Package to S3

From your local machine:

```bash
# Upload the package
aws s3 cp ciso-assistant-ec2-package-*.tar.gz s3://your-bucket-name/

# Verify upload
aws s3 ls s3://your-bucket-name/
```

### Step 2: Prepare EC2 Instance

Connect to your EC2 instance:

```bash
ssh -i your-key.pem ec2-user@your-ec2-ip
```

Update the system:

```bash
sudo dnf update -y
```

### Step 3: Download and Extract Package

```bash
# Install AWS CLI if not present
sudo dnf install -y aws-cli

# Download package
aws s3 cp s3://your-bucket-name/ciso-assistant-ec2-package-*.tar.gz .

# Extract package
tar -xzf ciso-assistant-ec2-package-*.tar.gz
cd ciso-assistant-ec2-package-*/
```

### Step 4: Copy Application to /tmp

```bash
# Copy application files to expected location
sudo mkdir -p /tmp/ciso-assistant-community
sudo cp -r backend frontend /tmp/ciso-assistant-community/
```

### Step 5: Run Installation Script

```bash
# Make script executable
chmod +x install-ec2-amazon-linux-2023.sh

# Run installation (requires sudo)
sudo ./install-ec2-amazon-linux-2023.sh
```

The script will:
- Install all system dependencies
- Set up PostgreSQL database
- Install and configure the backend (Django)
- Install and build the frontend (SvelteKit)
- Set up Caddy reverse proxy
- Create systemd services for auto-start
- Configure firewall rules

Installation takes approximately 10-15 minutes.

### Step 6: Create Admin User

After installation completes:

```bash
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"
```

Follow the prompts to create your admin account.

### Step 7: Access Application

Open your browser and navigate to:
- `http://your-ec2-public-ip`

## Post-Installation

### Service Management

Check service status:
```bash
sudo systemctl status ciso-backend
sudo systemctl status ciso-frontend
sudo systemctl status ciso-huey
sudo systemctl status caddy
```

View logs:
```bash
# Backend logs
sudo journalctl -u ciso-backend -f

# Frontend logs
sudo journalctl -u ciso-frontend -f

# All services
sudo journalctl -u ciso-* -f
```

Restart services:
```bash
sudo systemctl restart ciso-backend
sudo systemctl restart ciso-frontend
sudo systemctl restart ciso-huey
sudo systemctl restart caddy
```

### Database Management

Backup database:
```bash
sudo -u postgres pg_dump ciso_assistant > backup-$(date +%Y%m%d).sql
```

Restore database:
```bash
sudo -u postgres psql ciso_assistant < backup-20240101.sql
```

### SSL/TLS Configuration (Production)

For production deployments, configure SSL with Let's Encrypt:

1. Update Caddyfile:
```bash
sudo nano /etc/caddy/Caddyfile
```

2. Change configuration to:
```
your-domain.com {
    reverse_proxy /api/* localhost:8000
    reverse_proxy /* localhost:3000
}
```

3. Restart Caddy:
```bash
sudo systemctl restart caddy
```

Caddy will automatically obtain and renew SSL certificates.

### Monitoring

Installation details are saved in:
```
/opt/ciso-assistant/INSTALLATION_INFO.txt
```

### Updating the Application

To update to a newer version:

1. Download new package from S3
2. Extract to temporary location
3. Stop services:
   ```bash
   sudo systemctl stop ciso-backend ciso-frontend ciso-huey
   ```
4. Backup database (see above)
5. Copy new files to /opt/ciso-assistant
6. Run migrations:
   ```bash
   sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py migrate"
   ```
7. Rebuild frontend if needed:
   ```bash
   sudo -u cisoapp bash -c "cd /opt/ciso-assistant/frontend && pnpm install && pnpm run build"
   ```
8. Start services:
   ```bash
   sudo systemctl start ciso-backend ciso-huey ciso-frontend
   ```

## Troubleshooting

### Backend Not Starting

Check logs:
```bash
sudo journalctl -u ciso-backend -n 100
```

Common issues:
- Database connection: Check PostgreSQL is running and credentials are correct
- Port conflicts: Ensure port 8000 is not in use

### Frontend Not Starting

Check logs:
```bash
sudo journalctl -u ciso-frontend -n 100
```

Common issues:
- Build errors: Rebuild frontend
- Port conflicts: Ensure port 3000 is not in use

### Database Connection Issues

Test PostgreSQL:
```bash
sudo -u postgres psql -c "\l"
```

Check backend can connect:
```bash
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py check"
```

### Performance Issues

Adjust Gunicorn workers in backend service:
```bash
sudo nano /etc/systemd/system/ciso-backend.service
# Change --workers value based on CPU cores (2-4 × cores)
sudo systemctl daemon-reload
sudo systemctl restart ciso-backend
```

## Security Recommendations

1. **Firewall:** Ensure only necessary ports (80, 443, 22) are open
2. **SSL:** Always use HTTPS in production (configure domain with Caddy)
3. **Database:** Use strong passwords (auto-generated during install)
4. **Updates:** Regularly update system packages
5. **Backups:** Implement automated database backups
6. **Monitoring:** Set up CloudWatch or other monitoring tools

## Support

For issues and questions:
- GitHub: https://github.com/intuitem/ciso-assistant-community
- Documentation: Check /opt/ciso-assistant/INSTALLATION_INFO.txt

EOF

###############################################################################
# 3. Create test script
###############################################################################
log_info "Creating test script..."

cat > $TEMP_DIR/test-installation.sh <<'EOF'
#!/bin/bash

# Test CISO Assistant installation

set -e

GREEN='\033[0;32m'
RED='\033[0;31m'
NC='\033[0m'

log_success() {
    echo -e "${GREEN}✓${NC} $1"
}

log_fail() {
    echo -e "${RED}✗${NC} $1"
}

echo "Testing CISO Assistant Installation"
echo "===================================="
echo ""

# Test PostgreSQL
if sudo systemctl is-active --quiet postgresql; then
    log_success "PostgreSQL is running"
else
    log_fail "PostgreSQL is not running"
fi

# Test backend service
if sudo systemctl is-active --quiet ciso-backend; then
    log_success "Backend service is running"
else
    log_fail "Backend service is not running"
fi

# Test frontend service
if sudo systemctl is-active --quiet ciso-frontend; then
    log_success "Frontend service is running"
else
    log_fail "Frontend service is not running"
fi

# Test Huey worker
if sudo systemctl is-active --quiet ciso-huey; then
    log_success "Huey worker is running"
else
    log_fail "Huey worker is not running"
fi

# Test Caddy
if sudo systemctl is-active --quiet caddy; then
    log_success "Caddy is running"
else
    log_fail "Caddy is not running"
fi

echo ""
echo "HTTP Endpoint Tests"
echo "==================="
echo ""

# Test backend API
if curl -f -s http://localhost:8000/api/build > /dev/null; then
    log_success "Backend API is responding (http://localhost:8000/api)"
else
    log_fail "Backend API is not responding"
fi

# Test frontend
if curl -f -s http://localhost:3000 > /dev/null; then
    log_success "Frontend is responding (http://localhost:3000)"
else
    log_fail "Frontend is not responding"
fi

# Test Caddy proxy
if curl -f -s http://localhost/ > /dev/null; then
    log_success "Caddy reverse proxy is working (http://localhost)"
else
    log_fail "Caddy reverse proxy is not working"
fi

echo ""
echo "Database Tests"
echo "=============="
echo ""

# Test database connection
if sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py check" &>/dev/null; then
    log_success "Database connection is working"
else
    log_fail "Database connection failed"
fi

echo ""
echo "===================================="
echo "Test completed"
EOF

chmod +x $TEMP_DIR/test-installation.sh

###############################################################################
# 4. Create package info file
###############################################################################

cat > $TEMP_DIR/PACKAGE_INFO.txt <<EOF
CISO Assistant EC2 Package
==========================

Package Name: ${PACKAGE_NAME}
Created: $(date)
Created By: $(whoami)@$(hostname)

Contents:
  - backend/          Backend application (Django)
  - frontend/         Frontend application (SvelteKit)
  - install-ec2-amazon-linux-2023.sh    Main installation script
  - test-installation.sh                Test script
  - DEPLOYMENT_GUIDE.md                 Complete deployment guide
  - PACKAGE_INFO.txt                    This file

Installation:
  1. Upload to S3
  2. Download on EC2 instance
  3. Extract archive
  4. Run install-ec2-amazon-linux-2023.sh

See DEPLOYMENT_GUIDE.md for detailed instructions.
EOF

###############################################################################
# 5. Create tarball
###############################################################################
log_info "Creating tarball..."

cd /tmp
tar -czf "${PACKAGE_NAME}.tar.gz" "${PACKAGE_NAME}"

OUTPUT_FILE="/tmp/${PACKAGE_NAME}.tar.gz"
FILE_SIZE=$(du -h "$OUTPUT_FILE" | cut -f1)

log_info "Package created successfully!"
log_info "  File: $OUTPUT_FILE"
log_info "  Size: $FILE_SIZE"

###############################################################################
# 6. Create upload instructions
###############################################################################

cat > "/tmp/${PACKAGE_NAME}-upload-instructions.txt" <<EOF
CISO Assistant Package Upload Instructions
===========================================

Package File: ${OUTPUT_FILE}
Package Size: ${FILE_SIZE}

To upload to S3:
----------------

1. Upload package:
   aws s3 cp ${OUTPUT_FILE} s3://YOUR-BUCKET-NAME/

2. Make package public (optional, for easier access):
   aws s3api put-object-acl --bucket YOUR-BUCKET-NAME --key ${PACKAGE_NAME}.tar.gz --acl public-read

3. Get download URL:
   aws s3 presign s3://YOUR-BUCKET-NAME/${PACKAGE_NAME}.tar.gz --expires-in 604800

On EC2 Instance:
----------------

1. Download package:
   aws s3 cp s3://YOUR-BUCKET-NAME/${PACKAGE_NAME}.tar.gz .

   OR (if public):
   wget https://YOUR-BUCKET-NAME.s3.amazonaws.com/${PACKAGE_NAME}.tar.gz

2. Extract:
   tar -xzf ${PACKAGE_NAME}.tar.gz
   cd ${PACKAGE_NAME}

3. Prepare application files:
   sudo mkdir -p /tmp/ciso-assistant-community
   sudo cp -r backend frontend /tmp/ciso-assistant-community/

4. Run installation:
   chmod +x install-ec2-amazon-linux-2023.sh
   sudo ./install-ec2-amazon-linux-2023.sh

5. Test installation:
   ./test-installation.sh

See DEPLOYMENT_GUIDE.md in the package for complete documentation.
EOF

log_info ""
log_info "========================================================================"
log_info "Upload instructions saved to: /tmp/${PACKAGE_NAME}-upload-instructions.txt"
log_info ""
log_info "Next steps:"
log_info "1. Upload to S3:"
log_info "   aws s3 cp $OUTPUT_FILE s3://your-bucket-name/"
log_info ""
log_info "2. On EC2 instance:"
log_info "   aws s3 cp s3://your-bucket-name/${PACKAGE_NAME}.tar.gz ."
log_info "   tar -xzf ${PACKAGE_NAME}.tar.gz"
log_info "   cd ${PACKAGE_NAME}"
log_info "   sudo mkdir -p /tmp/ciso-assistant-community"
log_info "   sudo cp -r backend frontend /tmp/ciso-assistant-community/"
log_info "   chmod +x install-ec2-amazon-linux-2023.sh"
log_info "   sudo ./install-ec2-amazon-linux-2023.sh"
log_info "========================================================================"

# Clean up temp directory (optional)
# rm -rf $TEMP_DIR
