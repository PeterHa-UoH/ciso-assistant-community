# Phase 1: Fix Form Save Issues (#1-4)

**Priority**: HIGHEST
**Status**: Pending
**Estimated**: 1-2 hours

## Context

4 entity creation forms fail on Save: Reference Control, Applied Control, Finding, Asset. Bug report says forms accept input but Save fails.

## Root Cause Analysis

The `hidden={initialData.folder}` pattern on `AutocompleteSelect` is designed to hide parent-reference fields when creating from a parent context (e.g., creating Applied Control from within an Audit). When `initialData.folder` is a valid UUID, the field is hidden and the value is pre-set.

**However**, during standalone create (from list page), `initialData` is `{}` so `initialData.folder` is `undefined` (falsy) — the field SHOULD be visible. This means the hidden logic is NOT the root cause.

**Actual investigation needed**: The issue is likely one of:
1. Backend RBAC/permission check on `folder` field — `PermissionDenied` when folder not in user's scope
2. Missing `folder` in form submission despite field being visible
3. Frontend form validation or schema mismatch
4. Backend serializer requiring field that frontend doesn't send

## Investigation Steps

- [ ] Check backend serializer for each model — what fields are required?
- [ ] Check backend permission logic — how does `folder` relate to RBAC?
- [ ] Reproduce locally with docker-compose and inspect network requests
- [ ] Check browser console for 400/403 responses and exact error messages

## Files to Investigate

### Frontend Forms
- `frontend/src/lib/components/Forms/ModelForm/ReferenceControlForm.svelte` (line 72: `hidden={initialData.folder}`)
- `frontend/src/lib/components/Forms/ModelForm/AppliedControlPolicyForm.svelte` (line 351: `hidden={initialData.folder}`)
- `frontend/src/lib/components/Forms/ModelForm/FindingForm.svelte` (line 129: `hidden={initialData.findings_assessment}`)
- `frontend/src/lib/components/Forms/ModelForm/AssetForm.svelte` (line 121: `hidden={initialData.folder}`)

### Backend Models & Serializers
- `backend/core/models.py` — ReferenceControl, AppliedControl, Finding, Asset models
- `backend/core/serializers.py` — serializer field requirements
- `backend/core/views.py` — permission checks on create

### Form Infrastructure
- `frontend/src/lib/components/Forms/ModelForm.svelte` (line 186-232: `missingConstraints` logic)
- `frontend/src/lib/components/Forms/AutocompleteSelect.svelte` — hidden prop behavior

## Fix Strategy

After investigation, likely fixes:
1. If backend requires `folder` but frontend doesn't send it → ensure AutocompleteSelect submits value even when visible
2. If permission check fails → ensure user has access to selected folder
3. If `findings_assessment` is required for Finding but not shown → same pattern fix
4. Add `updateMissingConstraint` calls for required FK fields so user sees clear error

## Success Criteria

- [ ] Create Reference Control from standalone page → saves successfully
- [ ] Create Applied Control from standalone page → saves successfully
- [ ] Create Finding from standalone page → saves successfully
- [ ] Create Asset from standalone page → saves successfully
- [ ] Creating from parent context (e.g., Audit) still works correctly
- [ ] No regressions on edit forms
