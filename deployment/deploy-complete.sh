#!/bin/bash
# Complete Deployment Script for CISO Assistant to ap-southeast-1
# Uses local AWS credentials and creates standalone installation

set -euo pipefail

echo "🚀 Starting complete deployment process..."

# Step 1: Create package
echo "📦 Creating deployment package..."
./package.sh

# Step 2: Upload to S3 using local credentials
echo "📤 Uploading to S3 (ap-southeast-1)..."
./deploy-with-credentials.sh --bucket "$1" --embed --force

echo "✅ Deployment completed!"
