#!/bin/bash

# Upload deployment package to S3

S3_BUCKET="your-s3-bucket-name"
S3_KEY="ciso-assistant/packages/ciso-assistant-community-latest-20251028_212822.tar.gz"

echo "Uploading to S3: s3://${S3_BUCKET}/${S3_KEY}"
aws s3 cp "ciso-assistant-community-latest-20251028_212822.tar.gz" "s3://${S3_BUCKET}/${S3_KEY}"

echo "Generating presigned URL (valid for 1 hour):"
aws s3 presign "s3://${S3_BUCKET}/${S3_KEY}" --expires-in 3600
