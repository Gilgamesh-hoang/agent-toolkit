# Naming: business meaning, not UI

Every class, record, method, variable, constant, test name and enum value is named after the business concept it models or the business step it performs. The backend does not know which screen consumes it.

## Rules

- Name by domain meaning: shift, assignment, instance, version, punch, record, claimant, attendance, leave. Name a step by the business action: `resolveDayAssignments`, `placeRecords`, `findDeletedProfileIds`.
- Do not use presentation words for what the backend computes or assembles: layout, view, screen, page, modal, popup, tab, panel, card, widget, grid, row, column, cell, tooltip, badge, label, render, display, draw, paint. `DailyDetailLayout` was wrong; `DayProfileBlocks` states what it holds.
- Do not name after the shape of the data when a business word exists: `data`, `info`, `item`, `obj`, `temp`, `result`, `map1`, `Helper`, `Manager`, `Util`, `Wrapper` say nothing. A map is named by what it keys and holds: `ruleByVersion`, `finalShiftIdsByInstance`.
- Names that mirror a published API contract (a JSON field or DTO the FE already consumes) stay as they are, and a new field takes its name from the business fact it reports (`deleted`), not from how the FE will show it (`showDeletedLabel`).
- Test method names and test data describe the business scenario ("delete day of a single deleted instance"), not the UI path that revealed it.
- Comments follow the same rule: explain the business reason, never what a screen does with the value.

## Check before naming

Would this name still be right if the consumer were a CSV export or a batch job instead of a screen? If not, rename it.

## Applying to existing code

Match the surrounding idiom, but do not copy an existing UI-flavoured name into new code. Renaming a symbol goes through GitNexus `rename`, never find-and-replace.
