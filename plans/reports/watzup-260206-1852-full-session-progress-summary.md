# Fix OOTB Functions - Full Session Progress Summary

**Date**: 2026-02-06
**Branch**: `fix/ootb-functions` (2 commits ahead of `main` + 1 uncommitted change)
**Server**: EC2 `i-0cd9bad11b9438cc0` @ `47.131.96.206`

---

## All Changes

### Committed: `0fd92aeb` - fix: resolve form save failures and add finding categories

| File | Change | Lines |
|------|--------|-------|
| `AutocompleteSelect.svelte:422-426` | `{:else if $value}` → `{:else}` with `value={$value ?? ''}` | +2/-2 |
| `backend/core/models.py:5338-5340` | Added `VULN_SCAN`, `THREAT_INTEL`, `OTHER` to FindingsAssessment.Category | +3/0 |

### Committed: `5534f1fb` - fix: resolve hidden attribute bug preventing form saves in create modals

| File | Change | Lines |
|------|--------|-------|
| `AutocompleteSelect.svelte:394` | `{hidden}` → `hidden={hidden ? true : undefined}` | +1/-1 |
| `ReferenceControlForm.svelte:72` | `hidden={initialData.folder}` → `hidden={!!initialData.folder}` | +1/-1 |
| `AppliedControlPolicyForm.svelte:351` | Same pattern | +1/-1 |
| `AssetForm.svelte:121` | Same pattern | +1/-1 |
| `FindingForm.svelte:129` | `hidden={initialData.findings_assessment}` → `hidden={!!initialData.findings_assessment}` | +1/-1 |

### Uncommitted: Enable creating findings from Applied Control detail page

| File | Change | Lines |
|------|--------|-------|
| `crud.ts:317-322` | Removed `disableCreate: true, disableDelete: true` for findings in applied-controls reverseForeignKeyFields | +1/-5 |

---

## Root Cause Analysis

### Bug 1: Svelte 5 hidden attribute (form save failures #1-4)
- `hidden={emptyString}` renders `<div hidden="">` in HTML
- `hidden` is boolean attribute → element hidden regardless of value
- `initialData.folder` defaults to `""` (Zod schema) → folder selector invisible → required field can't be filled → Zod validation blocks POST silently

### Bug 2: Hidden input not rendered (POST data missing)
- `AutocompleteSelect` only rendered `<input type="hidden">` when `$value` truthy
- Empty/null selection = no input in DOM = field absent from POST body

### Bug 3: Findings not creatable from Applied Controls
- `crud.ts` had `disableCreate: true` for findings reverse FK in applied-controls config
- Team needed to create/link findings directly from Applied Control detail page

---

## Deployment Summary

### Server Patches (via SSM + base64)
All 3 changes deployed to `47.131.96.206`:
1. AutocompleteSelect fixes (hidden attr + hidden input)
2. Form component `hidden={!!value}` fixes (4 files)
3. crud.ts findings enable (latest deploy)

### Users Created on Server
| Email | Password | Group |
|-------|----------|-------|
| `admin@ciso-assistant.local` | `ChangeMe123!` | superuser |
| `hienht8@techcombank.com.vn` | `CisoAssistant@2026!` | BI-UG-ADM |
| `hanv1@techcombank.com.vn` | `CisoAssistant@2026!` | BI-UG-ADM |
| `huongntt95@techcombank.com.vn` | `CisoAssistant@2026!` | BI-UG-ADM |
| `anhhtq3@techcombank.com.vn` | `CisoAssistant@2026!` | BI-UG-ADM |
| `anhndh2@techcombank.com.vn` | `CisoAssistant@2026!` | BI-UG-ADM |

### AMI Packaging
| AMI | Name | Status |
|-----|------|--------|
| `ami-09f7809016a9c2013` | ciso-assistant-v3-final-20260206 | Source (AWS CMK encrypted) |
| `ami-0d607e4682fa7e376` | ciso-assistant-v3-sharable-20260206 | **Shared** to `001979122433` |
| `ami-09b8f669667ace6d0` | ciso-assistant-v2 (no update-ip.sh) | **Deregistered** |

- **KMS Key**: `d5eee75d-a2f3-46fa-a483-96574cc66aa4` (alias: ciso-assistant-ami-share)
- **Cross-account sharing**: AWS Managed CMK can't share → copy with custom CMK → share key + AMI

### IP Update Script
- `/opt/ciso-assistant/update-ip.sh` installed on server (included in AMI)
- Auto-detects private IP from EC2 IMDSv2 metadata
- Updates `.env`, systemd ORIGIN, restarts all services
- Usage after launch: `sudo bash /opt/ciso-assistant/update-ip.sh`

---

## Issue Tracker

| # | Issue | Status | Notes |
|---|-------|--------|-------|
| 1 | Create Reference Control | **FIXED** | hidden attr fix |
| 2 | Create Applied Control | **FIXED** | hidden attr fix |
| 3 | Create Finding | **FIXED** | hidden attr fix |
| 4 | Create Asset | **FIXED** | hidden attr fix |
| 5 | Create Users | **DONE** | 6 users created |
| 6 | File Download insecure | **BACKLOG** | HTTPS/self-signed cert |
| 7 | File Upload blocked | **BACKLOG** | Trellix whitelist (IT team) |
| 8 | Add Finding Categories | **DONE** | 3 categories added |
| 9 | Create Finding from Applied Control | **FIXED** | Removed disableCreate |
| 10 | AMI for securitytools-poc | **DONE** | Shared to 001979122433 |

---

## Lessons Learned
- **User model has no `name` field** - use only email/password/is_active when creating via Django shell
- **AWS Managed CMK blocks cross-account sharing** - must copy AMI with custom CMK + share key policy
- **Frontend build needs 4GB heap** - `NODE_OPTIONS=--max-old-space-size=4096`
- **SSM base64 approach** - most reliable for complex scripts with special characters
- **Svelte 5 boolean attributes** - `hidden=""` is truthy in HTML, always use explicit boolean conversion
