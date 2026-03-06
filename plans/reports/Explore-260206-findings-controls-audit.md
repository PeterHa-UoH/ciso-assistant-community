# CISO Assistant: Findings, Applied Controls, and Audits Exploration Report

**Date:** 2026-02-06  
**Scope:** Understanding relationships between Finding, AppliedControl, and Audit workflows

---

## 1. Finding ↔ AppliedControl Relationship

### Backend Model Relationship (backend/core/models.py)

**Finding Model (line 5423):**
- Inherits from: `NameDescriptionMixin, FolderMixin, FilteringLabelMixin, ETADueDateMixin`
- **Key Field:** `applied_controls = models.ManyToManyField(AppliedControl, ..., related_name="findings", blank=True)`
  - Location: Line 5450-5454
  - Type: Many-to-Many bidirectional relationship
  - Notes: Blank=True means findings can exist without applied controls

**AppliedControl Model (line 2962):**
- Inherits from: `NameDescriptionMixin, FolderMixin, PublishInRootFolderMixin, FilteringLabelMixin`
- **Key Fields:**
  - Line 3011-3016: `evidences = models.ManyToManyField(Evidence, ..., related_name="applied_controls")`
  - Line 3046-3051: `owner = models.ManyToManyField(User, ..., related_name="applied_controls")`
  - No direct FK to Finding (uses reverse relationship from Finding's ManyToMany)

**Relationship Summary:**
```
Finding --[applied_controls (M2M)]--> AppliedControl
         <--[findings (reverse)]--
```

---

## 2. Applied Control Detail Page

### Location
`/Users/phuhd/Downloads/droid-project/ciso-assistant-community/frontend/src/routes/(app)/(internal)/[model=urlmodel]/[id=uuid]/+page.svelte`

### Detail View Configuration (frontend/src/lib/utils/crud.ts, lines 260-326)

**URL Model:** `applied-controls`

**Detail View Fields Displayed:**
```typescript
detailViewFields: [
  { field: 'id' },
  { field: 'folder' },
  { field: 'reference_control' },
  { field: 'category' },
  { field: 'csf_function' },
  { field: 'priority' },
  { field: 'effort' },
  { field: 'control_impact' },
  { field: 'annual_cost_display' },
  { field: 'status' },
  { field: 'created_at', type: 'datetime' },
  { field: 'updated_at', type: 'datetime' },
  { field: 'ref_id' },
  { field: 'name' },
  { field: 'description' },
  { field: 'eta', type: 'date' },
  { field: 'owner' },
  { field: 'expiry_date', type: 'date' },
  { field: 'link' },
  { field: 'progress_field' },
  { field: 'observation' },
  { field: 'security_exceptions', urlModel: 'security-exceptions' },
  { field: 'filtering_labels', urlModel: 'filtering-labels' }
]
```

**Foreign Key Fields (Create/Link Relations):**
```typescript
foreignKeyFields: [
  { field: 'reference_control', urlModel: 'reference-controls' },
  { field: 'folder', urlModel: 'folders', urlParams: 'content_type=DO&content_type=GL' },
  { field: 'evidences', urlModel: 'evidences' },
  { field: 'objectives', urlModel: 'organisation-objectives' },
  { field: 'owner', urlModel: 'users' },
  { field: 'security_exceptions', urlModel: 'security-exceptions' },
  { field: 'filtering_labels', urlModel: 'filtering-labels' },
  { field: 'requirement_assessments', urlModel: 'requirement-assessments' },
  { field: 'risk_scenarios', urlModel: 'risk-scenarios' },
  { field: 'quantitative_risk_scenarios', urlModel: 'quantitative-risk-scenarios' },
  { field: 'assets', urlModel: 'assets' }
]
```

**Reverse Foreign Key Fields (Show Related):**
```typescript
reverseForeignKeyFields: [
  { field: 'applied_controls', urlModel: 'evidences' },
  { field: 'applied_controls', urlModel: 'task-templates' },
  { field: 'applied_controls', urlModel: 'requirement-assessments', 
    disableCreate: true, disableDelete: true },
  { field: 'applied_controls', urlModel: 'risk-scenarios', 
    disableCreate: true, disableDelete: true },
  { field: 'applied_controls', urlModel: 'quantitative-risk-scenarios', 
    disableCreate: true, disableDelete: true },
  { field: 'applied_controls', urlModel: 'findings', 
    disableCreate: true, disableDelete: true },  // <-- KEY: Read-only display
  { field: 'applied_controls', urlModel: 'assets', 
    disableCreate: true, disableDelete: true }
]
```

### Key Finding:
- **Applied Control detail page SHOWS findings as a reverse relationship**
- **Findings cannot be created/linked directly from the Applied Control page** (`disableCreate: true, disableDelete: true`)
- **Findings must be linked via the Finding form itself** (see section 4)
- Applied Controls can be linked to **Evidences directly**

---

## 3. Audit Flow and Findings

### FindingsAssessment Model (backend/core/models.py, line 5333)

**Inheritance:** `FindingsAssessment(Assessment)`

**Category Options (line 5334-5341):**
```python
class Category(models.TextChoices):
    UNDEFINED = "--", "Undefined"
    PENTEST = "pentest", "Pentest"
    AUDIT = "audit", "Audit"              # <-- Audit category
    SELF_IDENTIFIED = "self_identified", "Self-identified"
    VULN_SCAN = "vuln_scan", _("Vulnerability Scan")
    THREAT_INTEL = "threat_intel", _("Threat Intelligence")
    OTHER = "other", _("Other")
```

**Key Fields:**
```python
# Line 5357-5363: Direct Evidence Association
evidences = models.ManyToManyField(
    Evidence,
    blank=True,
    help_text="Evidences related to the follow-up",
    related_name="findings_assessments",
    verbose_name=_("Evidences"),
)

# Line 5435-5437: One-to-Many with Finding
# In Finding model:
findings_assessment = models.ForeignKey(
    FindingsAssessment, on_delete=models.CASCADE, related_name="findings"
)
```

### Finding Model - Audit Integration (line 5423)

**Evidence Linking:**
```python
# Line 5477-5483: Direct Evidence Association
evidences = models.ManyToManyField(
    Evidence,
    blank=True,
    help_text="Evidences related to the follow-up",
    related_name="findings",
    verbose_name=_("Evidences"),
)
```

### Audit Flow Chain:
```
FindingsAssessment (category="audit")
    ↓
    ├── evidences [M2M] → Evidence
    ├── findings [1:M] → Finding
    │   ├── evidences [M2M] → Evidence  (Can link to evidences from audit)
    │   ├── applied_controls [M2M] → AppliedControl
    │   └── status: [undefined, identified, confirmed, dismissed, assigned, in_progress, mitigated, resolved, deprecated]
    └── owner, reviewers, perimeter, folder
```

### Finding Severity & Status (line 5466-5475)
```python
severity = models.SmallIntegerField(
    choices=Severity.choices,  # undefined, low, medium, high, critical
    default=Severity.UNDEFINED
)

status = models.CharField(
    choices=Status.choices,
    default=Status.UNDEFINED,
    max_length=32,
)
```

### Key Finding:
- **Findings CAN be linked to evidences in the audit workflow**
- Both FindingsAssessment and Finding have direct M2M relationships to Evidence
- A Finding Assessment (audit) can have multiple Findings
- Each Finding can have its own set of Evidences AND linked Applied Controls

---

## 4. Finding Form Fields

### Location
`/Users/phuhd/Downloads/droid-project/ciso-assistant-community/frontend/src/lib/components/Forms/ModelForm/FindingForm.svelte`

### Form Fields (in order):

**Primary Fields (Always visible):**
1. **ref_id** (TextField)
   - Reference ID for the finding
   
2. **severity** (Select)
   - Options: undefined, low, medium, high, critical
   
3. **owner** (AutocompleteSelect - Multiple)
   - Users who own the finding
   - Only non-third-party users
   
4. **status** (Select)
   - Options: undefined, identified, confirmed, dismissed, assigned, in_progress, mitigated, resolved, deprecated
   
5. **eta** (Date Field)
   - Estimated Time of Arrival for resolution
   
6. **findings_assessment** (AutocompleteSelect - Single)
   - Required: Links finding to a FindingsAssessment
   - Hidden if initialData.findings_assessment exists
   
7. **applied_controls** (AutocompleteSelect - Multiple)
   - Links finding to applied controls
   - Shows extra field: folder/str
   - **Includes "+ button to quickly create new applied control**
     - Lines 144-152: Modal opens with pre-filled findings=[current_finding_id]

**Additional Fields (in Dropdown/More section):**

8. **vulnerabilities** (AutocompleteSelect - Multiple)
   - Link to Vulnerability records
   - Shows extra field: folder/str
   
9. **evidences** (AutocompleteSelect - Multiple)
   - **KEY: Can link to evidences from audit**
   - Shows extra field: folder/str
   - Uses "auto" label field (ref_id + name)
   
10. **due_date** (Date Field)
    - Due date for finding resolution
    
11. **filtering_labels** (AutocompleteSelect - Multiple)
    - Custom labels
    - Allows user-created options
    
12. **observation** (MarkdownField)
    - Rich text observation/notes about the finding

### Form Context
```typescript
// Lines 44: Parent Findings Assessment Lock Check
let isParentLocked = $derived(object?.findings_assessment?.is_locked || false);

// Lines 50-77: Modal for creating Applied Control
// Pre-fills findings with current finding ID
const modalAppliedControlCreateForm = (field: string) => {
  // Opens CreateModal with AppliedControlSchema
  // Pre-populated findings: [page.data.object.id]
  // Action: /applied-controls?/create
}
```

### Key Finding:
- Finding form provides complete control flow for linking:
  - **Applied Controls** (with quick create modal)
  - **Evidences** (from audit/findings assessment)
  - **Vulnerabilities**
  - **Labels and custom metadata**
- Form respects parent FindingsAssessment lock state
- Evidence linking is core to the form UI (not hidden in dropdown)

---

## 5. Finding URL Model Configuration (frontend/src/lib/utils/crud.ts, lines 1266-1284)

```typescript
findings: {
  name: 'finding',
  localName: 'finding',
  localNamePlural: 'findings',
  verboseName: 'Finding',
  verboseNamePlural: 'Findings',
  
  // Fields that point TO other models
  foreignKeyFields: [
    { field: 'findings_assessment', urlModel: 'findings-assessments' },
    { field: 'applied_controls', urlModel: 'applied-controls' },
    { field: 'evidences', urlModel: 'evidences' }
  ],
  
  // Fields that show related records FROM other models
  reverseForeignKeyFields: [
    { field: 'findings', urlModel: 'applied-controls' },
    { field: 'findings', urlModel: 'evidences' }
  ],
  
  // Dropdown select fields
  selectFields: [
    { field: 'severity', valueType: 'number' },
    { field: 'status' }
  ]
}
```

---

## 6. Summary Answers

### Q1: What is the relationship between Finding and AppliedControl?
**A:** Many-to-Many bidirectional relationship (through `applied_controls` field in Finding model). A Finding can be linked to multiple Applied Controls, and an Applied Control can be linked to multiple Findings. The relationship is optional (blank=True).

### Q2: Does Applied Control detail page show/allow creating/linking Findings?
**A:** 
- **SHOWS:** Yes - Findings appear as a reverse foreign key field
- **CREATE:** No - `disableCreate: true`
- **LINK/DELETE:** No - `disableDelete: true`
- **To link:** Must be done from the Finding form itself

### Q3: How does Audit flow handle Findings?
**A:**
- Audit = FindingsAssessment with category="audit"
- FindingsAssessment can have multiple Findings
- Both FindingsAssessment and Finding have direct M2M links to Evidence
- **Findings CAN be linked to evidences in audit workflow**
- Severity ranges: undefined, low, medium, high, critical
- Status workflow: undefined → identified → confirmed → [assigned, in_progress, dismissed] → [mitigated, resolved]

### Q4: What fields does the Finding form have?
**A:** 12 main fields:
- **Primary (7):** ref_id, severity, owner, status, eta, findings_assessment, applied_controls
- **Secondary (5 in dropdown):** vulnerabilities, evidences, due_date, filtering_labels, observation
- **Special:** Quick-create button for applied controls with auto-linking to current finding

---

## 7. Related Files Reference

### Backend
- `/backend/core/models.py` (lines 2962, 5333, 5423) - Model definitions
- `/backend/core/serializers.py` (lines 682+, 1785+, 1827+) - Serializers
- `/backend/core/views.py` (lines 1810, 6756) - ViewSets

### Frontend
- `/frontend/src/lib/components/Forms/ModelForm/FindingForm.svelte` - Form implementation
- `/frontend/src/lib/utils/crud.ts` (lines 260-326, 1266-1284) - URL model configuration
- `/frontend/src/routes/(app)/(internal)/[model=urlmodel]/[id=uuid]/+page.svelte` - Generic detail view

---

## 8. Unresolved Questions

1. **Lock Mechanism Details:** What exactly locks when a FindingsAssessment is locked? (read-only status change observed, need full implementation details)
2. **Cascade Behavior:** What happens to Findings when a FindingsAssessment is deleted?
3. **Evidence Linking Flow:** Are there audit trails for evidence linking in findings?
4. **Applied Control Creation from Finding:** Full flow of the modal create feature and cascade effects

