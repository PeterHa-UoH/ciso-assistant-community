#!/bin/bash

# CISO Assistant Cloud Installation Script for Amazon Linux 2023
# Auto-detects IPs and configures the application
# Supports IMDS v2 for secure metadata access

set -euo pipefail

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
CYAN='\033[0;36m'
WHITE='\033[1;37m'
NC='\033[0m' # No Color

# Script Configuration
SCRIPT_VERSION="1.0.0"
LOG_FILE="/tmp/ciso-assistant-install.log"
DOCKER_COMPOSE_VERSION="2.20.0"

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

# Function to check command exists
command_exists() {
    command -v "$1" >/dev/null 2>&1 || {
        log_message "ERROR: $1 is not installed"
        return 1
    }
}

# Function to get IMDS v2 token and metadata
get_instance_metadata() {
    local metadata_path="$1"
    
    # Get IMDS v2 session token
    local token
    if ! token=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null); then
        log_message "WARNING: Could not get IMDS v2 token, falling back to IMDS v1"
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
    REGION=$(get_instance_metadata "dynamic/instance-identity/document" | grep -o '"region" : "[^"]*"-' | cut -d'"' -f4)
    INSTANCE_DNS=$(get_instance_metadata "meta-data/public-hostname")
    
    # Fallback to network detection if IMDS fails
    if [ -z "$PUBLIC_IP" ]; then
        print_status "${YELLOW}" "⚠️  Could not get public IP from IMDS, trying network detection..."
        PUBLIC_IP=$(curl -s -4 ifconfig.me 2>/dev/null || curl -s -4 icanhazip.com 2>/dev/null || echo "")
    fi
    
    if [ -z "$INTERNAL_IP" ]; then
        INTERNAL_IP=$(ip route get 1 | awk '{print $7}' | head -1)
    fi
    
    # Validate IPs
    if [ -z "$PUBLIC_IP" ]; then
        print_status "${RED}" "❌ Could not determine public IP address"
        exit 1
    fi
    
    if [ -z "$INTERNAL_IP" ]; then
        print_status "${RED}" "❌ Could not determine internal IP address"
        exit 1
    fi
    
    print_status "${GREEN}" "✅ Instance information detected:"
    echo "   🌐 Public IP: $PUBLIC_IP"
    echo "   🔒 Internal IP: $INTERNAL_IP"
    echo "   🏷️  Instance ID: $INSTANCE_ID"
    echo "   💻 Instance Type: $INSTANCE_TYPE"
    echo "   📍 Region: $REGION"
    echo "   🌍 DNS: $INSTANCE_DNS"
    
    log_message "Instance: $INSTANCE_ID ($INSTANCE_TYPE) in $REGION"
    log_message "IPs: Public=$PUBLIC_IP, Internal=$INTERNAL_IP"
}

# Function to update system packages
update_system() {
    print_status "${YELLOW}" "🔄 Updating system packages..."
    
    # Update package database
    dnf update -y >> "$LOG_FILE" 2>&1
    dnf install -y dnf-plugins-core >> "$LOG_FILE" 2>&1
    
    print_status "${GREEN}" "✅ System packages updated"
}

# Function to install dependencies
install_dependencies() {
    print_status "${YELLOW}" "📦 Installing dependencies..."
    
    # Install required packages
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
        >> "$LOG_FILE" 2>&1
    
    # Install Docker Compose
    print_status "${YELLOW}" "🐳 Installing Docker Compose..."
    
    if ! command -v docker-compose; then
        DOCKER_COMPOSE_VERSION=${DOCKER_COMPOSE_VERSION}
        curl -L "https://github.com/docker/compose/releases/download/v${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
        chmod +x /usr/local/bin/docker-compose
        ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose
    fi
    
    # Start and enable Docker
    systemctl start docker
    systemctl enable docker
    
    print_status "${GREEN}" "✅ Dependencies installed"
}

# Function to download and extract deployment package
download_package() {
    local package_url="$1"
    local package_dir="/opt/ciso-assistant"
    
    print_status "${YELLOW}" "📥 Downloading deployment package..."
    
    # Create installation directory
    mkdir -p "$package_dir"
    cd "$package_dir"
    
    # Download package
    if [[ "$package_url" == http* ]] && [[ "$package_url" == *.tar.gz ]]; then
        # Download from HTTP(S) URL
        curl -fsSL "$package_url" -o package.tar.gz >> "$LOG_FILE" 2>&1
    elif [[ "$package_url" == s3://* ]]; then
        # Download from S3
        if command -v aws; then
            aws s3 cp "$package_url" package.tar.gz >> "$LOG_FILE" 2>&1
        else
            print_status "${RED}" "❌ AWS CLI not installed. Cannot download from S3."
            exit 1
        fi
    else
        print_status "${RED}" "❌ Invalid package URL format. Use HTTP(S) or S3 URL."
        exit 1
    fi
    
    # Extract package
    print_status "${YELLOW}" "📂 Extracting package..."
    tar -xzf package.tar.gz --strip-components=1 >> "$LOG_FILE" 2>&1
    rm package.tar.gz
    
    print_status "${GREEN}" "✅ Package extracted to $package_dir"
}

# Function to configure environment
configure_environment() {
    print_status "${YELLOW}" "⚙️  Configuring environment..."
    
    local config_file="/opt/ciso-assistant/cloud-config.env"
    
    # Auto-detect IPs and update configuration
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
}

# Function to start services
start_services() {
    print_status "${YELLOW}" "🚀 Starting CISO Assistant services..."
    
    cd /opt/ciso-assistant
    
    # Pull Docker images
    print_status "${YELLOW}" "📦 Pulling Docker images..."
    docker-compose -f docker-compose-cloud.yml pull >> "$LOG_FILE" 2>&1
    
    # Start services
    print_status "${YELLOW}" "🔄 Starting services..."
    docker-compose -f docker-compose-cloud.yml up -d >> "$LOG_FILE" 2>&1
    
    # Wait for services to start
    print_status "${YELLOW}" "⏳ Waiting for services to be ready..."
    
    local max_wait=300  # 5 minutes
    local wait_time=0
    
    while [ $wait_time -lt $max_wait ]; do
        if docker-compose -f docker-compose-cloud.yml exec -T backend curl -f http://localhost:8000/api/build >/dev/null 2>&1; then
            print_status "${GREEN}" "✅ Backend is ready!"
            break
        fi
        
        echo "   Waiting... (${wait_time}s/${max_wait}s)"
        sleep 10
        wait_time=$((wait_time + 10))
    done
    
    if [ $wait_time -ge $max_wait ]; then
        print_status "${RED}" "❌ Services failed to start within expected time"
        log_message "ERROR: Services not ready after ${max_wait} seconds"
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
        docker-compose -f docker-compose-cloud.yml exec -T backend python manage.py shell -c "
from django.contrib.auth import get_user_model; 
User = get_user_model(); 
if not User.objects.filter(is_superuser=True).exists(): 
    User.objects.create_superuser('${CISO_SUPERUSER_EMAIL}', 'admin123')
" >> "$LOG_FILE" 2>&1
        
        print_status "${GREEN}" "✅ Superuser created: ${CISO_SUPERUSER_EMAIL}"
        print_status "${YELLOW}" "🔑 Default password: admin123 (change this immediately!)"
    else
        # Interactive creation
        docker-compose -f docker-compose-cloud.yml exec backend python manage.py createsuperuser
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
        docker ps | grep -E "backend|huey|frontend|caddy"
        return 1
    fi
    
    # Check application response
    local app_url="https://${PUBLIC_IP}:8443"
    if ! curl -k -f -s "$app_url/" >/dev/null 2>&1; then
        print_status "${RED}" "❌ Application not responding at $app_url"
        return 1
    fi
    
    print_status "${GREEN}" "✅ Installation verified successfully!"
}

# Function to setup firewall
setup_firewall() {
    print_status "${YELLOW}" "🔥 Configuring firewall..."
    
    # Install firewalld
    dnf install -y firewalld >> "$LOG_FILE" 2>&1
    systemctl start firewalld
    systemctl enable firewalld
    
    # Open HTTPS port
    firewall-cmd --permanent --add-port=8443/tcp >> "$LOG_FILE" 2>&1
    firewall-cmd --reload >> "$LOG_FILE" 2>&1
    
    print_status "${GREEN}" "✅ Firewall configured - port 8443 opened"
}

# Function to display completion message
display_completion() {
    local app_url="https://${PUBLIC_IP}:8443"
    
    print_status "${GREEN}" "
╔══════════════════════════════════════════════════════════════════╗
║                    🎉 INSTALLATION COMPLETE!                     ║
╠══════════════════════════════════════════════════════════════════╣
║  CISO Assistant is now running on your Amazon Linux 2023 EC2:    ║
║                                                                   ║
║  🌐 Access URL: ${app_url}                                          ║
║  📝 Admin Email: ${CISO_SUPERUSER_EMAIL:-admin@localhost}          ║
║  🔑 Admin Password: admin123 (change immediately!)                ║
║                                                                   ║
║  📋 Instance Details:                                             ║
║     • Instance ID: ${INSTANCE_ID}                                    ║
║     • Instance Type: ${INSTANCE_TYPE}                                ║
║     • Public IP: ${PUBLIC_IP}                                       ║
║     • Internal IP: ${INTERNAL_IP}                                   ║
║     • Region: ${REGION}                                              ║
║                                                                   ║
║  🔧 Management Commands:                                          ║
║     • Check status: cd /opt/ciso-assistant && docker-compose ps   ║
║     • View logs: cd /opt/ciso-assistant && docker-compose logs     ║
║     • Stop services: cd /opt/ciso-assistant && docker-compose down║
║                                                                   ║
║  📚 Documentation: https://intuitem.gitbook.io/ciso-assistant    ║
║                                                                   ║
║  🚨 IMPORTANT:                                                    ║
║     1. Change the default admin password immediately            ║
║     2. Configure SSL certificate for production use              ║
║     3. Set up regular backups                                    ║
╚══════════════════════════════════════════════════════════════════╝
"
}

# Function to handle errors
handle_error() {
    local line_number=$1
    print_status "${RED}" "❌ Error occurred at line $line_number"
    print_status "${RED}" "📋 Check the installation log: $LOG_FILE"
    print_status "${RED}" "📋 To retry, run: curl -fsSL <package-url> | bash"
    exit 1
}

# Main installation function
main() {
    # Error handling
    trap 'handle_error $LINENO' ERR
    
    print_status "${WHITE}" "
╔══════════════════════════════════════════════════════════════════╗
║      🚀 CISO Assistant Cloud Installer v${SCRIPT_VERSION}           ║
╠══════════════════════════════════════════════════════════════════╣
║          One-Touch Installation for Amazon Linux 2023             ║
╚══════════════════════════════════════════════════════════════════╝"
    
    # Check if running as root
    if [[ $EUID -ne 0 ]]; then
        print_status "${RED}" "❌ This script must be run as root (use sudo)"
        exit 1
    fi
    
    # Check if Amazon Linux 2023
    if ! grep -q "Amazon Linux" /etc/os-release 2>/dev/null; then
        print_status "${RED}" "❌ This script is designed for Amazon Linux 2023"
        exit 1
    fi
    
    # Get package URL from argument or prompt
    local package_url="$1"
    if [ -z "$package_url" ]; then
        print_status "${YELLOW}" "📦 Please provide the deployment package URL:"
        echo "   • S3: s3://bucket/path/package.tar.gz"
        echo "   • HTTP/HTTPS: https://example.com/package.tar.gz"
        read -p "Package URL: " package_url
    fi
    
    if [ -z "$package_url" ]; then
        print_status "${RED}" "❌ Package URL is required"
        exit 1
    fi
    
    print_status "${BLUE}" "🔄 Starting installation..."
    log_message "Starting CISO Assistant installation from: $package_url"
    
    # Installation steps
    detect_instance_info
    update_system
    install_dependencies
    setup_firewall
    download_package "$package_url"
    configure_environment
    start_services
    create_superuser
    verify_installation
    
    # Display completion
    display_completion
    
    print_status "${GREEN}" "✅ Installation completed successfully!"
    log_message "Installation completed successfully"
}

# Parse command line arguments
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
