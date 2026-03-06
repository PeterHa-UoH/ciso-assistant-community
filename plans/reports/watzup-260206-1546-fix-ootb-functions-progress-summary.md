# Fix OOTB Functions - Progress Summary

**Date**: 2026-02-06
**Branch**: `fix/ootb-functions` (2 commits ahead of `main`)
**Server**: EC2 `i-0cd9bad11b9438cc0` @ `47.131.96.206`

---

## Changes (6 files, +10/-7 lines)

### Commit 1: `0fd92aeb` - fix: resolve form save failures and add finding categories

**AutocompleteSelect.svelte** (line 422-426):
- `{:else if $value}` → `{:else}` with `value={$value ?? ''}`
- Hidden `<input>` was not rendered when `$value` was empty/null → field missing from POST body

**backend/core/models.py** (line 5338-5340):
- Added 3 new `FindingsAssessment.Category` enum values: `VULN_SCAN`, `THREAT_INTEL`, `OTHER`

### Commit 2: `5534f1fb` - fix: resolve hidden attribute bug preventing form saves in create modals

**AutocompleteSelect.svelte** (line 394):
- `{hidden}` → `hidden={hidden ? true : undefined}`
- Svelte 5 rendered `hidden=""` for empty string values, which is a boolean HTML attribute that hides the element

**4 Form Components** (single-line each):
- `ReferenceControlForm.svelte:72` — `hidden={initialData.folder}` → `hidden={!!initialData.folder}`
- `AppliedControlPolicyForm.svelte:351` — same pattern
- `AssetForm.svelte:121` — same pattern
- `FindingForm.svelte:129` — `hidden={initialData.findings_assessment}` → `hidden={!!initialData.findings_assessment}`

---

## Root Cause Analysis

**Primary bug**: In Svelte 5, `hidden={emptyString}` renders as HTML `<div hidden="">`. The `hidden` HTML attribute is boolean — mere presence hides the element, regardless of value. When `initialData.folder` was `""` (Zod schema default for create forms), the entire Domain/folder selector became invisible. Users couldn't select a required field, so client-side Zod validation silently blocked form submission.

**Secondary bug**: `AutocompleteSelect` only rendered `<input type="hidden">` when `$value` was truthy. For new/empty selections, no hidden input existed in DOM, so the field was completely absent from POST data.

**Why it was hard to find**: Save button appeared clickable, no visible error messages (validation errors rendered inside the hidden div), no POST request sent to backend, no network errors. Only Playwright headless testing revealed the hidden DOM state.

---

## Issue Tracker

| # | Issue | Status | Verification |
|---|-------|--------|-------------|
| 1 | Create Reference Control | **FIXED** | Playwright POST 200, record created |
| 2 | Create Applied Control | **FIXED** | Same hidden attr fix applied |
| 3 | Create Finding | **FIXED** | Same fix for findings_assessment |
| 4 | Create Asset | **FIXED** | Same fix for folder |
| 5 | Create User | **DONE** | hienht8 & hanv1 login verified via API |
| 6 | File Download insecure | **BACKLOG** | Needs HTTPS/self-signed cert |
| 7 | File Upload blocked | **BACKLOG** | IT team Trellix whitelist needed |
| 8 | Add Finding Categories | **DONE** | 3 categories added to enum |

---

## Deployment Notes

- Server repo is on `main` (upstream remote), patches applied via `sed` + base64 SSM commands
- Frontend build requires `NODE_OPTIONS=--max-old-space-size=4096` (OOM on default heap)
- Service names: `ciso-frontend-node`, `ciso-assistant-backend`, `caddy`
- Local branch `fix/ootb-functions` has clean commits for future upstream PR

## Backlog Items
- **#6 HTTPS**: Setup self-signed cert on Caddy for IP-based HTTPS, or accept risk for sandbox
- **#7 Trellix**: Client-side AV blocking uploads — needs IT team to whitelist server IP
- **SES Email**: Configure AWS SES SMTP for user invitation flow (needed for securitytools-poc)
- **AMI Packaging**: Create AMI after all fixes verified, share to account `001979122433`
