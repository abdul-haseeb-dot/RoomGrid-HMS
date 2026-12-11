# RoomGrid HMS — Hotel Management System

## Project Structure
- `database/` — PostgreSQL scripts (`00_reset.sql` to `04_clear_data.sql`)
- `docs/` — Project documentation and reports
- `frontend/server/` — Node.js + Express + `pg` REST API
- `frontend/client/` — React + TypeScript + Tailwind CSS dashboard

## 1. Database Setup (PostgreSQL)
Create a database named `roomgrid_hms` in pgAdmin (or `psql`) and run the SQL scripts in order:
1. `database/00_reset.sql`
2. `database/01_schema.sql`
3. `database/02_triggers_and_procedures.sql`
4. `database/03_seed.sql`

## 2. Start the Backend (`frontend/server`)
```powershell
cd frontend/server
copy .env.example .env   # set PGDATABASE and PGPASSWORD to your local PostgreSQL credentials
npm install
npm start                # runs on http://localhost:5000