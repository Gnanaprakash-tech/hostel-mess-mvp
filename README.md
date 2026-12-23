# hostel-mess-mvp

# Hostel Mess MVP: Flutter PWA + secure server file + Neon

The browser talks only to your own website. A small server file (`server/`) talks to Neon,
keeps the URLs and the login session hidden, and allows only the 15 known tables.

```
database/   01_schema.sql, 02_security.sql, 03_starter_data.sql   -> NO URLs inside; run in Neon SQL Editor
server/     proxy.js + api/[...path].js + vercel.json + .env.example   (runs on Vercel)
packages/mess_core, apps/mess_app, apps/admin_panel               (Flutter web, no secrets)
.github/workflows/deploy.yml                                      (builds + deploys in the cloud)
```

## Where the Neon URLs go
Only into **Vercel > Project > Settings > Environment Variables** (names in `server/.env.example`):
`AUTH_URL`, `DATA_API_URL`, `SITE_URL`, `LOGIN_DOMAIN`. Not in the SQL files, not in Flutter, not on GitHub.
You do NOT need Neon's `postgresql://` connection string at all.

## Steps
1. Neon SQL Editor: run the 3 SQL files in order.
2. GitHub: create a private repo, upload this whole folder (branch `main`).
3. Vercel: create 2 empty projects (`mess-main`, `mess-admin`; Framework "Other"). In each, add the 4 environment variables.
   In `SITE_URL` put that project's public address (e.g. https://mess-main.vercel.app).
4. Neon > Auth > trusted domains: add both public addresses.
5. GitHub repo > Settings > Secrets and variables > Actions > add secrets:
   `VERCEL_TOKEN` (Vercel > Account > Tokens), `VERCEL_ORG_ID` (Vercel team/account settings),
   `VERCEL_PROJECT_ID_MAIN`, `VERCEL_PROJECT_ID_ADMIN` (each project > Settings > General).
6. Push to `main` (or Actions > Run workflow). Wait for green.
7. Open `https://<main-address>/api/health` : expect `"auth":200` and `"dataApi":401` (or 200).
8. Create users in Neon (Auth > Users), add their rows to `user_account` (see the bottom of `03_starter_data.sql`), then sign in at the main address.

## Notes
- `index.html` is already created by the Flutter build; nothing to rename.
- Netlify works the same way (its functions can also call Neon); only the wrapper file and deploy command change.
- Change test passwords before sharing the address.
