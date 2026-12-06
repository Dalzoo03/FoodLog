# Decision records

Every technical choice in FoodLog is written down here with the evidence behind it, so it can be re-checked later instead of re-argued. One file per decision, numbered in order. A later record that changes an earlier one says so ("Supersedes 000N") and the earlier one gets a "Superseded by" line.

| # | Decision | Status |
|---|---|---|
| [0001](0001-seoul-coordinates-epsg5174.md) | Seoul LOCALDATA X/Y are EPSG:5174 | Accepted |
| [0002](0002-public-place-ranking.md) | Rank name matches before address-only matches | Accepted |
| [0003](0003-import-recent-closures.md) | Import places closed in the last 3 years as CLOSED | Superseded by 0005 |
| [0004](0004-postgresql-pg-trgm.md) | Move the backend DB from H2 to PostgreSQL + pg_trgm | Accepted |
| [0005](0005-nationwide-mois-source.md) | Nationwide catalog from the MOIS APIs; retire the Seoul source | Accepted |

Template: Context → Decision → Alternatives considered → Evidence (numbers, commands, dates) → Consequences / open issues.
