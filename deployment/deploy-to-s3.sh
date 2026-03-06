#!/bin/bash

# CISO Assistant Deployment Script
# Packages and uploads the application to S3 for cloud deployment

set -euo pipefail

# Configuration
S3_BUCKET=""
S3_REGION="ap-southeast-1"
PACKAGE_NAME="ciso-assistant-community"
DRY_RUN=false
FORCE_OVERWRITE=false

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Usage function
usage() {
    echo "Usage: $0 --bucket BUCKET [--region REGION] [--force] [--dry-run]"
    echo ""
    echo "Required:"
    echo "  --bucket BUCKET    S3 bucket name for deployment"
    echo ""
    echo "Optional:"
    echo "  --region REGION    AWS region (default: us-east-1)"
    echo "  --force           Overwrite existing files"
    echo "  --dry-run         Show what would be uploaded without doing it"
    echo "  --help            Show this help message"
    echo ""
    echo "Example:"
    echo "  $0 --bucket my-deployment-bucket --region us-west-2 --force"
    exit 1
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --bucket)
            S3_BUCKET="$2"
            shift 2
            ;;
        --region)
            S3_REGION="$2"
            shift 2
            ;;
        --force)
            FORCE_OVERWRITE=true
            shift
            ;;
        --dry-run)
            DRY_RUN=true
            shift
            ;;
        --help)
            usage
            ;;
        *)
            echo "Unknown option: $1"
            usage
            ;;
    esac
done

# Validate arguments
if [[ -z "$S3_BUCKET" ]]; then
    echo -e "${RED}Error: --bucket is required${NC}"
    usage
fi

# Check AWS CLI
if ! command -v aws >/dev/null 2>&1; then
    echo -e "${RED}Error: AWS CLI is not installed${NC}"
    exit 1
fi

# Check if bucket exists
echo -e "${BLUE}🔍 Checking S3 bucket: $S3_BUCKET${NC}"
if ! aws s3 ls "s3://$S3_BUCKET" >/dev/null 2>&1; then
    echo -e "${RED}Error: S3 bucket '$S3_BUCKET' does not exist or is not accessible${NC}"
    exit 1
fi

# Package the application
echo -e "${YELLOW}📦 Packaging application...${NC}"
if ! ./deployment/package.sh; then
    echo -e "${RED}Error: Failed to create package${NC}"
    exit 1
fi

# Find the latest package
PACKAGE_DIR="deployment/packages"
LATEST_PACKAGE=$(ls -t "$PACKAGE_DIR"/${PACKAGE_NAME}-*.tar.gz | head -1)
if [[ -z "$LATEST_PACKAGE" ]]; then
    echo -e "${RED}Error: No package found in $PACKAGE_DIR${NC}"
    exit 1
fi

PACKAGE_FILE=$(basename "$LATEST_PACKAGE")
S3_KEY="ciso-assistant/packages/$PACKAGE_FILE"
S3_URL="s3://$S3_BUCKET/$S3_KEY"

echo -e "${BLUE}📋 Package details:${NC}"
echo "   📁 File: $PACKAGE_FILE"
echo "   📊 Size: $(du -h "$LATEST_PACKAGE" | cut -f1)"
echo "   🗂️  S3 Key: $S3_KEY"
echo "   🌐 S3 URL: $S3_URL"
echo "   📍 Region: $S3_REGION"

# Check if file already exists
if aws s3 ls "$S3_URL" >/dev/null 2>&1 && ! $FORCE_OVERWRITE; then
    echo -e "${YELLOW}⚠️  File already exists in S3. Use --force to overwrite${NC}"
    exit 1
fi

# Upload or dry run
if $DRY_RUN; then
    echo -e "${BLUE}🔍 DRY RUN: Would upload to S3${NC}"
    echo -e "${BLUE}📋 Upload command: aws s3 cp \"$LATEST_PACKAGE\" \"$S3_URL\"${NC}"
else
    echo -e "${YELLOW}📤 Uploading to S3...${NC}"
    
    # Upload package
    aws s3 cp "$LATEST_PACKAGE" "$S3_URL" \
        --region "$S3_REGION" \
        --metadata "version=$(date +%Y%m%d-%H%M%S),source=ciso-assistant-deploy" \
        --content-type "application/gzip"
    
    # Generate presigned URL
    echo -e "${BLUE}🔗 Generating presigned URL (1 hour expiry)...${NC}"
    PRESIGNED_URL=$(aws s3 presign "$S3_URL" --expires-in 3600)
    
    echo -e "${GREEN}✅ Upload completed successfully!${NC}"
    echo ""
    echo -e "${BLUE}📋 Deployment Commands:${NC}"
    echo "   # Install on Amazon Linux 2023:"
    echo "   $PRESIGNED_URL | sudo bash"
    echo ""
    echo "   # Or manually:"
    echo "   curl -fsSL \"$PRESIGNED_URL\" | sudo bash"
    echo ""
    echo -e "${BLUE}🔐 Presigned URL (1 hour):${NC}"
    echo "   $PRESIGNED_URL"
fi

echo -e "${GREEN}🎉Deployment package ready!${NC}"
