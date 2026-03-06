#!/bin/bash

# CISO Assistant SSM Manager Deployment Script
# Deploys CISO Assistant using SSM Manager directly from S3

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

# Configuration
S3_BUCKET=""
S3_REGION="ap-southeast-1"
PROFILE="default"
DRY_RUN=false
EC2_INSTANCE_ID=""

# Function to show usage
usage() {
    echo "Usage: $0 --bucket BUCKET [--instance-id ID] [--profile PROFILE] [--dry-run] [--help]"
    echo ""
    echo "Required:"
    echo "  --bucket BUCKET    S3 bucket containing deployment package"
    echo ""
    echo "Optional:"
    echo "  --instance-id ID   Specific EC2 instance ID (if not provided, will list available instances)"
    echo "  --profile PROFILE  AWS profile (default: default)"
    echo "  --region REGION    AWS region (default: ap-southeast-1)"
    echo "  --dry-run         Show commands without executing"
    echo "  --help            Show this help message"
    echo ""
    echo "Examples:"
    echo "  $0 --bucket my-deployment-bucket"
    echo "  $0 --bucket my-deployment-bucket --instance-id i-0123456789abcdef0"
    exit 1
}

# Function to list available EC2 instances
list_instances() {
    echo -e "${BLUE}🔍 Finding available EC2 instances...${NC}"
    
    local instances
    instances=$(aws ec2 describe-instances \
        --filters "Name=instance-state-name,Values=running" \
        --query "Reservations[*].Instances[*].[InstanceId,InstanceId,PublicIpAddress,PrivateIpAddress,InstanceType,Tags[?Key=='Name'].Value]" \
        --output text \
        --region "$S3_REGION" 2>/dev/null | grep -v "None")
    
    if [[ -z "$instances" ]]; then
        echo -e "${RED}❌ No running EC2 instances found in region $S3_REGION${NC}"
        exit 1
    fi
    
    echo -e "${GREEN}📋 Available EC2 instances:${NC}"
    echo "   ID           | Public IP     | Private IP    | Type    | Name"
    echo "   ------------|---------------|---------------|---------|----------------------"
    
    while IFS=$'\t' read -r instance_id public_ip private_ip instance_type name; do
        printf "   %-12s | %-13s | %-13s | %-7s | %-20s\n" \
            "$instance_id" "${public_ip:-N/A}" "${private_ip:-N/A}" "$instance_type" "${name:-N/A}"
    done <<< "$instances"
    
    echo ""
    echo -e "${YELLOW}💡 To deploy to specific instance, use --instance-id ID${NC}"
}

# Function to check SSM access
check_ssm_access() {
    echo -e "${BLUE}🔍 Checking SSM access...${NC}"
    
    if ! aws ssm describe-parameters --region "$S3_REGION" >/dev/null 2>&1; then
        echo -e "${RED}❌ SSM API access denied. Check your IAM permissions.${NC}"
        echo -e "${YELLOW}Required permissions: ssm:SendCommand, ssm:ListCommandInvocations${NC}"
        exit 1
    fi
    
    echo -e "${GREEN}✅ SSM access verified${NC}"
}

# Function to deploy via SSM
deploy_via_ssm() {
    local instance_id="$1"
    local standalone_url=$(aws s3 presign "s3://$S3_BUCKET/ciso-assistant/packages/$LATEST_PACKAGE_NAME" --expires-in 3600)
    
    # Create SSM document content
    local ssm_document='{
        "schemaVersion": "2.2",
        "description": "Install CISO Assistant Community",
        "parameters": {
            "packageUrl": {
                "type": "String",
                "description": "URL to download CISO Assistant package"
            }
        },
        "mainSteps": [
            {
                "name": "installCisoAssistant",
                "action": "aws:runShellScript",
                "inputs": {
                    "runCommand": [
                        "#!/bin/bash",
                        "set -euo pipefail",
                        "echo \"🚀 Installing CISO Assistant via SSM Manager...\"",
                        "echo \"📦 Downloading from: {{ packageUrl }}\"",
                        "cd /tmp && curl -fsSL \"{{ packageUrl }}\" -o install.sh",
                        "chmod +x install.sh",
                        "sudo ./install.sh"
                    ]
                }
            }
        ]
    }'
    
    echo -e "${YELLOW}🚀 Deploying to instance: $instance_id${NC}"
    echo -e "${BLUE} 📥 Package URL: ${standalone_url:0:60}...${NC}"
    
    if [[ "$DRY_RUN" == false ]]; then
        # Send SSM command
        local command_id
        command_id=$(aws ssm send-command \
            --instance-ids "$instance_id" \
            --document-name "AWS-RunShellScript" \
            --parameters "commands=[curl -fsSL \"$standalone_url\" | sudo bash]" \
            --timeout-seconds 1800 \
            --region "$S3_REGION" \
            --output text \
            --query "Command.CommandId")
        
        if [[ -n "$command_id" ]]; then
            echo -e "${GREEN}✅ SSM command submitted: $command_id${NC}"
            monitor_ssm_command "$command_id" "$instance_id"
        else
            echo -e "${RED}❌ Failed to submit SSM command${NC}"
            exit 1
        fi
    else
        echo -e "${BLUE}🔍 DRY RUN: Would execute via SSM:${NC}"
        echo "   Instance ID: $instance_id"
        echo "   Command: curl -fsSL \"$standalone_url\" | sudo bash"
    fi
}

# Function to monitor SSM command execution
monitor_ssm_command() {
    local command_id="$1"
    local instance_id="$2"
    
    echo -e "${BLUE}⏳ Monitoring installation progress...${NC}"
    
    local attempts=0
    local max_attempts=60  # 10 minutes max
    
    while [[ $attempts -lt $max_attempts ]]; do
        local status
        status=$(aws ssm get-command-invocation \
            --command-id "$command_id" \
            --instance-id "$instance_id" \
            --region "$S3_REGION" \
            --query "Status" \
            --output text 2>/dev/null || echo "Pending")
        
        case "$status" in
            "Success")
                echo -e "${GREEN}✅ Installation completed successfully!${NC}"
                show_ssm_results "$command_id" "$instance_id"
                break
                ;;
            "Failed"|"Cancelled"|"TimedOut")
                echo -e "${RED}❌ Installation failed with status: $status${NC}"
                show_ssm_results "$command_id" "$instance_id"
                exit 1
                ;;
            "InProgress"|"Pending")
                echo "   ⏳ Status: $status ($((attempts * 10)) seconds elapsed)"
                ;;
        esac
        
        sleep 10
        attempts=$((attempts + 1))
        
        if [[ $attempts -eq $max_attempts ]]; then
            echo -e "${YELLOW}⚠️  Installation still in progress. Check manually:${NC}"
            echo "   aws ssm get-command-invocation --command-id $command_id --instance-id $instance_id"
            break
        fi
    done
}

# Function to show SSM command results
show_ssm_results() {
    local command_id="$1"
    local instance_id="$2"
    
    echo -e "${BLUE}📋 Installation Results:${NC}"
    
    # Get command output
    aws ssm get-command-invocation \
        --command-id "$command_id" \
        --instance-id "$instance_id" \
        --region "$S3_REGION" \
        --query "StandardOutputContent" \
        --output text 2>/dev/null | tail -20 || true
    
    echo ""
    echo -e "${BLUE}🔍 Check full logs with:${NC}"
    echo "   aws ssm get-command-invocation --command-id $command_id --instance-id $instance_id"
}

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --bucket)
            S3_BUCKET="$2"
            shift 2
            ;;
        --instance-id)
            EC2_INSTANCE_ID="$2"
            shift 2
            ;;
        --profile)
            PROFILE="$2"
            shift 2
            ;;
        --region)
            S3_REGION="$2"
            shift 2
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

echo -e "${BLUE}🚀 CISO Assistant SSM Manager Deployment${NC}"
echo -e "${BLUE}====================================${NC}"
echo -e "${BLUE}📋 Deployment Configuration:${NC}"
echo "   🪣 S3 Bucket: $S3_BUCKET"
echo "   📍 Region: $S3_REGION"
echo "   🔑 AWS Profile: $PROFILE"

# Set AWS profile if specified
if [[ "$PROFILE" != "default" ]]; then
    export AWS_PROFILE="$PROFILE"
fi

# Check SSM access
check_ssm_access

# Find latest package
echo -e "${YELLOW}📦 Finding latest deployment package...${NC}"
LATEST_PACKAGE_NAME=$(aws s3 ls "s3://$S3_BUCKET/ciso-assistant/packages/" --region "$S3_REGION" \
    --query "sort_by(Contents, &LastModified)[-1].Key" \
    --output text 2>/dev/null || echo "")

if [[ -z "$LATEST_PACKAGE_NAME" ]]; then
    echo -e "${RED}❌ No deployment package found in S3 bucket${NC}"
    echo -e "${YELLOW}Please run the deployment script first to create and upload a package${NC}"
    exit 1
fi

echo -e "${GREEN}✅ Found package: $LATEST_PACKAGE_NAME${NC}"

# Handle instance selection
if [[ -z "$EC2_INSTANCE_ID" ]]; then
    list_instances
    echo -e "${YELLOW}💡 You can specify instance ID with --instance-id to deploy directly${NC}"
    
    read -p "Enter instance ID to deploy to (or press Enter to cancel): " EC2_INSTANCE_ID
    
    if [[ -z "$EC2_INSTANCE_ID" ]]; then
        echo -e "${YELLOW}❌ No instance selected. Deployment cancelled.${NC}"
        exit 0
    fi
fi

# Deploy
echo -e "${BLUE}🎯 Deployment target: $EC2_INSTANCE_ID${NC}"
deploy_via_ssm "$EC2_INSTANCE_ID"

echo -e "${GREEN}🎉 SSM Manager deployment completed!${NC}"
echo -e "${BLUE}🌐 Access the application at the EC2 instance public IP on port 8443${NC}"
