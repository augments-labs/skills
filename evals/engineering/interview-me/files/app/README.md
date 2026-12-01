# Ledgerly

Small internal reporting tool (Flask + SQLite).

- Roles: `admin` sees every team's reports; `member` sees only their team's.
- All timestamps are stored and shown in UTC.
- Reports are soft-deleted (`deleted_at`), never removed.
