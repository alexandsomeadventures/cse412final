# Steam Catalog web app

A FastAPI + Jinja2 web app on the `steam_catalog` PostgreSQL schema
(`01_schema.sql`, `02_sample_data.sql`, `03_queries.sql`).

Pages: Browse (`/`), Game detail with similar games (`/games/{appid}`),
Stats (`/stats`), Admin (`/admin`), Ask (`/ask`).

## Prerequisites

- Python 3.11 or newer
- Docker with Docker Compose (for PostgreSQL 16)
- An Anthropic API key (for the Ask page)

## Configuration

All settings come from `.env` in this folder (see `.env.example`):

| Variable | Used by |
|---|---|
| `LLM_API_KEY` | Ask page: Anthropic API key |
| `LLM_MODEL` | Ask page: Claude model name |
| `POSTGRES_PASSWORD` | docker-compose: password of the `steam_admin` database user |
| `READONLY_DB_PASSWORD` | docker-compose / `04_readonly_role.sql`: password of the `steam_readonly` role |
| `DATABASE_URL` | Browse, detail, Stats, Admin (`steam_admin`) |
| `READONLY_DATABASE_URL` | Ask page only (`steam_readonly`) |

The passwords inside the two URLs must match `POSTGRES_PASSWORD` and
`READONLY_DB_PASSWORD`. If you have no `.env` yet, copy `.env.example` to
`.env` and replace every placeholder.

## Setup and run

Run these from this folder (the one with `docker-compose.yml`).

1. Start PostgreSQL. On the first start (empty volume) it runs
   `01_schema.sql`, `02_sample_data.sql`, then `04_readonly_role.sql`:

   ```
   docker compose up -d
   ```

   Wait until `docker compose logs db` shows
   `database system is ready to accept connections` after the init scripts.

2. Create a virtual environment and install the dependencies:

   ```
   python -m venv .venv
   .venv\Scripts\activate          # Windows
   source .venv/bin/activate       # macOS / Linux
   pip install -r requirements.txt
   ```

3. Start the app:

   ```
   uvicorn app.main:app --reload
   ```

4. Open http://127.0.0.1:8000

To reset the database to the sample data, remove the volume and start again
(this deletes all changes): `docker compose down -v` then `docker compose up -d`.

## Ask page safety

- Connects only with `READONLY_DATABASE_URL`. The `steam_readonly` role from
  `04_readonly_role.sql` has `USAGE` on `steam_catalog` and `SELECT` on its tables only.
- Rejects anything that is not one `SELECT` statement (`WITH ... SELECT` allowed).
- Runs in a `READ ONLY` transaction with `statement_timeout = 5s`.
- Shows at most 200 rows.

## Database dump

The dump contains the `steam_catalog` schema and its data (`pg_dump -n steam_catalog`).
Run it inside the database container, then copy the file out:

```
docker compose exec db pg_dump -U steam_admin -d steam -n steam_catalog -f /tmp/steam_catalog_dump.sql
docker compose cp db:/tmp/steam_catalog_dump.sql ./steam_catalog_dump.sql
```

With a local `pg_dump` (version 16 or newer) you can instead run:

```
pg_dump "postgresql://steam_admin:<password>@localhost:5432/steam" -n steam_catalog -f steam_catalog_dump.sql
```

Roles are not part of a schema dump. After restoring the dump into a new
database, create the read-only role again with `04_readonly_role.sql`
(it reads the password from the `READONLY_DB_PASSWORD` environment variable):

```
psql "<admin connection URL>" -f 04_readonly_role.sql
```
