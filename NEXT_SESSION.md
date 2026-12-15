# Next session — start here

1. Read `PROJECT_MASTER.md` and `TASK_QUEUE.md`.
2. Backend: `cd server && dotnet test` needs PostgreSQL. In the cloud container: start the test cluster
   `su postgres -c "/usr/lib/postgresql/16/bin/pg_ctl -D /var/lib/postgresql/authentic-test -o '-p 55432 -k /tmp' -l /tmp/pg.log start"` (role `authentic_test`).
   Expect **67 passed**.
3. iOS: there is still no compiled build. If a Mac is available, open `Authenticatie.xcodeproj`, pick a team, build, run Cmd+U. Expect some compile errors in code written without a compiler; fix them before adding features.
4. Swift syntax check without Xcode: tree-sitter script (see `TEST_REPORT.md`); `#Preview` and one multi-line `|` expression in `TOTP.swift` are known grammar gaps, not errors.
5. The UI is a 1:1 copy of the three design sheets (see `docs/preview/`). Keep that style. Then continue `TASK_QUEUE.md` "Next" (item 2b: identity beyond the screens).
6. Don't: deploy, buy services, rename the bundle ID, redraw the official logo symbol, or show "verified" without all server checks.
