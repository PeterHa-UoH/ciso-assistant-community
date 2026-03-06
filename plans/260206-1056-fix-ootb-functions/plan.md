# Fix OOTB Functions - CISO Assistant

**Status**: Phase 1-2 Complete, Deployed to Sandbox
**Branch**: `fix/ootb-functions` (commit `0fd92aeb`)
**EC2**: `i-05e17991cf6aa497f` at `10.0.130.240` (Private Subnet 01, ap-southeast-1a)
**Created**: 2026-02-06

## Overview

Fix 7 broken OOTB functions reported in `IS-GRC-Tool_Request-to-fix-OOTB-functions_20260202.docx`.

## Phases

| Phase | File | Status | Priority |
|-------|------|--------|----------|
| 1 | [phase-01-fix-form-save-issues.md](./phase-01-fix-form-save-issues.md) | **DONE** | HIGHEST |
| 2 | [phase-02-add-finding-categories.md](./phase-02-add-finding-categories.md) | **DONE** | HIGH |
| 3 | [phase-03-server-deploy-config.md](./phase-03-server-deploy-config.md) | Partial | MEDIUM |

## Remaining Work (Phase 3)

- [ ] **#5 - User creation**: Config SES SMTP or create HienHT8/HaNV1 via Django shell
- [ ] **#6 - HTTPS/Download**: Setup self-signed cert or accept risk for sandbox
- [ ] **#7 - Trellix upload**: Document for IT team (not code fix)
- [ ] **Test all fixes on UI**: Verify form saves, new categories visible
- [ ] **Package AMI**: After all verified, create AMI for securitytools-poc

## Dependencies

```
Phase 1 (form fixes) ──┐
                        ├──► Phase 3 (deploy)
Phase 2 (categories) ──┘
```

Phase 1 & 2 can run in parallel. Phase 3 depends on both.
