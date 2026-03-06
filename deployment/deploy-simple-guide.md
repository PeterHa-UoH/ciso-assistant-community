# 🚀 Simple CISO Assistant Deployment (Web + SSM Manager)

## 🎯 **Your Simplified Workflow**

This follows exactly your vision: **Web Upload + SSM Copy-Paste + Bash Deploy + Droid CLI Logging**

---

## 📦 **STEP 1: Create Deployment Package**
```bash
cd /Users/phuhd/Downloads/droid-project/ciso-assistant-community
./deployment/package.sh
```

**Result:** Creates `deployment/packages/ciso-assistant-community-latest-20251028_214512.tar.gz`

---

## 🌐 **STEP 2: Upload to S3 via Web Browser**

### **Method A: AWS Management Console**
1. Go to **S3 Console** → **ap-southeast-1**
2. Click **Upload** → **Add files**
3. Select your package: `deployment/packages/ciso-assistant-community-latest-*.tar.gz`
4. Upload to: `s3://your-deployment-bucket/ciso-assistant/`

### **Method B: Drag & Drop**
1. Navigate to your S3 bucket in browser
2. Create folder: `ciso-assistant/`
3. Drag the `.tar.gz` file into the browser window

**✅ Result:** Package available at `s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz`

---

## 🔧 **STEP 3: SSM Manager Deployment**

### **3.1: Connect via SSM Manager**
1. **AWS Console** → **Systems Manager** → **Session Manager**
2. Click **Connect** → Choose your EC2 instance
3. Click **Connect again** (Chrome SSM Manager session opens)

### **3.2: Copy Package from S3 to EC2**
In the SSM Manager bash session:
```bash
# Create deployment directory
sudo mkdir -p /opt/ciso-assistant
cd /opt/ciso-assistant

# Download package from S3 (using instance IAM role)
sudo aws s3 cp s3://your-deployment-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz .

# Extract package
sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1

# Clean up
sudo rm ciso-assistant-community-latest-*.tar.gz
```

### **3.3: Run Installation Script**
```bash
# Make installation scripts executable
sudo chmod +x install.sh

# Run installation with logging
sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

---

## 📝 **STEP 4: Comprehensive Logging for Droid CLI**

### **Installation Auto-Logging**
The installation script automatically creates detailed logs at:
```
/tmp/ciso-assistant-install.log          # Main installation log
/opt/ciso-assistant/logs/               # Application runtime logs
```

### **Log Files Created by Installer:**
```
/tmp/ciso-assistant-install.log         # Complete installation transcript
/tmp/ciso-assistant-verify.log         # Post-install verification
/tmp/ciso-assistant-services.log       # Docker services status
/tmp/ciso-assistant-network.log        # Network configuration
/tmp/ciso-assistant-firewall.log       # Firewall setup
```

---

## 🔍 **STEP 5: Troubleshooting with Droid CLI**

### **5.1: Access Installation Logs**
```bash
# Main installation log (most detailed)
cat /tmp/ciso-assistant-install.log | tail -50

# Check for specific errors
grep -i "error\|failed\|exception" /tmp/ciso-assistant-install.log

# Container status
docker ps -a
```

### **5.2: Check Application Health**
```bash
# Service status
cd /opt/ciso-assistant
sudo docker-compose -f docker-compose-cloud.yml ps

# Application logs
sudo docker-compose -f docker-compose-cloud.yml logs --tail=20

# Backend health check
curl -k https://localhost:8443/api/build
```

### **5.3: Network Troubleshooting**
```bash
# Check if application is accessible
curl -k -I https://localhost:8443

# Check port binding
sudo netstat -tlnp | grep 8443

# Check firewall
sudo firewall-cmd --list-ports
```

### **5.4: Common Issues & Solutions**
```bash
# Issue: Docker not found
# Solution: Check installation
sudo systemctl status docker

# Issue: Ports blocked
# Solution: Check security groups and firewall
sudo ufw status
sudo firewall-cmd --list-all

# Issue: Services not starting
# Solution: Check logs and restart
cd /opt/ciso-assistant
sudo docker-compose -f docker-compose-cloud.yml down
sudo docker-compose -f docker-compose-cloud.yml up -d
```

---

## 🎯 **Step 6: Access & Verify**

### **Access the Application:**
```
🌐 URL: https://<EC2_PUBLIC_IP>:8443
👤 Login: admin@localhost
🔑 Password: admin123
```

### **Quick Verification:**
```bash
# Check all containers are running
sudo docker ps | grep -E "backend|huey|frontend|caddy"

# Expected output (4 containers running)
```

---

## 📋 **Quick Reference Commands**

### **Package Creation:**
```bash
cd /Users/phuhd/Downloads/droid-project/ciso-assistant-community
./deployment/package.sh
```

### **SSM Manager Commands:**
```bash
# Copy from S3
cd /opt/ciso-assistant && sudo aws s3 cp s3://your-bucket/ciso-assistant/ciso-assistant-community-latest-*.tar.gz .

# Extract and install
sudo tar -xzf ciso-assistant-community-latest-*.tar.gz --strip-components=1 && sudo rm *.tar.gz
sudo chmod +x install.sh
sudo ./install.sh 2>&1 | tee /tmp/ciso-assistant-install.log
```

### **Troubleshooting with Droid CLI:**
```bash
# Main logs
cat /tmp/ciso-assistant-install.log

# Container status
sudo docker ps -a

# Application logs
cd /opt/ciso-assistant && sudo docker-compose logs
```

---

## 🚨 **Important Notes**

### **S3 Bucket Permissions:**
Make sure your S3 bucket allows:
- ✅ Public read for presigned URLs
- ✅ EC2 instance IAM role can access S3

### **EC2 Instance Requirements:**
- ✅ Amazon Linux 2023
- ✅ SSM Agent installed (default on AL2023)
- ✅ IAM role with S3 access
- ✅ Port 8443 open in security group

### **Logging Benefits:**
- ✅ Complete installation transcript
- ✅ Timestamped progress tracking
- ✅ Error detection and reporting
- ✅ Droid CLI can easily grep/search logs
- ✅ Log files persist for troubleshooting

---

## 🎉 **Success Indicators**

When you see:
```
🎉 INSTALLATION COMPLETE!
🌐 Access URL: https://<PUBLIC_IP>:8443
```

And can access the application in your browser - **You're done!**

**Total time:** ~5-10 minutes  
**Dependencies needed:** Just web browser and SSM Manager  
**Complexity:** Minimal - copy-paste deployment
