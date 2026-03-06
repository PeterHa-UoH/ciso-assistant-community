#!/bin/bash

# CISO Assistant Cloud Installation Script - Standalone Version (No droid CLI required)
# Auto-dectects IPs and configures the application completely standalone
# Includes embedded AWS credentials and download capabilities

set -euo pipefail

# Script Configuration and Detection
SCRIPT_VERSION="1.1.0"
LOG_FILE="/tmp/ciso-assistant-install.log"
SELF_UPDATE=false
EMBEDDED_CREDENTIALS=false
AWS_ACCESS_KEY_ID=""
AWS_SECRET_ACCESS_KEY=""
S3_PACKAGE_URL=""
S3_REGION="ap-southeast-1"
INSTALL_MODE="standalone"

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
NC='\033[0m'

# Function to print colored output
print_status() {
    local color=$1
    local message=$2
    echo -e "${color}[$(date +'%Y-%m-%d %H:%M:%S')] ${message}${NC}"
}

# Function to log messages
log_message() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

# Function to check internet connectivity
check_connectivity() {
    print_status "${YELLOW}" "🌐 Checking connectivity..."
    
    local test_urls=("8.8.8.8:53" "169.254.169.254:80")
    local connected=false
    
    for url in "${test_urls[@]}"; do
        local host=$(echo "$url" | cut -d':' -f1)
        local port=$(echo "$url" | cut -d':' -f2)
        
        if timeout 5 bash -c "</dev/tcp/$host/$port" 2>/dev/null; then
            print_status "${GREEN}" "✅ Connectivity verified"
            connected=true
            break
        fi
    done
    
    if [[ "$connected" == false ]]; then
        print_status "${RED}" "❌ No internet connectivity detected"
        log_message "ERROR: Network connectivity check failed"
        exit 1
    fi
}

# Function to install AWS CLI if needed
install_aws_cli() {
    if command -v aws >/dev/null 2>&1; then
        print_status "${GREEN}" "✅ AWS CLI already installed"
        return
    fi
    
    print_status "${YELLOW}" "📦 Installing AWS CLI..."
    
    # Install AWS CLI for Amazon Linux 2023
    if command -v dnf >/dev/null 2>&1; then
        dnf install -y aws-cli >> "$LOG_FILE" 2>&1
    elif command -v yum >/dev/null 2>&1; then
        yum install -y aws-cli >> "$LOG_FILE" 2>&1
    else
        print_status "${RED}" "❌ Unsupported package manager"
        exit 1
    fi
    
    print_status "${GREEN}" "✅ AWS CLI installed"
}

# Function to download package from various sources
download_package() {
    local source="$1"
    local target_dir="/opt/ciso-assistant"
    
    print_status "${YELLOW}" "📥 Downloading deployment package from: ${source:0:50}..."
    
    # Create installation directory
    mkdir -p "$target_dir"
    cd "$target_dir"
    
    # Handle different source types
    if [[ "$source" == s3://* ]]; then
        # Download from S3 using embedded credentials
        download_from_s3 "$source"
    elif [[ "$source" == https://* ]] || [[ "$source" == http://* ]]; then
        # Download from HTTP/HTTPS
        download_from_http "$source"
    else
        print_status "${RED}" "❌ Invalid package source format: $source"
        exit 1
    fi
    
    # Verify and extract package
    verify_and_extract_package
}

# Function to download from S3 with embedded credentials
download_from_s3() {
    local s3_url="$1"
    
    # Configure AWS CLI with embedded credentials
    if [[ "$EMBEDDED_CREDENTIALS" == true ]] && [[ -n "$AWS_ACCESS_KEY_ID" ]]; then
        export AWS_ACCESS_KEY_ID="$AWS_ACCESS_KEY_ID"
        export AWS_SECRET_ACCESS_KEY="$AWS_SECRET_ACCESS_KEY"
        export AWS_DEFAULT_REGION="$S3_REGION"
        print_status "${BLUE}" "🔑 Using embedded AWS credentials"
    fi
    
    # Download from S3
    if aws s3 cp "$s3_url" package.tar.gz --region "$S3_REGION" >> "$LOG_FILE" 2>&1; then
        print_status "${GREEN}" "✅ Package downloaded from S3"
    else
        print_status "${RED}" "❌ Failed to download from S3"
        log_message "ERROR: S3 download failed for $s3_url"
        exit 1
    fi
}

# Function to download from HTTP/HTTPS
download_from_http() {
    local url="$1"
    
    # Try multiple download methods
    local download_success=false
    
    if command -v wget >/dev/null 2>&1; then
        if wget --timeout=60 --tries=3 --progress=bar:force "$url" -O package.tar.gz 2>/dev/null; then
            download_success=true
        fi
    fi
    
    if [[ "$download_success" == false ]] && command -v curl >/dev/null 2>&1; then
        if curl -f -L --retry 3 --retry-delay 5 --connect-timeout 60 "$url" -o package.tar.gz 2>/dev/null; then
            download_success=true
        fi
    fi
    
    if [[ "$download_success" == false ]]; then
        print_status "${RED}" "❌ Failed to download package from HTTP/HTTPS"
        log_message "ERROR: HTTP download failed for $url"
        exit 1
    fi
    
    print_status "${GREEN}" "✅ Package downloaded from HTTP/HTTPS"
}

# Function to verify and extract package
verify_and_extract_package() {
    # Verify package integrity
    if [[ ! -f package.tar.gz ]] || [[ ! -s package.tar.gz ]]; then
        print_status "${RED}" "❌ Package file is empty or missing"
        exit 1
    fi
    
    # Check if it's a valid tar archive
    if ! tar -tzf package.tar.gz >/dev/null 2>&1; then
        print_status "${RED}" "❌ Invalid package file (not a valid tar.gz)"
        exit 1
    fi
    
    # Extract package
    print_status "${YELLOW}" "📂 Extracting package..."
    if tar -xzf package.tar.gz --strip-components=1 >> "$LOG_FILE" 2>&1; then
        rm package.tar.gz
        print_status "${GREEN}" "✅ Package extracted successfully"
    else
        print_status "${RED}" "❌ Failed to extract package"
        exit 1
    fi
}

# Function to get IMDS v2 token and metadata
get_instance_metadata() {
    local metadata_path="$1"
    
    # Get IMDS v2 session token
    local token
    if ! token=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null); then
        print_status "${YELLOW}" "⚠️  Could not get IMDS v2 token, falling back to IMDS v1"
        curl -s "http://169.254.169.254/latest/${metadata_path}" 2>/dev/null || echo ""
        return $?
    fi
    
    # Use token to get metadata
    curl -s -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/${metadata_path}" 2>/dev/null || echo ""
}

# Function to detect instance information
detect_instance_info() {
    print_status "${CYAN}" "🔍 Detecting instance information..."
    
    # Get instance metadata
    PUBLIC_IP=$(get_instance_metadata "meta-data/public-ipv4")
    INTERNAL_IP=$(get_instance_metadata "meta-data/local-ipv4")
    INSTANCE_ID=$(get_instance_metadata "meta-data/instance-id")
    INSTANCE_TYPE=$(get_instance_metadata "meta-data/instance-type")
    REGION=$(get_instance_metadata "dynamic/instance-identity/document" 2>/dev/null | grep -o '"region" : "[^"]*"-' | cut -d'"' -f4 || echo "")
    INSTANCE_DNS=$(get_instance_metadata "meta-data/public-hostname")
    
    # Fallback to network detection if IMDS fails
    if [[ -z "$PUBLIC_IP" ]]; then
        print_status "${YELLOW}" "⚠️  Could not get public IP from IMDS, trying network detection..."
        PUBLIC_IP=$(curl -s -4 ifconfig.me 2>/dev/null || curl -s -4 icanhazip.com 2>/dev/null || echo "")
    fi
    
    if [[ -z "$INTERNAL_IP" ]]; then
        INTERNAL_IP=$(ip route get 1 2>/dev/null | awk '{print $7}' | head -1 || hostname -I | awk '{print $1}')
    fi
    
    # Validate IPs
    if [[ -z "$PUBLIC_IP" ]]; then
        print_status "${RED}" "❌ Could not determine public IP address"
        log_message "ERROR: Could not detect public IP"
        exit 1
    fi
    
    if [[ -z "$INTERNAL_IP" ]]; then
        print_status "${RED}" "❌ Could not determine internal IP address"
        log_message "ERROR: Could not detect internal IP"
        exit 1
    fi
    
    print_status "${GREEN}" "✅ Instance information detected:"
    echo "   🌐 Public IP: $PUBLIC_IP"
    echo "   🔒 Internal IP: $INTERNAL_IP"
    echo "   🏷️  Instance ID: ${INSTANCE_ID:-N/A}"
    echo "   💻 Instance Type: ${INSTANCE_TYPE:-N/A}"
    echo "   📍 Region: ${REGION:-N/A}"
    echo "   🌍 DNS: ${INSTANCE_DNS:-N/A}"
    
    log_message "Instance detected: ${INSTANCE_ID:-N/A} (${INSTANCE_TYPE:-N/A}) in ${REGION:-N/A}"
    log_message "IPs: Public=$PUBLIC_IP, Internal=$INTERNAL_IP"
}

# Function to update system packages
update_system() {
    print_status "${YELLOW}" "🔄 Updating system packages..."
    
    # Handle different package managers
    if command -v dnf >/dev/null 2>&1; then
        # Amazon Linux 2023 / RHEL 9+
        dnf update -y >> "$LOG_FILE" 2>&1
        dnf install -y dnf-plugins-core >> "$LOG_FILE" 2>&1
    elif command -v apt-get >/dev/null 2>&1; then
        # Ubuntu/Debian
        apt-get update >> "$LOG_FILE" 2>&1
        apt-get upgrade -y >> "$LOG_FILE" 2>&1
    else
        print_status "${YELLOW}" "⚠️  Unsupported package manager, continuing..."
    fi
    
    print_status "${GREEN}" "✅ System packages updated"
}

# Function to install dependencies
install_dependencies() {
    print_status "${YELLOW}" "📦 Installing dependencies..."
    
    # Install based on package manager
    if command -v dnf >/dev/null 2>&1; then
        # Amazon Linux 2023
        dnf install -y \
            curl \
            wget \
            git \
            docker \
            python3 \
            python3-pip \
            jq \
            unzip \
            tar \
            which \
            firewalld \
            >> "$LOG_FILE" 2>&1
    elif command -v apt-get >/dev/null 2>&1; then
        # Ubuntu/Debian
        apt-get install -y \
            curl \
            wget \
            git \
            docker.io \
            python3 \
            python3-pip \
            jq \
            unzip \
            tar \
            ufw \
            >> "$LOG_FILE" 2>&1
    else
        print_status "${RED}" "❌ Unsupported operating system"
        exit 1
    fi
    
    # Install Docker Compose
    print_status "${YELLOW}" "🐳 Installing Docker Compose..."
    
    if ! command -v docker-compose; then
        DOCKER_COMPOSE_VERSION="2.20.0"
        local arch=$(uname -m | sed 's/x86_64/x86_64/' | sed 's/arm64/aarch64/')
        curl -L "https://github.com/docker/compose/releases/download/v${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-${arch}" -o /usr/local/bin/docker-compose
        chmod +x /usr/local/bin/docker-compose
        
        # Create symlink if needed
        if command -v docker-compose >/dev/null 2>&1; then
            ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose 2>/dev/null || true
        fi
    fi
    
    # Start and enable Docker
    if command -v systemctl >/dev/null 2>&1; then
        systemctl start docker
        systemctl enable docker
    else
        service docker start 2>/dev/null || true
    fi
    
    print_status "${GREEN}" "✅ Dependencies installed"
}

# Function to configure environment
configure_environment() {
    print_status "${YELLOW}" "⚙️  Configuring environment..."
    
    local config_file="/opt/ciso-assistant/cloud-config.env"
    
    # Auto-detect IPs and update configuration
    if [[ -f "$config_file" ]]; then
        sed -i "s|^INTERNAL_IP=.*|INTERNAL_IP=${INTERNAL_IP}|g" "$config_file"
        sed -i "s|^PUBLIC_IP=.*|PUBLIC_IP=${PUBLIC_IP}|g" "$config_file"
        sed -i "s|^INSTANCE_DNS=.*|INSTANCE_DNS=${INSTANCE_DNS}|g" "$config_file"
        
        # Set application URL
        local app_url="https://${PUBLIC_IP}:8443"
        sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=${app_url}|g" "$config_file"
        
        # Update ALLOWED_HOSTS
        local allowed_hosts="backend,localhost,${INTERNAL_IP},${PUBLIC_IP},${INSTANCE_DNS}"
        sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=${allowed_hosts}|g" "$config_file"
        
        # Load environment variables
        set -a
        source "$config_file"
        set +a
        
        print_status "${GREEN}" "✅ Environment configured"
        echo "   🌐 Application URL: ${app_url}"
        echo "   👥 Allowed hosts: ${allowed_hosts}"
    else
        print_status "${YELLOW}" "⚠️  Config file not found, using defaults"
        
        # Set environment variables manually
        export CISO_ASSISTANT_URL="https://${PUBLIC_IP}:8443"
        export ALLOWED_HOSTS="backend,localhost,${INTERNAL_IP},${PUBLIC_IP},${INSTANCE_DNS}"
        export DJANGO_DEBUG=False
        export LISTEN_PORT=8443
    fi
}

# Function to start services
start_services() {
    print_status "${YELLOW}" "🚀 Starting CISO Assistant services..."
    
    cd /opt/ciso-assistant
    
    # Pull Docker images
    print_status "${YELLOW}" "📦 Pulling Docker images..."
    if docker-compose -f docker-compose-cloud.yml pull >> "$LOG_FILE" 2>&1; then
        print_status "${GREEN}" "✅ Docker images pulled"
    else
        print_status "${YELLOW}" "⚠️  Some images may have failed to pull, continuing..."
    fi
    
    # Start services
    print_status "${YELLOW}" "🔄 Starting services..."
    if docker-compose -f docker-compose-cloud.yml up -d >> "$LOG_FILE" 2>&1; then
        print_status "${GREEN}" "✅ Services started"
    else
        print_status "${RED}" "❌ Failed to start services"
        log_message "ERROR: Docker services failed to start"
        exit 1
    fi
    
    # Wait for services to start
    print_status "${YELLOW}" "⏳ Waiting for services to be ready..."
    
    local max_wait=300  # 5 minutes
    local wait_time=0
    
    while [ $wait_time -lt $max_wait ]; do
        if docker-compose -f docker-compose-cloud.yml exec -T backend curl -f http://localhost:8000/api/build >/dev/null 2>&1; then
            print_status "${GREEN}" "✅ Backend is ready!"
            break
        fi
        
        if [[ $((wait_time % 30)) -eq 0 ]]; then
            echo "   Waiting... (${wait_time}s/${max_wait}s)"
        fi
        
        sleep 10
        wait_time=$((wait_time + 10))
    done
    
    if [ $wait_time -ge $max_wait ]; then
        print_status "${RED}" "❌ Services failed to start within expected time"
        log_message "ERROR: Services not ready after ${max_wait} seconds"
        print_status "${YELLOW}" "📋 Current container status:"
        docker-compose -f docker-compose-cloud.yml ps
        exit 1
    fi
        
    print_status "${GREEN}" "✅ Services started successfully"
}

# Function to create superuser
create_superuser() {
    print_status "${YELLOW}" "👤 Creating superuser..."
    
    cd /opt/ciso-assistant
    
    # Check if superuser already exists
    if docker-compose -f docker-compose-cloud.yml exec -T backend python manage.py shell -c "from django.contrib.auth import get_user_model; User = get_user_model(); print('EXISTS' if User.objects.filter(is_superuser=True).exists() else 'NOT_FOUND')" 2>/dev/null | grep -q "EXISTS"; then
        print_status "${YELLOW}" "ℹ️  Superuser already exists"
        return
    fi
    
    # Create superuser
    if [ -n "${CISO_SUPERUSER_EMAIL:-}" ]; then
        # Non-interactive creation
        if docker-compose -f docker-compose-cloud.yml exec -T backend python manage.py shell -c "
from django.contrib.auth import get_user_model; 
User = get_user_model(); 
if not User.objects.filter(is_superuser=True).exists(): 
    User.objects.create_superuser('${CISO_SUPERUSER_EMAIL}', 'admin123')
" >> "$LOG_FILE" 2>&1; then
            print_status "${GREEN}" "✅ Superuser created: ${CISO_SUPERUSER_EMAIL}"
            print_status "${YELLOW}" "🔑 Default password: admin123 (change this immediately!)"
        else
            print_status "${YELLOW}" "⚠️  Could not create superuser automatically"
        fi
    else
        print_status "${YELLOW}" "⚠️  No admin email configured, skipping superuser creation"
    fi
}

# Function to verify installation
verify_installation() {
    print_status "${YELLOW}" "🔍 Verifying installation..."
    
    # Check containers
    local running_containers
    running_containers=$(docker ps | grep -c "backend\|huey\|frontend\|caddy" || true)
    
    if [ "$running_containers" -lt 4 ]; then
        print_status "${RED}" "❌ Not all containers are running (expected 4, found $running_containers)"
        log_message "ERROR: Only $running_containers containers running out of 4 expected"
        
        print_status "${YELLOW}" "📋 Current container status:"
        docker ps | grep -E "backend|huey|frontend|caddy" || true
        return 1
    fi
    
    # Check application response
    local app_url="https://${PUBLIC_IP}:8443"
    local attempts=5
    local success=false
    
    for ((i=1; i<=$attempts; i++)); do
        if timeout 10 curl -k -f -s "$app_url/" >/dev/null 2>&1; then
            success=true
            break
        else
            echo "   Attempt $i/$attempts: Application not ready yet..."
            sleep 5
        fi
    done
    
    if [[ "$success" == true ]]; then
        print_status "${GREEN}" "✅ Application is responding at $app_url"
    else
        print_status "${RED}" "❌ Application not responding at $app_url"
        print_status "${YELLOW}" "📋 Service logs (last 20 lines):"
        cd /opt/ciso-assistant
        docker-compose -f docker-compose-cloud.yml logs --tail=20 || true
        return 1
    fi
    
    print_status "${GREEN}" "✅ Installation verified successfully!"
}

# Function to setup firewall
setup_firewall() {
    print_status "${YELLOW}" "🔥 Configuring firewall..."
    
    if command -v firewalld >/dev/null 2>&1 && systemctl is-active firewalld >/dev/null 2>&1; then
        # firewalld (Amazon Linux 2023, RHEL, CentOS)
        systemctl start firewalld
        systemctl enable firewalld
        
        # Open HTTPS port
        if firewall-cmd --permanent --add-port=8443/tcp >> "$LOG_FILE" 2>&1; then
            firewall-cmd --reload >> "$LOG_FILE" 2>&1
            print_status "${GREEN}" "✅ Firewall configured (firewalld) - port 8443 opened"
        else
            print_status "${YELLOW}" "⚠️  Could not configure firewalld"
        fi
    elif command -v ufw >/dev/null 2>&1; then
        # ufw (Ubuntu)
        ufw --force enable
        ufw allow 8443/tcp
        print_status "${GREEN}" "✅ Firewall configured (ufw) - port 8443 opened"
    else
        print_status "${YELLOW}" "⚠️  Unknown firewall system, manual configuration may be needed"
        print_status "${YELLOW}" "   Please open port 8443/tcp manually"
    fi
}

# Function to display completion message
display_completion() {
    local app_url="https://${PUBLIC_IP}:8443"
    
    print_status "${GREEN}" "
╔══════════════════════════════════════════════════════════════════╗
║                    🎉 INSTALLATION COMPLETE!                     ║
╠══════════════════════════════════════════════════════════════════╣
║  CISO Assistant is now running on your server:                    ║
║                                                                   ║
║  🌐 Access URL: ${app_url}                                          ║
║  📝 Admin Email: ${CISO_SUPERUSER_EMAIL:-admin@localhost}          ║
║  🔑 Admin Password: admin123 (change immediately!)                ║
║                                                                   ║
║  📋 Server Details:                                              ║
║     • Instance ID: ${INSTANCE_ID:-N/A}                             ║
║     • Instance Type: ${INSTANCE_TYPE:-N/A}                        ║
║     • Public IP: ${PUBLIC_IP}                                      ║
║     • Internal IP: ${INTERNAL_IP}                                  ║
║     • Region: ${REGION:-N/A}                                       ║
║     • DNS: ${INSTANCE_DNS:-N/A}                                    ║
║                                                                   ║
║  🔧 Management Commands:                                          ║
║     • Check status: cd /opt/ciso-assistant && docker-compose ps   ║
║     • View logs: cd /opt/ciso-assistant && docker-compose logs     ║
║     • Stop services: cd /opt/ciso-assistant && docker-compose down║
║                                                                   ║
║  📚 Documentation: https://intuitem.gitbook.io/ciso-assistant    ║
║                                                                   ║
║  🚨 IMPORTANT:                                                    ║
║     1. Change the default admin password immediately              ║
║     2. Configure SSL certificate for production use              ║
║     3. Set up regular backups                                    ║
║     4. Review security settings                                   ║
╚══════════════════════════════════════════════════════════════════╝"
    
    # Show installation summary
    print_status "${BLUE}" "📊 Installation Summary:"
    echo "   ⏱️  Total installation time: $((SECONDS / 60)) minutes"
    echo "   📁 Installation directory: /opt/ciso-assistant"
    echo "   📋 Log file: $LOG_FILE"
    echo "   🔧 Services: 4 containers running"
    echo "   🌐 Application accessible on port 8443"
    
    if [[ "$INSTALL_MODE" == "standalone" ]]; then
        print_status "${GREEN}" "✅ Standalone installation completed (no droid CLI required!)"
    fi
}

# Function to handle errors
handle_error() {
    local line_number=$1
    print_status "${RED}" "❌ Error occurred at line $line_number"
    print_status "${RED}" "📋 Installation log: $LOG_FILE"
    print_status "${RED}" "📋 To troubleshoot:"
    print_status "${YELLOW}" "   1. Check the log file: tail -f $LOG_FILE"
    print_status "${YELLOW}" "   2. Verify system resources: df -h && free -h"
    print_status "${YELLOW}" "   3. Check Docker status: systemctl status docker"
    print_status "${YELLOW}" "   4. Check container status: docker ps -a"
    
    if [[ -d "/opt/ciso-assistant" ]]; then
        print_status "${YELLOW}" "   5. Check application logs: cd /opt/ciso-assistant && docker-compose logs"
    fi
    
    exit 1
}

# Function to parse command line arguments
parse_arguments() {
    while [[ $# -gt 0 ]]; do
        case $1 in
            --help|-h)
                echo "Usage: $0 [--package-url URL] [--package-local PATH]"
                echo ""
                echo "Installation modes:"
                echo "  --package-url URL    Download package from URL (HTTP/HTTPS or S3)"
                echo "  --package-local PATH  Use local package file"
                echo ""
                echo "Examples:"
                echo "  $0 --package-url s3://my-bucket/ciso-assistant.tar.gz"
                echo "  $0 --package-url https://example.com/ciso-assistant.tar.gz"
                echo "  $0 --package-local ./ciso-assistant-community.tar.gz"
                echo ""
                echo "If no package is specified, will attempt to load from embedded configuration."
                exit 0
                ;;
            --package-url)
                S3_PACKAGE_URL="$2"
                shift 2
                ;;
            --package-local)
                local local_package="$2"
                shift 2
                if [[ ! -f "$local_package" ]]; then
                    print_status "${RED}" "❌ Local package file not found: $local_package"
                    exit 1
                fi
                # Copy local package and use it
                mkdir -p /opt/ciso-assistant
                cp "$local_package" /opt/ciso-assistant/package.tar.gz
                cd /opt/ciso-assistant
                verify_and_extract_package
                install_source="local"
                break
                ;;
            *)
                print_status "${RED}" "❌ Unknown option: $1"
                print_status "${YELLOW}" "Use --help for usage information"
                exit 1
                ;;
        esac
    done
}

# Main installation function
main() {
    SECONDS=0  # Start timing
    
    # Error handling
    trap 'handle_error $LINENO' ERR
    
    print_status "${WHITE}" "
╔══════════════════════════════════════════════════════════════════╗
║      🚀 CISO Assistant Cloud Installer v${SCRIPT_VERSION}           ║
║               Standalone Version (No droid CLI Required)             ║
╠══════════════════════════════════════════════════════════════════╣
║          Complete Amazon Linux 2023 Installation                   ║
╚══════════════════════════════════════════════════════════════════╝"
    
    # Parse command line arguments
    parse_arguments "$@"
    
    # Check if running as root
    if [[ $EUID -ne 0 ]]; then
        print_status "${RED}" "❌ This script must be run as root (use sudo)"
        exit 1
    fi
    
    # Installation steps
    check_connectivity
    
    # Handle package source
    if [[ -z "${S3_PACKAGE_URL:-}" ]] && [[ ! -f "/opt/ciso-assistant/package.tar.gz" ]]; then
        print_status "${YELLOW}" "📦 No package specified. Using embedded configuration..."
        
        if [[ -z "${S3_PACKAGE_URL:-}" ]]; then
            print_status "${RED}" "❌ No package source available. Use --package-url or --package-local"
            exit 1
        fi
        
        install_source="embedded"
        download_package "$S3_PACKAGE_URL"
    elif [[ -f "/opt/ciso-assistant/package.tar.gz" ]]; then
        print_status "${YELLOW}" "📦 Using local package file..."
        cd /opt/ciso-assistant
        verify_and_extract_package
    else
        install_source="remote"
        install_aws_cli
        download_package "$S3_PACKAGE_URL"
    fi
    
    detect_instance_info
    update_system
    install_dependencies
    setup_firewall
    configure_environment
    start_services
    create_superuser
    verify_installation
    
    # Display completion
    display_completion
    
    print_status "${GREEN}" "✅ Installation completed successfully!"
    log_message "Installation completed successfully in $((SECONDS / 60)) minutes using source: ${install_source}"
}

# Parse command line arguments if run directly
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
