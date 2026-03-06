#!/bin/bash

# CISO Assistant Cloud Deployment Package Builder
# This script packages the application for S3 deployment

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${BLUE}🚀 CISO Assistant Cloud Deployment Package Builder${NC}"
echo -e "${BLUE}================================================${NC}"

# Configuration
PACKAGE_NAME="ciso-assistant-community"
PACKAGE_VERSION="latest"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")
PACKAGE_DIR="deployment/packages"
PACKAGE_FILE="${PACKAGE_NAME}-${PACKAGE_VERSION}-${TIMESTAMP}.tar.gz"

# Create package directory
echo -e "${YELLOW}📦 Creating deployment package...${NC}"
mkdir -p "${PACKAGE_DIR}"

# Create package temp directory
TEMP_DIR="${PACKAGE_DIR}/temp_${TIMESTAMP}"
mkdir -p "${TEMP_DIR}"

# Copy essential files (excluding development artifacts)
echo -e "${YELLOW}📋 Copying application files...${NC}"
cp -r backend "${TEMP_DIR}/"
cp -r frontend "${TEMP_DIR}/"
cp -r config "${TEMP_DIR}/"
cp -r dispatcher "${TEMP_DIR}/"
cp -r cli "${TEMP_DIR}/"
cp docker-compose*.sh "${TEMP_DIR}/"
cp docker-compose*.yml "${TEMP_DIR}/"
cp -r config/templates "${TEMP_DIR}/config/"
cp Caddyfile "${TEMP_DIR}/"
cp README.md "${TEMP_DIR}/"
cp LICENSE.md "${TEMP_DIR}/"

# Add cloud deployment scripts
echo -e "${YELLOW}☁️  Adding cloud deployment scripts...${NC}"
cp deployment/install-cloud.sh "${TEMP_DIR}/install.sh"
cp deployment/docker-compose-cloud.yml "${TEMP_DIR}/"
cp deployment/cloud-config.env "${TEMP_DIR}/"

# Create deployment metadata
echo -e "${YELLOW}📝 Creating deployment metadata...${NC}"
cat > "${TEMP_DIR}/deployment-manifest.json" << EOF
{
  "application": "CISO Assistant Community",
  "version": "${PACKAGE_VERSION}",
  "package_date": "$(date -Iseconds)",
  "package_timestamp": "${TIMESTAMP}",
  "supported_platforms": ["amazon_linux_2023", "ubuntu_22.04", "rhel_9"],
  "requirements": {
    "docker": ">=20.10",
    "docker_compose": ">=2.0",
    "memory": ">=4GB",
    "disk": ">=20GB"
  },
  "ports": {
    "https": 8443,
    "api": 8000,
    "frontend": 3000
  },
  "default_config": {
    "database": "sqlite",
    "proxy": "caddy",
    "ssl": "self_signed"
  }
}
EOF

# Create installation verification script
cat > "${TEMP_DIR}/verify-installation.sh" << 'EOF'
#!/bin/bash
echo "Verifying CISO Assistant installation..."

# Check if containers are running
if ! docker ps | grep -q "backend\|huey\|frontend\|caddy"; then
    echo "❌ Error: CISO Assistant containers are not running"
    exit 1
fi

# Check if application responds
if ! curl -f -s -k https://localhost:8443/ > /dev/null; then
    echo "❌ Error: CISO Assistant is not responding on port 8443"
    exit 1
fi

echo "✅ CISO Assistant is running successfully!"
echo "🌐 Access it at: https://localhost:8443"
EOF
chmod +x "${TEMP_DIR}/verify-installation.sh"

# Create package
cd "${TEMP_DIR}"
echo -e "${YELLOW}🗜️  Creating tarball package...${NC}"
tar -czf "../${PACKAGE_FILE}" .

# Cleanup temp directory
cd "../.."
rm -rf "${TEMP_DIR}"

echo -e "${GREEN}✅ Package created successfully!${NC}"
echo -e "${GREEN}📦 Package file: ${PACKAGE_DIR}/${PACKAGE_FILE}${NC}"
if command -v gdu >/dev/null 2>&1; then
    echo -e "${BLUE}📊 Package size: $(gdu -h ${PACKAGE_DIR}/${PACKAGE_FILE} | cut -f1)${NC}"
else
    echo -e "${BLUE}📊 Package size: $(du -h ${PACKAGE_DIR}/${PACKAGE_FILE} | cut -f1)${NC}"
fi

# Generate upload command
cat > "${PACKAGE_DIR}/upload-command.sh" << EOF
#!/bin/bash
# Upload deployment package to S3

S3_BUCKET="your-s3-bucket-name"
S3_KEY="ciso-assistant/packages/${PACKAGE_FILE}"

echo "Uploading to S3: s3://\${S3_BUCKET}/\${S3_KEY}"
aws s3 cp "${PACKAGE_FILE}" "s3://\${S3_BUCKET}/\${S3_KEY}"

echo "Generating presigned URL (valid for 1 hour):"
aws s3 presign "s3://\${S3_BUCKET}/\${S3_KEY}" --expires-in 3600
EOF
chmod +x "${PACKAGE_DIR}/upload-command.sh"

echo -e "${YELLOW}🔗 To upload to S3, run: ${PACKAGE_DIR}/upload-command.sh${NC}"
echo -e "${BLUE}💡 Edit the bucket name in upload-command.sh before running${NC}"
