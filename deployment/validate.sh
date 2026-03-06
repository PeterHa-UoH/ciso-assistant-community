#!/bin/bash

# CISO Assistant Deployment Validation Script
# Validates the deployment package before S3 upload

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

VALIDATION_PASSED=true

# Validation functions
validate_file_exists() {
    local file="$1"
    local description="$2"
    
    if [ ! -f "$file" ]; then
        echo -e "${RED}❌ Missing $description: $file${NC}"
        VALIDATION_PASSED=false
    else
        echo -e "${GREEN}✅ Found $description${NC}"
    fi
}

validate_directory_exists() {
    local dir="$1"
    local description="$2"
    
    if [ ! -d "$dir" ]; then
        echo -e "${RED}❌ Missing $description: $dir${NC}"
        VALIDATION_PASSED=false
    else
        echo -e "${GREEN}✅ Found $description${NC}"
    fi
}

validate_script_executable() {
    local script="$1"
    local description="$2"
    
    if [ ! -x "$script" ]; then
        echo -e "${RED}❌ $description is not executable: $script${NC}"
        VALIDATION_PASSED=false
    else
        echo -e "${GREEN}✅ $description is executable${NC}"
    fi
}

validate_docker_compose_syntax() {
    local compose_file="$1"
    
    if ! docker-compose -f "$compose_file" config >/dev/null 2>&1; then
        echo -e "${RED}❌ Docker Compose syntax error in $compose_file${NC}"
        docker-compose -f "$compose_file" config
        VALIDATION_PASSED=false
    else
        echo -e "${GREEN}✅ Docker Compose syntax valid${NC}"
    fi
}

validate_environment_variables() {
    local env_file="$1"
    
    # Check for required environment variables
    local required_vars=("CISO_ASSISTANT_URL" "DJANGO_DEBUG")
    
    while IFS= read -r line; do
        # Skip comments and empty lines
        [[ "$line" =~ ^#.*$ ]] && continue
        [[ -z "$line" ]] && continue
        
        # Extract variable name (before =)
        local var_name=$(echo "$line" | cut -d'=' -f1)
        
        # Check if this is a required variable
        for req_var in "${required_vars[@]}"; do
            if [[ "$line" == "${req_var}="* ]]; then
                if [[ "$line" == "${req_var}=auto-detect" ]] || [[ "$line" == "${req_var}=" ]]; then
                    echo -e "${YELLOW}⚠️  Required variable may need configuration: $req_var${NC}"
                else
                    echo -e "${GREEN}✅ Configured: $req_var${NC}"
                fi
            fi
        done
    done < "$env_file"
}

echo -e "${BLUE}🔍 CISO Assistant Deployment Validation${NC}"
echo -e "${BLUE}====================================${NC}"

# Check if we're in the right directory
if [ ! -d "deployment" ] || [ ! -d "backend" ]; then
    echo -e "${RED}❌ Not in CISO Assistant repository root${NC}"
    exit 1
fi

# Validate core files
echo -e "${YELLOW}📋 Validating core files...${NC}"
validate_file_exists "docker-compose.yml" "Main docker-compose file"
validate_file_exists "docker-compose.sh" "Main startup script"
validate_file_exists "Caddyfile" "Caddy configuration"
validate_file_exists "README.md" "Documentation"
validate_file_exists "LICENSE.md" "License file"

# Validate directories
echo -e "${YELLOW}📂 Validating directories...${NC}"
validate_directory_exists "backend" "Backend application"
validate_directory_exists "frontend" "Frontend application"
validate_directory_exists "config" "Configuration"
validate_directory_exists "tools" "Tools and utilities"

# Validate deployment files
echo -e "${YELLOW}🚀 Validating deployment files...${NC}"
validate_file_exists "deployment/docker-compose-cloud.yml" "Cloud docker-compose file"
validate_file_exists "deployment/cloud-config.env" "Environment configuration"
validate_file_exists "deployment/install-cloud.sh" "Installation script"
validate_file_exists "deployment/deploy-to-s3.sh" "S3 deployment script"
validate_file_exists "deployment/package.sh" "Package builder script"

# Validate script permissions
echo -e "${YELLOW}🔧 Validating script permissions...${NC}"
validate_script_executable "deployment/install-cloud.sh" "Installation script"
validate_script_executable "deployment/deploy-to-s3.sh" "S3 deployment script"
validate_script_executable "deployment/package.sh" "Package builder script"
validate_script_executable "docker-compose.sh" "Main startup script"

# Validate Docker Compose syntax
echo -e "${YELLOW}🐳 Validating Docker Compose syntax...${NC}"
validate_docker_compose_syntax "docker-compose.yml"
validate_docker_compose_syntax "deployment/docker-compose-cloud.yml"

# Validate environment variables
echo -e "${YELLOW}⚙️  Validating environment configuration...${NC}"
validate_environment_variables "deployment/cloud-config.env"

# Check Docker availability
echo -e "${YELLOW}🐳 Checking Docker environment...${NC}"
if command -v docker >/dev/null 2>&1; then
    echo -e "${GREEN}✅ Docker is available${NC}"
    if docker info >/dev/null 2>&1; then
        echo -e "${GREEN}✅ Docker daemon is running${NC}"
    else
        echo -e "${YELLOW}⚠️  Docker daemon not running (normal for validation)${NC}"
    fi
else
    echo -e "${RED}❌ Docker is not installed${NC}"
    VALIDATION_PASSED=false
fi

# Check package size estimate
echo -e "${YELLOW}📊 Estimating package size...${NC}"
if command -v du >/dev/null 2>&1; then
    # macOS and Linux compatibility
    if command -v gdu >/dev/null 2>&1; then
        # GNU du (available with homebrew on macOS)
        size_byte=$(gdu -sb --exclude='.git' --exclude='deployment/packages' . | head -1 | cut -f1)
        size_mb=$((size_byte / 1024 / 1024))
    else
        # BSD du (macOS default) - estimate using . directory size
        size_byte=$(du -sk . | cut -f1)
        size_mb=$((size_byte / 1024))
    fi
    
    echo -e "${BLUE}📦 Estimated package size: ~${size_mb}MB${NC}"
    
    # Check if size is reasonable (not too large)
    if [ "$size_mb" -gt 500 ]; then
        echo -e "${YELLOW}⚠️  Package is quite large (500MB+). Consider excluding development artifacts.${NC}"
    fi
else
    echo -e "${YELLOW}⚠️  Cannot estimate package size (du command not available)${NC}"
fi

# Final result
echo ""
if $VALIDATION_PASSED; then
    echo -e "${GREEN}✅ All validations passed! Ready for deployment.${NC}"
    
    # Show deployment ready message
    echo ""
    echo -e "${BLUE}🚀 Ready for deployment!${NC}"
    echo -e "${BLUE}Next steps:${NC}"
    echo "   1. Run: ./deployment/deploy-to-s3.sh --bucket YOUR_BUCKET"
    echo "   2. Deploy: curl -fsSL \"SIGNED_URL\" | sudo bash"
else
    echo -e "${RED}❌ Validation failed! Please fix the issues above.${NC}"
    exit 1
fi
