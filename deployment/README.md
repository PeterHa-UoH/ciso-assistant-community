# CISO Assistant Cloud Deployment

This directory contains deployment scripts and configurations for deploying CISO Assistant to Amazon Linux 2023 EC2 instances with automatic IP detection and S3 integration.

## 🚀 Quick Start

### 1. Package and Upload to S3

```bash
# Package the application and upload to S3
./deployment/deploy-to-s3.sh --bucket your-deployment-bucket --region us-west-2 --force

# This will output a presigned URL like:
# https://your-deployment-bucket.s3.amazonaws.com/ciso-assistant/packages/package.tar.gz?signature=...
```

### 2. Deploy to Amazon Linux 2023

```bash
# On your Amazon Linux 2023 EC2 instance:
curl -fsSL "YOUR_SIGNED_URL" | sudo bash

# Or download and run separately:
curl -fsSL "YOUR_SIGNED_URL" -o install.sh
chmod +x install.sh
sudo ./install.sh
```

## 📋 Prerequisites

### AWS EC2 Instance Requirements:
- **OS**: Amazon Linux 2023
- **Instance Type**: t3.medium or larger (4GB+ RAM recommended)
- **Storage**: 20GB+ SSD storage
- **Security Group**: Allow inbound HTTPS (port 8443)
- **IAM Role**: (Optional) S3 read access for automatic deployment

### Local Development Environment:
- AWS CLI installed and configured
- Docker and Docker Compose for testing
- Git repository clone

## 📦 Package Structure

The deployment package includes:
```
ciso-assistant-community-[version]-[timestamp].tar.gz
├── backend/                    # Django backend application
├── frontend/                   # SvelteKit frontend application  
├── config/                     # Configuration files and templates
├── deployment/                 # Deployment scripts
├── docker-compose-cloud.yml    # Cloud-optimized Docker Compose file
├── cloud-config.env            # Environment configuration template
├── install.sh                  # One-touch installation script
└── deployment-manifest.json    # Package metadata
```

## 🔧 Configuration

### Environment Variables

Edit `deployment/cloud-config.env` or set as environment variables:

```bash
# Application (auto-detected during installation)
CISO_ASSISTANT_URL=https://localhost:8443
PUBLIC_IP=auto-detect
INTERNAL_IP=auto-detect

# Optional: S3 Storage
USE_S3=true
AWS_ACCESS_KEY_ID=your-access-key
AWS_SECRET_ACCESS_KEY=your-secret-key
AWS_STORAGE_BUCKET_NAME=ciso-assistant-storage

# Optional: Email Configuration
EMAIL_HOST=smtp.gmail.com
EMAIL_PORT=587
EMAIL_USE_TLS=true
EMAIL_HOST_USER=your-email@gmail.com
DEFAULT_FROM_EMAIL=noreply@yourdomain.com
```

### Auto-Detection Features

The installation script automatically detects:
- **Public IP**: Using EC2 IMDS v2 or external services
- **Internal IP**: From network interfaces  
- **Instance ID**: EC2 identifier
- **Region**: AWS region
- **Instance DNS**: Public hostname
- **Instance Type**: EC2 instance sizing

## 🐳 Docker Services

The cloud deployment runs these services:

| Service | Image | Purpose | Ports |
|---------|-------|---------|-------|
| backend | ghcr.io/intuitem/ciso-assistant-community/backend:latest | Django REST API | 8000 (internal) |
| frontend | ghcr.io/intuitem/ciso-assistant-community/frontend:latest | SvelteKit UI | 3000 (internal) |
| caddy | caddy:2.10.0 | Reverse proxy/TLS | 8443 (external) |
| huey | ghcr.io/intuitem/ciso-assistant-community/backend:latest | Background tasks | 8000 (internal) |
| dispatcher | ghcr.io/intuitem/ciso-assistant-community/backend:latest | Kafka integration | N/A |

## 🔒 Security

### SSL/TLS Configuration
- **Default**: Self-signed certificates
- **Production**: Configure custom certificates in `cloud-config.env`
- **Alternative**: Use AWS Certificate Manager + Application Load Balancer

### Firewall
- Port 8443 (HTTPS) automatically opened
- Services communicate via internal Docker network
- Optional security groups for additional protection

## 📱 Access and Management

### After Installation
- **Application URL**: `https://<PUBLIC_IP>:8443`
- **Default Admin**: `admin@localhost` / `admin123`
- **Working Directory**: `/opt/ciso-assistant`

### Management Commands
```bash
# Check service status
cd /opt/ciso-assistant && docker-compose -f docker-compose-cloud.yml ps

# View logs
cd /opt/ciso-assistant && docker-compose -f docker-compose-cloud.yml logs -f

# Restart services
cd /opt/ciso-assistant && docker-compose -f docker-compose-cloud.yml restart

# Stop all services
cd /opt/ciso-assistant && docker-compose -f docker-compose-cloud.yml down

# Update application
cd /opt/ciso-assistant && docker-compose -f docker-compose-cloud.yml pull && docker-compose -f docker-compose-cloud.yml up -d
```

## 🔧 Troubleshooting

### Common Issues

1. **Services not starting**:
   ```bash
   # Check logs
   docker-compose -f docker-compose-cloud.yml logs
   
   # Check resource usage
   docker stats
   ```

2. **Application not accessible**:
   ```bash
   # Check port is open
   sudo netstat -tlnp | grep 8443
   
   # Check firewall
   sudo firewall-cmd --list-ports
   ```

3. **IMDS access issues** (rare):
   ```bash
   # Test IMDS v2
   curl -X PUT "http://169.254.169.254/latest/api/token" -H "X-aws-ec2-metadata-token-ttl-seconds: 21600"
   ```

### Log Files
- **Installation Log**: `/tmp/ciso-assistant-install.log`
- **Application Logs**: `/opt/ciso-assistant/logs/`
- **Docker Logs**: Accessible via `docker-compose logs`

## 🚀 Production Considerations

### High Availability
- Use Application Load Balancer with multiple instances
- Deploy to multiple Availability Zones
- Consider Amazon RDS for database

### Monitoring
- Enable CloudWatch Container Insights
- Set up health checks and alarms
- Monitor disk space and memory

### Backup
- Backup database directory: `/opt/ciso-assistant/db/`
- Snapshot data volumes regularly
- Consider backup to S3

### Scaling
- Horizontal: Multiple instances behind load balancer
- Vertical: Resize EC2 instance based on usage
- Database: Externalize to Amazon RDS

## 📚 Documentation

- **CISO Assistant Docs**: https://intuitem.gitbook.io/ciso-assistant
- **GitHub Repository**: https://github.com/intuitem/ciso-assistant-community
- **Support Discord**: https://discord.gg/qvkaMdQ8da

## 🤝 Contributing

To modify deployment scripts:
1. Test changes locally with Docker
2. Update this README with changes
3. Test in staging environment before production

## 📄 License

This deployment script is part of the CISO Assistant Community project, licensed under AGPL v3.
