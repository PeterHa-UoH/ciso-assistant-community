# Immediate Fix for curl/curl-minimal Conflict

## Quick Solution (Choose One)

### ✅ Option 1: Run Pre-Install Fix Script (EASIEST)

Before running the installation script, run this:

```bash
sudo dnf install -y --allowerasing \
    git python3.11 python3.11-pip python3.11-devel \
    postgresql15 postgresql15-server postgresql15-devel \
    gcc gcc-c++ make cairo pango gdk-pixbuf2 \
    libffi-devel shared-mime-info openssl openssl-devel \
    libxml2-devel libxslt-devel xmlsec1-devel \
    libtool-ltdl-devel file-libs wget
```

Then run your installation script as normal:
```bash
sudo ./install-ec2-amazon-linux-2023.sh
```

### ✅ Option 2: Modify Installation Script

Edit the install script to add `--allowerasing` flag:

```bash
# Edit the script
nano install-ec2-amazon-linux-2023.sh

# Find the line (around line 65):
dnf install -y \

# Change it to:
dnf install -y --allowerasing \

# Save and exit (Ctrl+O, Enter, Ctrl+X)

# Run the script
sudo ./install-ec2-amazon-linux-2023.sh
```

### ✅ Option 3: One-Line Fix

Add this line at the top of the install script after the `set -e` line:

```bash
# Edit script
nano install-ec2-amazon-linux-2023.sh

# After "set -e", add:
export DNF_FLAGS="--allowerasing"

# Change the dnf install line to:
dnf install -y $DNF_FLAGS \
    git \
    ...
```

## Explanation

The issue occurs because Amazon Linux 2023 comes with `curl-minimal` pre-installed, and the script tries to install the full `curl` package which conflicts.

**The fix**: Use `--allowerasing` flag which tells dnf (the package manager) to automatically resolve conflicts by replacing packages when needed.

## Why It's Safe

- `--allowerasing` is a standard dnf option for handling package conflicts
- It will replace `curl-minimal` with `curl` or keep `curl-minimal` if it's sufficient
- Both versions work fine for the application
- No data or configuration is lost

## After Applying Fix

Continue with normal installation:

```bash
# Make script executable (if not already)
chmod +x install-ec2-amazon-linux-2023.sh

# Run installation
sudo ./install-ec2-amazon-linux-2023.sh

# Create admin user after installation completes
sudo -u cisoapp bash -c "cd /opt/ciso-assistant/backend && source .env && /home/cisoapp/.local/bin/poetry run python manage.py createsuperuser"

# Access application
# http://YOUR-EC2-IP
```

## Need Updated Package?

The fix is already applied in the latest version of the script. To get it:

```bash
cd ~/Downloads/droid-project/ciso-assistant-community/deployment
./package-for-s3.sh
aws s3 cp /tmp/ciso-assistant-ec2-package-*.tar.gz s3://your-bucket/
```

## Still Having Issues?

If you still encounter problems:

1. **Check curl-minimal status**:
   ```bash
   rpm -qa | grep curl
   ```

2. **Manually resolve conflict**:
   ```bash
   sudo dnf remove curl-minimal
   sudo dnf install curl
   ```

3. **Use skip-broken**:
   ```bash
   # In the install script, change to:
   dnf install -y --skip-broken \
   ```

4. **Continue without curl**:
   ```bash
   # curl is only used for health checks
   # The script can work with wget alone
   # Just skip curl installation and continue
   ```

## Success Check

After the fix, you should see:
```bash
dnf install -y --allowerasing git python3.11 ...
# Should complete without conflicts
```

Then the installation proceeds normally!
