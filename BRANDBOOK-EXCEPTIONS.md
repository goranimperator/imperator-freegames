# Brandbook exceptions

Deliberate deviations from the Imperator brandbook, one fenced `yaml` block per entry. The brandbook check (`tools/check.py` in `imperator-apps-brandbook`) reads this file: a declared deviation is reported as EXCEPTION instead of a failure, and it is still shown on every run.

```yaml
id: FG-001
rule: panel.width-340
reason: The panel is 400pt wide, not 340pt. Every row carries the game's banner (103 x 48pt) beside the 13pt title and the store details; at 400pt the text beside the picture has 257pt, at 340pt it would have 197pt. Decided by Goran on 2026-12-19.
review_by: 2027-06-01
status: active
```
