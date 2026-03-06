# Phase 2: Add Finding Categories (#8)

**Priority**: HIGH
**Status**: Pending
**Estimated**: 30 min

## Context

`FindingsAssessment.Category` is a `TextChoices` enum, currently hardcoded with 3 values: Pentest, Audit, Self-identified. Team needs 3 more categories.

## New Categories to Add

| Value | Label |
|-------|-------|
| `VULN_SCAN` | Vulnerability Scan |
| `THREAT_INTEL` | Threat Intelligence |
| `OTHER` | Other |

## Files to Modify

### 1. Backend Model
**File**: `backend/core/models.py` ~line 5334-5338

Current enum:
```python
class Category(models.TextChoices):
    PENTEST = "PENTEST", _("Pentest")
    AUDIT = "AUDIT", _("Audit")
    SELF_IDENTIFIED = "SELF_IDENTIFIED", _("Self-identified")
```

Add after `SELF_IDENTIFIED`:
```python
    VULN_SCAN = "VULN_SCAN", _("Vulnerability Scan")
    THREAT_INTEL = "THREAT_INTEL", _("Threat Intelligence")
    OTHER = "OTHER", _("Other")
```

### 2. Database Migration
```bash
cd backend && python manage.py makemigrations core -n "add_findings_assessment_categories"
python manage.py migrate
```

### 3. No Frontend Changes Needed
- API `/findings-assessments/category` auto-returns `Category.choices`
- Frontend filter uses `optionsEndpoint` so auto-updates
- Exports use `get_category_display()` so auto-updates
- PDF template uses `{{ findings_assessment.get_category_display }}` so auto-updates

## Implementation Steps

- [ ] Read current `FindingsAssessment.Category` enum in `backend/core/models.py`
- [ ] Add 3 new choices: VULN_SCAN, THREAT_INTEL, OTHER
- [ ] Run `makemigrations` and verify migration file
- [ ] Run `migrate` to apply
- [ ] Verify API returns new categories

## Success Criteria

- [ ] New categories visible in FindingsAssessment create/edit form dropdown
- [ ] Existing data unaffected (old categories still work)
- [ ] Migration runs without errors
