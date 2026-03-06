# Code Review Report: OOTB Functions Bugfixes

**Branch:** `fix/ootb-functions` (4 commits ahead of `main`)
**Repository:** `PeterHa-UoH/ciso-assistant-community`
**Date:** 2026-03-06
**Author:** phuhd

---

## Executive Summary

Three bug-fix commits resolve **critical entity creation failures** affecting Reference Controls, Applied Controls, Findings, and Assets in the CISO Assistant web application. A fourth commit adds deployment infrastructure files. The fixes address two root causes: a **Svelte 5 HTML attribute behavior change** and a **restrictive CRUD configuration** preventing Findings management from the Applied Controls page.

**Impact:** All entity creation workflows now function correctly in production (EC2 non-Docker deployment).

---

## Commits

| Hash | Message | Files |
|------|---------|-------|
| `0fd92aeb` | fix: resolve form save failures and add finding categories | 6 |
| `5534f1fb` | fix: resolve hidden attribute bug preventing form saves in create modals | 1 |
| `e97b7941` | fix: enable findings creation from applied control page | 1 |
| `1effe098` | chore: add deployment scripts, project config, and documentation | 2723 (infra) |

---

## Bug #1: Form Save Failures on Entity Creation

### Root Cause

Two interrelated issues in `AutocompleteSelect.svelte` caused form submissions to silently fail:

**Issue A — Svelte 5 `hidden` attribute behavior:**

In Svelte 5, passing a string value to the HTML `hidden` attribute renders `hidden=""`, which the browser interprets as `hidden` (boolean true) — the element is hidden regardless of the string content, including empty string `""`.

The `initialData` object (populated by SuperForms + Zod) defaults string fields to `""`. When forms used `hidden={initialData.folder}`, an empty string `""` was passed, causing the `<div>` wrapper (and all its child inputs) to be hidden **and excluded from the form submission payload**.

**Issue B — Missing hidden `<input>` for null/empty values:**

```svelte
<!-- BEFORE: No hidden input rendered when $value is falsy -->
{:else if $value}
    <input type="hidden" name={field} value={$value} />
```

When `$value` was `null`, `undefined`, or `""`, no `<input>` element was rendered. The field was entirely absent from the POST body, causing Django DRF to reject the request (required fields missing) or silently drop the field.

### Fix

**File: `frontend/src/lib/components/Forms/AutocompleteSelect.svelte`**

```diff
- <div class={baseClass} {hidden}>
+ <div class={baseClass} hidden={hidden ? true : undefined}>
```

When `hidden` is falsy (`""`, `null`, `false`), Svelte now renders no `hidden` attribute at all (`undefined` removes the attribute from DOM). When truthy (a real UUID string), it correctly hides the element.

```diff
- {:else if $value}
-     <input type="hidden" name={field} value={$value} />
+ {:else}
+     <input type="hidden" name={field} value={$value ?? ''} />
```

Always renders the hidden input, ensuring the field name is present in every form submission. Nullish coalescing prevents `null` from being sent as the literal string "null".

**Files: 4 Form Components (call-site hardening)**

| File | Change |
|------|--------|
| `AppliedControlPolicyForm.svelte` | `hidden={initialData.folder}` → `hidden={!!initialData.folder}` |
| `AssetForm.svelte` | `hidden={initialData.folder}` → `hidden={!!initialData.folder}` |
| `FindingForm.svelte` | `hidden={initialData.findings_assessment}` → `hidden={!!initialData.findings_assessment}` |
| `ReferenceControlForm.svelte` | `hidden={initialData.folder}` → `hidden={!!initialData.folder}` |

The double-bang `!!` converts empty string `""` to `false` and UUID strings to `true`, providing defense-in-depth at the call site. Combined with the component-level fix, this is a belt-and-suspenders approach protecting all ~45 forms using this component.

### Affected Workflows

| Entity | Before Fix | After Fix |
|--------|-----------|-----------|
| Reference Controls | Create fails silently | Works |
| Applied Controls (standalone) | Create fails silently | Works |
| Assets | Create fails silently | Works |
| Findings | Create fails silently | Works |

---

## Bug #2: Findings Cannot Be Created/Deleted from Applied Control Page

### Root Cause

In `frontend/src/lib/utils/crud.ts`, the `URL_MODEL_MAP` configuration for the `applied-controls` model had `disableCreate: true` and `disableDelete: true` on the findings foreign key field:

```typescript
// BEFORE
{ field: 'applied_controls', urlModel: 'findings', disableCreate: true, disableDelete: true }
```

This removed the Create and Delete buttons from the Findings tab on the Applied Control detail page, making it impossible to manage findings in context.

### Fix

**File: `frontend/src/lib/utils/crud.ts` (line ~317)**

```diff
- {
-     field: 'applied_controls',
-     urlModel: 'findings',
-     disableCreate: true,
-     disableDelete: true
- },
+ { field: 'applied_controls', urlModel: 'findings' },
```

Removed the restrictive flags. Create/Delete buttons now appear on the Findings tab of Applied Control detail pages.

---

## Enhancement: Additional Finding Categories

### Change

**File: `backend/core/models.py` (line ~5339)**

```diff
  PENTEST = "pentest", "Pentest"
  AUDIT = "audit", "Audit"
  SELF_IDENTIFIED = "self_identified", "Self-identified"
+ VULN_SCAN = "vuln_scan", _("Vulnerability Scan")
+ THREAT_INTEL = "threat_intel", _("Threat Intelligence")
+ OTHER = "other", _("Other")
```

Added three new `FindingsAssessment.Category` enum values. These are translatable (`_()` wrapper) and extend the dropdown options when creating findings assessments.

**Migration required:** Yes — Django needs `makemigrations` + `migrate` to update the database column choices. Since this is a `CharField` with `choices`, no schema change occurs (PostgreSQL stores the string value), but Django validates against the choices list.

---

## Risk Assessment

| Risk | Severity | Mitigation |
|------|----------|------------|
| `hidden={hidden ? true : undefined}` could break if a future Svelte version changes attribute handling | Low | Standard DOM behavior; `undefined` removes attribute per spec |
| `value={$value ?? ''}` sends empty string instead of omitting field | Low | Django DRF handles empty string for optional ForeignKey fields (converts to `null`) |
| Removing `disableCreate`/`disableDelete` from findings | Low | Backend permissions still enforced; UI buttons only appear for authorized users |
| New enum values without migration on existing deployments | Medium | Must run `python manage.py migrate` after code update |

---

## Files Changed (Code Only)

| File | Lines Changed | Type |
|------|--------------|------|
| `backend/core/models.py` | +3 | Enhancement |
| `frontend/src/lib/components/Forms/AutocompleteSelect.svelte` | +3 / -3 | Bugfix |
| `frontend/src/lib/components/Forms/ModelForm/AppliedControlPolicyForm.svelte` | +1 / -1 | Bugfix |
| `frontend/src/lib/components/Forms/ModelForm/AssetForm.svelte` | +1 / -1 | Bugfix |
| `frontend/src/lib/components/Forms/ModelForm/FindingForm.svelte` | +1 / -1 | Bugfix |
| `frontend/src/lib/components/Forms/ModelForm/ReferenceControlForm.svelte` | +1 / -1 | Bugfix |
| `frontend/src/lib/utils/crud.ts` | +1 / -6 | Bugfix |
| **Total** | **+11 / -13** | |

---

## Deployment Notes

- **Frontend rebuild required** after applying changes (`NODE_OPTIONS=--max-old-space-size=4096 npm run build`)
- **Backend migration required** for new finding categories (`python manage.py makemigrations && python manage.py migrate`)
- **Services restart**: `ciso-assistant-backend` and `ciso-frontend-node`
- Both sandbox (`its-genai-sandbox`) and production (`aws-securitytools-poc`) have been deployed and verified as of 2026-02-11.
