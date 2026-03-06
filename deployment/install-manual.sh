#!/bin/bash

# CISO Assistant Manual Installation Script
# Designed for SSM Manager manual deployment with comprehensive logging

set -euo pipefail

# Configuration
SCRIPT_VERSION="2.0.0"
LOG_BASE="/tmp/ciso-assistant"
INSTALL_DIR="/opt/ciso-assistant"
TIMESTAMP=$(date +"%Y%m%d_%H%M%S")

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
PURPLE='\033[0;35m'
WHITE='\033[1;37m'
NC='\033[0m'

# Logging functions
log_system() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') [SYSTEM] $1" | tee -a "${LOG_BASE}/system.log"
}

log_error() {
    echo -e "${RED}❌ ERROR: $1${NC}" | tee -a "${LOG_BASE}/errors.log"
    echo "$(date '+%Y-%m-%d %H:%M:%S') [ERROR] $1" >> "${LOG_BASE}/errors.log"
}

log_info() {
    echo -e "${GREEN}✅ $1${NC}" | tee -a "${LOG_BASE}/install.log"
    echo "$(date '+%Y-%m-%d %H:%M:%S') [INFO] $1" >> "${LOG_BASE}/install.log"
}

log_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}" | tee -a "${LOG_BASE}/warnings.log"
    echo "$(date '+%Y-%m-%d %H:%M:%S') [WARNING] $1" >> "${LOG_BASE}/warnings.log"
}

# Create log directories
setup_logging() {
    log_system "Setting up logging system..."
    
    mkdir -p "$LOG_BASE"
    mkdir -p "$LOG_BASE/detailed"
    mkdir -p "$INSTALL_DIR/logs"
    
    # Create log headers
    cat << EOF > "${LOG_BASE}/install.log"
CISO Assistant Installation Log
===================================
Timestamp: $(date)
Script Version: $SCRIPT_VERSION
Instance: $(whoami)@$(hostname)
Directory: $(pwd)
EOF

    cat << EOF > "${LOG_BASE}/system.log"
CISO Assistant System Log
========================
Timestamp: $TIMESTAMP
EOF

    log_info "Logging system initialized"
}

# Function to check prerequisites
check_prerequisites() {
    log_system "Checking prerequisites..."
    
    # Check if running as root
    if [[ $EUID -ne 0 ]]; then
        log_error "This script must be run as root (use sudo)"
        exit 1
    fi
    
    # Check OS
    if ! grep -q "Amazon Linux" /etc/os-release 2>/dev/null; then
        log_warning "This script is optimized for Amazon Linux 2023"
    fi
    
    # Check network connectivity
    log_system "Testing network connectivity..."
    if timeout 10 bash -c "</dev/tcp/8.8.8.8/53" 2>/dev/null; then
        log_info "Network connectivity verified"
    else
        log_warning "Network connectivity issues detected"
    fi
    
    log_info "Prerequisites checked"
}

# Function to detect instance information
detect_instance_info() {
    log_system "Detecting instance information..."
    
    # IMDS v2 token
    local token=""
    if token=$(curl -s -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600" 2>/dev/null); then
        log_info "IMDS v2 token obtained successfully"
    else
        log_warning "Falling back to IMDS v1"
    fi
    
    # Get metadata
    local metadata_func="get_metadata"
    if [[ -n "$token" ]]; then
        get_metadata() {
            curl -s -H "X-aws-ec2-metadata-token: $token" "http://169.254.169.254/latest/$1" 2>/dev/null || echo ""
        }
    else
        get_metadata() {
            curl -s "http://169.254.169.254/latest/$1" 2>/dev/null || echo ""
        }
    fi
    
    # Extract instance data
    PUBLIC_IP=$(get_metadata "meta-data/public-ipv4")
    INTERNAL_IP=$(get_metadata "meta-data/local-ipv4")
    INSTANCE_ID=$(get_metadata "meta-data/instance-id")
    INSTANCE_TYPE=$(get_metadata "meta-data/instance-type")
    
    # Fallback methods
    if [[ -z "$INTERNAL_IP" ]]; then
        INTERNAL_IP=$(hostname -I | awk '{print $1}')
    fi
    
    if [[ -z "$PUBLIC_IP" ]]; then
        PUBLIC_IP=$(curl -s -4 ifconfig.me 2>/dev/null || curl -s -4 icanhazip.com 2>/dev/null || echo "")
    fi
    
    # Log detection results
    {
        echo "Instance Detection Results:"
        echo "  Public IP: ${PUBLIC_IP:-N/A}"
        echo "  Internal IP: ${INTERNAL_IP:-N/A}"
        echo "  Instance ID: ${INSTANCE_ID:-N/A}"
        echo "  Instance Type: ${INSTANCE_TYPE:-N/A}"
        echo "  Timestamp: $(date)"
        echo "================================"
    } > "${LOG_BASE}/instance-info.log"
    
    log_info "Instance information detected and logged"
}

# Function to install dependencies
install_dependencies() {
    log_system "Installing system dependencies..."
    
    # Update system
    log_info "Updating system packages..."
    dnf update -y >> "${LOG_BASE}/package-update.log" 2>&1
    
    # Install packages
    log_info "Installing required packages..."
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
        >> "${LOG_BASE}/package-install.log" 2>&1
    
    # Install Docker Compose
    log_info "Installing Docker Compose..."
    if ! command -v docker-compose >/dev/null 2>&1; then
        DOCKER_COMPOSE_VERSION="2.20.0"
        local arch=$(uname -m | sed 's/x86_64/x86_64/' | sed 's/arm64/aarch64/')
        curl -L "https://github.com/docker/compose/releases/download/v${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-${arch}" -o /usr/local/bin/docker-compose 2>> "${LOG_BASE}/docker-compose-install.log"
        chmod +x /usr/local/bin/docker-compose
        ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose 2>/dev/null || true
    fi
    
    # Start and enable Docker
    log_info "Starting Docker service..."
    systemctl start docker >> "${LOG_BASE}/docker-start.log" 2>&1
    systemctl enable docker >> "${LOG_BASE}/docker-start.log" 2>&1
    
    # Verify Docker
    if docker info >/dev/null 2>&1; then
        log_info "Docker is running properly"
    else
        log_error "Docker failed to start"
        cat "${LOG_BASE}/docker-start.log" | tail -10
        exit 1
    fi
    
    log_info "Dependencies installation completed"
}

# Function to setup firewall
setup_firewall() {
    log_system "Configuring firewall..."
    
    # Start and enable firewalld
    systemctl start firewalld >> "${LOG_BASE}/firewall.log" 2>&1
    systemctl enable firewalld >> "${LOG_BASE}/firewall.log" 2>&1
    
    # Open HTTPS port
    if firewall-cmd --permanent --add-port=8443/tcp >> "${LOG_BASE}/firewall.log" 2>&1; then
        firewall-cmd --reload >> "${LOG_BASE}/firewall.log" 2>&1
        log_info "Port 8443 opened successfully"
    else
        log_warning "Could not configure firewalld, manual configuration may be needed"
    fi
    
    log_info "Firewall setup completed"
}

# Function to configure environment
configure_environment() {
    log_system "Configuring application environment..."
    
    local config_file="${INSTALL_DIR}/cloud-config.env"
    
    if [[ -f "$config_file" ]]; then
        # Create backup
        cp "$config_file" "${LOG_BASE}/original-config.env"
        
        # Update configuration with detected IPs
        sed -i "s|^INTERNAL_IP=.*|INTERNAL_IP=${INTERNAL_IP}|g" "$config_file"
        sed -i "s|^PUBLIC_IP=.*|PUBLIC_IP=${PUBLIC_IP}|g" "$config_file"
        sed -i "s|^INSTANCE_DNS=.*|INSTANCE_DNS=${INSTANCE_DNS:-}|g" "$config_file"
        
        # Set application URL
        local app_url="https://${PUBLIC_IP}:8443"
        sed -i "s|^CISO_ASSISTANT_URL=.*|CISO_ASSISTANT_URL=${app_url}|g" "$config_file"
        
        # Update ALLOWED_HOSTS
        local allowed_hosts="backend,localhost,${INTERNAL_IP},${PUBLIC_IP},${INSTANCE_DNS:-}"
        sed -i "s|^ALLOWED_HOSTS=.*|ALLOWED_HOSTS=${allowed_hosts}|g" "$config_file"
        
        # Load environment variables
        set -a
        source "$config_file"
        set +a
        
        # Log final configuration
        {
            echo "Final Configuration:"
            echo "  Application URL: $CISO_ASSISTANT_URL"
            echo "  Internal IP: $INTERNAL_IP"
            echo "  Public IP: $PUBLIC_IP"
            echo "  Allowed Hosts: $ALLOWED_HOSTS"
            echo "  Debug Mode: $DJANGO_DEBUG"
            echo "================================"
        } > "${LOG_BASE}/final-config.log"
        
        log_info "Environment configuration completed"
    else
        log_error "Configuration file not found at $config_file"
        exit 1
    fi
}

# Function to start services
start_services() {
    log_system "Starting CISO Assistant services..."
    
    cd "$INSTALL_DIR"
    
    # Pull Docker images
    log_info "Pulling Docker images..."
    if docker-compose -f docker-compose-cloud.yml pull >> "${LOG_BASE}/docker-pull.log" 2>&1; then
        log_info "Docker images pulled successfully"
    else
        log_warning "Some Docker images may not have pulled completely, continuing..."
    fi
    
    # Start services
    log_info "Starting services..."
    if docker-compose -f docker-compose-cloud.yml up -d >> "${LOG_BASE}/docker-start.log" 2>&1; then
        log_info "Services started successfully"
    else
        log_error "Failed to start services"
        cat "${LOG_BASE}/docker-start.log" | tail -20
        exit 1
    fi
    
    # Wait for services to be ready
    log_info "Waiting for services to be ready..."
    local max_wait=300
    local wait_time=0
    
    while [ $wait_time -lt $max_wait ]; do
        if docker-compose -f docker-compose-cloud.yml exec -T backend curl -f http://localhost:8000/api/build >/dev/null 2>&1; then
            log_info "Backend is ready after ${wait_time} seconds"
            break
        fi
        
        if [[ $((wait_time % 30)) -eq 0 ]]; then
            log_info "Waiting for services... (${wait_time}s/${max_wait}s)"
        fi
        
        sleep 10
        wait_time=$((wait_time + 10))
    done
    
    if [ $wait_time -ge $max_wait ]; then
        log_error "Services failed to start within expected time"
        docker-compose -f docker-compose-cloud.yml ps > "${LOG_BASE}/failed-services.log"
        docker-compose -f docker-compose-cloud.yml logs --tail=50 > "${LOG_BASE}/startup-logs.log"
        exit 1
    fi
    
    # Capture final service status
    docker-compose -f docker-compose-cloud.yml ps > "${LOG_BASE}/final-services.log"
    
    log_info "Services started successfully"
}

# Function to create superuser
create_superuser() {
    log_system "Creating superuser..."
    
    cd "$INSTALL_DIR"
    
    # Check if superuser already exists
    if docker-compose -f docker-compose-cloud.yml exec -T backend python manage.py shell -c "from django.contrib.auth import get_user_model; User = get_user_model(); print('EXISTS' if User.objects.filter(is_superuser=True).exists() else 'NOT_FOUND')" 2>/dev/null | grep -q "EXISTS"; then
        log_info "Superuser already exists, skipping creation"
        return
    fi
    
    # Create superuser with default credentials
    if [ -n "${CISO_SUPERUSER_EMAIL:-}" ]; then
        if docker-compose -f docker-compose-cloud.yml exec -T backend python manage.py shell -c "
from django.contrib.auth import get_user_model; 
User = get_user_model(); 
if not User.objects.filter(is_superuser=True).exists(): 
    User.objects.create_superuser('${CISO_SUPERUSER_EMAIL}', 'admin123')
print('SUPERUSER_CREATED')
" >> "${LOG_BASE}/superuser-creation.log" 2>&1; then
            log_info "Superuser created: ${CISO_SUPERUSER_EMAIL}"
            log_warning "Default password: admin123 (change this immediately!)"
        else
            log_error "Superuser creation failed"
        fi
    else
        log_warning "No admin email configured, skipping automatic superuser creation"
    fi
}

# Function to verify installation
verify_installation() {
    log_system "Verifying installation..."
    
    local verification_passed=true
    
    # Check containers
    local running_containers
    running_containers=$(docker ps | grep -c "backend\|huey\|frontend\|caddy" || true)
    
    if [ "$running_containers" -lt 4 ]; then
        log_error "Not all containers are running (expected 4, found $running_containers)"
        verification_passed=false
    else
        log_info "All 4 containers are running"
    fi
    
    # Check application response
    local app_url="https://localhost:8443"
    local max_attempts=5
    local success=false
    
    for ((i=1; i<=$max_attempts; i++)); do
        if timeout 10 curl -k -f -s "$app_url/" >/dev/null 2>&1; then
            success=true
            break
        else
            log_info "Application check attempt $i/$max_attempts: not ready yet"
            sleep 5
        fi
    done
    
    if [[ "$success" == true ]]; then
        log_info "Application is responding at $app_url"
    else
        log_error "Application is not responding at $app_url"
        verification_passed=false
    fi
    
    # Generate verification report
    {
        echo "CISO Assistant Installation Verification Report"
        echo "============================================"
        echo "Timestamp: $(date)"
        echo "Instance: $INSTANCE_ID"
        echo "Application URL: https://$PUBLIC_IP:8443"
        echo "Running Containers: $running_containers/4"
        echo "Application Response: $success"
        echo "Installation Status: $([ "$verification_passed" == true ] && echo "PASS" || echo "FAIL")"
        echo ""
        echo "Service Status:"
        docker ps | grep -E "backend|huey|frontend|caddy"
        echo ""
        echo "System Resources:"
        echo "$(df -h /opt)"
        echo "$(free -h)"
        echo ""
        echo "================================"
    } > "${LOG_BASE}/verification-report.log"
    
    if [[ "$verification_passed" == true ]]; then
        log_info "Installation verification completed successfully"
    else
        log_error "Installation verification failed"
        echo "See detailed logs in ${LOG_BASE}/"
        exit 1
    fi
}

# Function to display completion message
display_completion() {
    local app_url="https://${PUBLIC_IP}:8443"
    
    # Create completion message and log it
    local completion_message="
╔══════════════════════════════════════════════════════════════════╗
║                    🎉 INSTALLATION COMPLETE!                     ║
╠══════════════════════════════════════════════════════════════════╣
║  CISO Assistant is now running on your Amazon Linux 2023 EC2:    ║
╠══════════════════════════════════════════════════════════════════╣
║  🌐 Access URL: $app_url                              ║
║  👤 Admin Email: ${CISO_SUPERUSER_EMAIL:-admin@localhost}          ║
║  🔑 Admin Password: admin123 (change immediately!)                ║
╚══════════════════════════════════════════════════════════════════╝"

    echo -e "${GREEN}$completion_message${NC}"
    
    # Log completion
    echo "$completion_message" > "${LOG_BASE}/completion-message.log"
    
    # Show troubleshooting information
    echo -e "${BLUE}
📚 Troubleshooting with Droid CLI:
====================================

Main Installation Log: 
  cat ${LOG_BASE}/install.log

Error Log:
  cat ${LOG_BASE}/errors.log

System Information:
  cat ${LOG_BASE}/instance-info.log"

Final Configuration:
  cat ${LOG_BASE}/final-config.log"

Docker Service Status:
  docker ps | grep -E "backend|huey|frontend|caddy"

Application Logs:
  cd $INSTALL_DIR && sudo docker-compose logs

Quick Commands:
  • Restart services: cd $INSTALL_DIR && sudo docker-compose restart
  • Stop services: cd $INSTALL_DIR && sudo docker-compose down
  • Check logs: cd $INSTALL_DIR && sudo docker-compose logs -f

📁 All log files are in: ${LOG_BASE}${NC}"
}

# Function to handle errors handle_error
handle_error() {
    local line_number=$1
    local error_message="Installation failed at line $line_number"
    
    log_error "$error_message"
    
    # Capture error context
    {
        echo "ERROR CONTEXT:"
        echo "Timestamp: $(date)"
        echo "Script Line: $line_number"
        echo "Command History:"
        history | tail -10
        echo "Environment Variables:"
        env | sort
        echo "Docker Status:"
        docker ps -a || echo "Docker not available"
        echo "System Resources:"
        df -h
        free -h
        echo "================================"
    } > "${LOG_BASE}/error-context.log"
    
    echo -e "${RED}
❌ Installation failed!
📋 Detailed error information saved to:
   ${LOG_BASE}/error-context.log
   ${LOG_BASE}/errors.log

🔍 To troubleshoot with Droid CLI:
   1. Read main log: cat ${LOG_BASE}/install.log
   2. Check errors: cat ${LOG_BASE}/errors.log
   3. Review Docker status: docker ps -a
   4. Check service logs: cd $INSTALL_DIR && docker-compose logs
${NC}"
    
    exit 1
}

# Main installation function
main() {
    SECONDS=0
    trap 'handle_error $LINENO' ERR
    
    echo -e "${WHITE}
╔══════════════════════════════════════════════════════════════════╗
║      🚀 CISO Assistant Manual Installer (SSM Ready)            ║
╠══════════════════════════════════════════════════════════════════╣
║          Optimized for SSM Manager copy-paste deployment        ║
╚══════════════════════════════════════════════════════════════════╝"
    
    # Installation steps with comprehensive logging
    setup_logging
    check_prerequisites
    detect_instance_info
    install_dependencies
    setup_firewall
    configure_environment
    start_services
    create_superuser
    verify_installation
    display_completion
    
    log_info "Installation completed successfully in $((SECONDS / 60)) minutes $(($SECONDS % 60)) seconds"
}

# Start installation
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    main "$@"
fi
