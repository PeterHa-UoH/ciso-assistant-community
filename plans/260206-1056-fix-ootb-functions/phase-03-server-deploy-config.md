# Phase 3: Server Deployment & Configuration

**Priority**: MEDIUM
**Status**: Blocked (EC2 terminated)
**Depends on**: Phase 1, Phase 2

## Context

EC2 instance previously at `13.251.15.11` (ap-southeast-1) has been terminated. Need to create new instance or get clarification from team.

## Sub-tasks

### 3a. EC2 Instance Setup
- [ ] Confirm with team: create new EC2 or use existing infrastructure?
- [ ] If new: launch EC2 in ap-southeast-1, install deps, deploy code
- [ ] If existing: get instance details

### 3b. Email Config (Issue #5 - User Creation)
- [ ] Configure AWS SES SMTP in backend `.env`:
  ```
  EMAIL_HOST=email-smtp.ap-southeast-1.amazonaws.com
  EMAIL_PORT=587
  EMAIL_USE_TLS=True
  EMAIL_HOST_USER=<SES SMTP username>
  EMAIL_HOST_PASSWORD=<SES SMTP password>
  DEFAULT_FROM_EMAIL=noreply@<verified-domain>
  ```
- [ ] Verify SES sender identity is verified
- [ ] Test user creation → welcome email flow
- [ ] Fallback: create HienHT8, HaNV1 via Django shell

### 3c. HTTPS/Download Security (Issue #6)
- [ ] Setup Caddy with self-signed cert for IP access
- [ ] Or document risk acceptance for sandbox HTTP

### 3d. Trellix Upload Issue (Issue #7)
- [ ] Document issue for IT team
- [ ] Request Trellix whitelist for server IP/domain
- [ ] This is IT team action, not code fix

## Success Criteria

- [ ] Server running and accessible
- [ ] All code fixes from Phase 1 & 2 deployed
- [ ] User creation with email working (or fallback users created)
- [ ] HienHT8 and HaNV1 can login
