# CISO Assistant - Fresh Deployment Plan

## Overview
**EC2 Instance**: t3.xlarge, Amazon Linux 2023  
**Public IP**: 13.251.15.11  
**Private IP**: 10.0.2.99  
**Strategy**: No Docker, direct deployment, IP-agnostic configuration

---

## Phase 1: Base System Setup ✅

**Script**: `fresh-deploy-base-setup.sh`  
**Time**: 10-15 minutes  
**Tasks**:
- System updates
- Install Python 3.12, Node.js 20, PostgreSQL 15, Caddy
- Create cisoapp user
- Clone repository
- Setup IP configuration system
- Initialize documentation

**Run**:
```bash
sudo /tmp/fresh-deploy-base-setup.sh
```

---

## Phase 2: Component Deployment (Parallel)

### 2.1: Database Setup
**Agent**: database-architect  
**Time**: 5-10 minutes  
**Tasks**:
- Configure PostgreSQL for production
- Create database and user
- Setup connection pooling
- Run initial migrations
- Configure backups

**Output**: PostgreSQL ready, database created

---

### 2.2: Backend Deployment
**Agent**: python-pro  
**Time**: 10-15 minutes  
**Tasks**:
- Install Python dependencies
- Configure Django settings (IP-agnostic)
- Setup Gunicorn with systemd
- Configure environment variables
- Run migrations
- Create superuser

**Output**: Backend API running on port 8000

---

### 2.3: Frontend Deployment
**Agent**: typescript-pro  
**Time**: 15-20 minutes  
**Tasks**:
- Install Node.js dependencies
- Configure SvelteKit (IP-agnostic)
- Build production frontend
- Setup systemd service
- Configure environment variables

**Output**: Frontend running on port 3000

---

### 2.4: Network Configuration
**Agent**: network-engineer  
**Time**: 5 minutes  
**Tasks**:
- Configure Caddy reverse proxy
- Setup dual IP support (public + private)
- Configure SSL-ready (for future)
- Setup proper headers and CORS
- Test all endpoints

**Output**: Caddy proxying on port 80

---

### 2.5: Documentation
**Agent**: docs-architect  
**Time**: 5 minutes  
**Tasks**:
- Generate complete deployment documentation
- Create runbook for operations
- Document IP migration process
- Create troubleshooting guide

**Output**: Complete documentation in `.deployment-log/`

---

## Phase 3: Integration & Testing

**Time**: 10 minutes  
**Tasks**:
- Verify all services running
- Test login flow
- Test both public and private IP access
- Create initial admin user
- Smoke test all features

---

## IP Migration Strategy

### Current Configuration
```bash
/opt/ciso-assistant/.ip-config:
  PUBLIC_IP=13.251.15.11
  PRIVATE_IP=10.0.2.99
  ACTIVE_IP=$PUBLIC_IP
```

### When Migrating to Internal Network
1. Update `INTERNAL_REGION_IP` in `.ip-config`
2. Run: `sudo /opt/ciso-assistant/ciso-assistant-community/deployment/update-ip-address.sh`
3. Script will:
   - Backup current config
   - Update backend `.env`
   - Update frontend service
   - Restart all services
4. Test new IP

### Files Updated During Migration
- `/opt/ciso-assistant/.ip-config`
- `/opt/ciso-assistant/ciso-assistant-community/backend/.env`
- `/etc/systemd/system/ciso-frontend-node.service`
- `/etc/systemd/system/ciso-backend.service`

---

## Token Efficiency Strategy

### Subagents Used (Parallel Execution)
1. **database-architect**: PostgreSQL setup (~3k tokens)
2. **python-pro**: Backend deployment (~5k tokens)
3. **typescript-pro**: Frontend deployment (~5k tokens)
4. **network-engineer**: Caddy + networking (~3k tokens)
5. **docs-architect**: Documentation (~2k tokens)

**Total Estimated**: 18-25k tokens  
**Time Savings**: 3-5x faster than sequential  
**Quality**: Expert-level configuration for each component

---

## Service Architecture

```
Internet/Internal Network
         ↓
    Caddy :80 (Reverse Proxy)
         ↓
    ┌────────┴────────┐
    ↓                 ↓
Frontend :3000   Backend :8000
(SvelteKit)      (Django)
                      ↓
                PostgreSQL :5432
```

### Service Dependencies
1. PostgreSQL → Backend → Frontend → Caddy
2. Start order: PostgreSQL, Backend, Frontend, Caddy
3. Stop order: Reverse

---

## Post-Deployment Checklist

- [ ] All services running (`systemctl status`)
- [ ] Database accessible
- [ ] Backend API responding (`curl http://localhost:8000/api/csrf/`)
- [ ] Frontend responding (`curl http://localhost:3000/`)
- [ ] Caddy proxying (`curl http://ACTIVE_IP/`)
- [ ] Login page loads
- [ ] Can create admin user
- [ ] Can login successfully
- [ ] Public IP works
- [ ] Private IP works (if in VPC)
- [ ] Documentation complete
- [ ] Backups configured

---

## Rollback Strategy

### Full Rollback
```bash
# Stop all services
sudo systemctl stop caddy ciso-frontend-node ciso-backend postgresql

# Restore from backup
sudo rm -rf /opt/ciso-assistant
sudo mv /opt/ciso-assistant-backup-TIMESTAMP /opt/ciso-assistant

# Restart services
sudo systemctl start postgresql ciso-backend ciso-frontend-node caddy
```

### Partial Rollback (by component)
Each deployment creates timestamped backups in:
- `/opt/ciso-assistant/backups/COMPONENT-TIMESTAMP/`

---

## Troubleshooting

### Services Not Starting
```bash
# Check logs
sudo journalctl -u ciso-backend -n 50
sudo journalctl -u ciso-frontend-node -n 50
sudo journalctl -u caddy -n 50
sudo journalctl -u postgresql -n 50

# Check status
sudo systemctl status ciso-backend
sudo systemctl status ciso-frontend-node
```

### IP Migration Issues
```bash
# Verify current IP
source /opt/ciso-assistant/.ip-config
echo $ACTIVE_IP

# Test backend
curl http://localhost:8000/api/csrf/

# Test frontend
curl http://localhost:3000/

# Test Caddy
curl http://$ACTIVE_IP/
```

### Database Issues
```bash
# Check PostgreSQL
sudo systemctl status postgresql
sudo -u postgres psql -l

# Test connection
sudo -u postgres psql ciso_assistant -c "SELECT version();"
```

---

## Maintenance

### Backup Strategy
- **Database**: Daily pg_dump to `/opt/ciso-assistant/backups/`
- **Configuration**: Before any change
- **Code**: Git-based, version controlled

### Updates
```bash
cd /opt/ciso-assistant/ciso-assistant-community
sudo -u cisoapp git pull
# Then re-run component deployment scripts
```

### Monitoring
- Check service status: `systemctl status ciso-*`
- Check logs: `journalctl -u ciso-* -f`
- Check disk space: `df -h`
- Check memory: `free -h`

---

## Support

### Documentation Location
- `/opt/ciso-assistant/.deployment-log/`
- Contains step-by-step deployment docs
- Includes all configuration changes
- Has troubleshooting guides

### Key Files
- IP Config: `/opt/ciso-assistant/.ip-config`
- Backend Env: `/opt/ciso-assistant/ciso-assistant-community/backend/.env`
- Frontend Service: `/etc/systemd/system/ciso-frontend-node.service`
- Backend Service: `/etc/systemd/system/ciso-backend.service`
- Caddy Config: `/etc/caddy/Caddyfile`

---

**Deployment Start**: `date +%Y-%m-%d`  
**Estimated Completion**: 1.5-2 hours  
**Token Budget**: 20-25k tokens
