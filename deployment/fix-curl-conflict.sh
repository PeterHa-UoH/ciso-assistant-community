#!/bin/bash
###############################################################################
# Quick Fix for curl/curl-minimal Conflict
# 
# Run this on your EC2 instance BEFORE running the installation script
# This pre-installs all dependencies with conflict resolution
#
# Usage: sudo ./fix-curl-conflict.sh
###############################################################################

set -e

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

if [ "$EUID" -ne 0 ]; then
    log_error "Please run as root or with sudo"
    exit 1
fi

log_info "Fixing curl/curl-minimal conflict for Amazon Linux 2023..."

log_info "Updating system..."
dnf update -y

log_info "Installing dependencies with conflict resolution (--allowerasing)..."
dnf install -y --allowerasing \
    git \
    python3.11 \
    python3.11-pip \
    python3.11-devel \
    postgresql15 \
    postgresql15-server \
    postgresql15-devel \
    gcc \
    gcc-c++ \
    make \
    cairo \
    pango \
    gdk-pixbuf2 \
    libffi-devel \
    shared-mime-info \
    openssl \
    openssl-devel \
    libxml2-devel \
    libxslt-devel \
    xmlsec1-devel \
    libtool-ltdl-devel \
    file-libs \
    wget

log_info "Checking curl availability..."
if command -v curl &> /dev/null; then
    log_info "curl is available: $(curl --version | head -n1)"
else
    log_warn "curl not found, attempting to install..."
    dnf install -y curl || log_warn "curl installation failed, but wget is available"
fi

log_info ""
log_info "=========================================="
log_info "Dependencies installed successfully!"
log_info "=========================================="
log_info ""
log_info "You can now run the installation script:"
log_info "  sudo ./install-ec2-amazon-linux-2023.sh"
log_info ""
