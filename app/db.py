import os

import psycopg
from psycopg.rows import dict_row

# Same session settings as 03_queries.sql.
SESSION_OPTIONS = "-c search_path=steam_catalog,public -c TimeZone=UTC"


def connect() -> psycopg.Connection:
    """Connection for every page except Ask."""
    return psycopg.connect(
        os.environ["DATABASE_URL"], options=SESSION_OPTIONS, row_factory=dict_row
    )


def connect_readonly() -> psycopg.Connection:
    """Connection for the Ask page only (read-only role)."""
    return psycopg.connect(
        os.environ["READONLY_DATABASE_URL"], options=SESSION_OPTIONS
    )
