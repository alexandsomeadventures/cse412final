"""Ask page: question -> Claude -> one SELECT -> run on the read-only connection."""

import os
import re
from pathlib import Path

import anthropic
import psycopg
from psycopg import errors

from . import db

MAX_ROWS = 200
SCHEMA_FILE = Path(__file__).resolve().parent.parent / "01_schema.sql"

EXAMPLE_QUESTIONS = [
    "Which developers have games last updated in 2025?",
    "Find free strategy games released after 2020.",
    "Find games similar to Hades that cost less than $15.",
    "Find horror games that support Linux.",
    "Who has the most helpful review on Red Dead Redemption 2?",
]

SYSTEM_PROMPT = """You write PostgreSQL 16 queries for a Steam catalogue database.
Reply with exactly one SELECT statement (WITH ... SELECT is allowed) that answers
the user's question, and nothing else: no explanation, no markdown, no code
fences, no comments, no trailing semicolon.

All tables are in schema steam_catalog, which is on the search_path.
- Games are rows of applications with type = 'game'.
- A review's helpfulness is votes_up; return every tied top review.
- For questions asking for games "similar to" another game, reply with exactly
  this query, changing only <GAME NAME> (the reference game's name),
  <MAX PRICE> (the price limit; if the question gives none, remove the line
  "AND game.price_usd < <MAX PRICE>") and <N> (10 unless the question gives a
  different number). Change nothing else in it:

WITH description_words AS (
    SELECT DISTINCT appid, word
    FROM (SELECT appid,
                 regexp_split_to_table(LOWER(description), '[^a-z0-9]+') AS word
          FROM applications) AS split
    WHERE word <> ''
),
word_counts AS (
    SELECT appid, COUNT(*) AS total_words
    FROM description_words
    GROUP BY appid
),
shared_words AS (
    SELECT game.appid, COUNT(*) AS matching_words
    FROM description_words AS game
    JOIN description_words AS reference ON game.word = reference.word
    WHERE reference.appid = (SELECT appid FROM applications WHERE name = '<GAME NAME>')
    GROUP BY game.appid
)
SELECT game.appid, game.name, game.price_usd,
       ROUND(1.0 * shared.matching_words /
             (game_count.total_words + reference_count.total_words
              - shared.matching_words), 4) AS similarity
FROM applications AS game
JOIN shared_words AS shared ON game.appid = shared.appid
JOIN word_counts AS game_count ON game.appid = game_count.appid
JOIN word_counts AS reference_count
  ON reference_count.appid = (SELECT appid FROM applications WHERE name = '<GAME NAME>')
WHERE game.appid <> (SELECT appid FROM applications WHERE name = '<GAME NAME>')
  AND game.type = 'game'
  AND game.price_usd < <MAX PRICE>
ORDER BY similarity DESC, game.appid
LIMIT <N>

- Look games up by name with ILIKE rather than guessing appid values.

Schema (table and column definitions):
{schema}
"""

# Words that never belong in a read-only query. The read-only role and the
# READ ONLY transaction are the real guarantee; this check rejects early.
FORBIDDEN_WORDS = re.compile(
    r"\b(insert|update|delete|merge|truncate|drop|alter|create|grant|revoke|"
    r"copy|call|into|lock|vacuum)\b",
    re.IGNORECASE,
)


class AskError(Exception):
    """An error with a message that is safe and readable to show on the page."""


def _schema_text() -> str:
    text = SCHEMA_FILE.read_text(encoding="utf-8")
    types = re.findall(r"CREATE TYPE[^;]*;", text)
    tables = re.findall(r"CREATE TABLE.*?\n\);", text, re.DOTALL)
    return "\n\n".join(types + tables)


def generate_sql(question: str) -> str:
    api_key = os.environ.get("LLM_API_KEY")
    model = os.environ.get("LLM_MODEL")
    if not api_key or not model:
        raise AskError("LLM_API_KEY and LLM_MODEL must be set in .env.")

    client = anthropic.Anthropic(api_key=api_key, timeout=60.0)
    try:
        response = client.messages.create(
            model=model,
            max_tokens=16000,
            system=SYSTEM_PROMPT.format(schema=_schema_text()),
            messages=[{"role": "user", "content": question}],
        )
    except anthropic.AuthenticationError:
        raise AskError("The Claude API rejected the API key (LLM_API_KEY).") from None
    except anthropic.NotFoundError:
        raise AskError(f"The Claude API does not know the model '{model}' (LLM_MODEL).") from None
    except anthropic.RateLimitError:
        raise AskError("The Claude API rate limit was reached. Try again shortly.") from None
    except anthropic.APIStatusError as exc:
        raise AskError(f"The Claude API returned an error ({exc.status_code}).") from None
    except anthropic.APIConnectionError:
        raise AskError("Could not reach the Claude API. Check the network connection.") from None

    if response.stop_reason == "refusal":
        raise AskError("The model declined to answer this question.")
    text = "".join(block.text for block in response.content if block.type == "text")
    text = re.sub(r"^\s*```(?:sql)?\s*|\s*```\s*$", "", text, flags=re.IGNORECASE)
    if not text.strip():
        raise AskError("The model did not return any SQL.")
    return text.strip()


def validate_select(sql: str) -> str:
    """Return the statement without trailing semicolons, or raise AskError."""
    statement = re.sub(r"[\s;]+$", "", sql.strip())
    if not statement:
        raise AskError("The generated SQL is empty.")
    if ";" in statement:
        raise AskError("Rejected: only a single SQL statement is allowed.")
    if "--" in statement or "/*" in statement:
        raise AskError("Rejected: SQL comments are not allowed.")
    first_word = statement.split(None, 1)[0].lower()
    if first_word not in ("select", "with"):
        raise AskError("Rejected: only a SELECT statement is allowed.")
    found = FORBIDDEN_WORDS.search(statement)
    if found:
        raise AskError(f"Rejected: '{found.group(0).upper()}' is not allowed in a SELECT query.")
    return statement


def run_readonly(statement: str) -> tuple[list[str], list[tuple], bool]:
    """Run on READONLY_DATABASE_URL; return columns, at most MAX_ROWS rows, truncated flag."""
    try:
        with db.connect_readonly() as conn:
            conn.execute("SET TRANSACTION READ ONLY")
            conn.execute("SET LOCAL statement_timeout = '5s'")
            # A server-side cursor only accepts a query, and fetches only
            # the rows we keep.
            with conn.cursor(name="ask_query") as cur:
                cur.execute(statement)
                columns = [col.name for col in cur.description]
                rows = cur.fetchmany(MAX_ROWS + 1)
            conn.rollback()
    except errors.QueryCanceled:
        raise AskError("The query took longer than 5 seconds and was cancelled.") from None
    except psycopg.Error as exc:
        message = exc.diag.message_primary or str(exc).strip() or type(exc).__name__
        raise AskError(f"The SQL failed: {message}") from None
    return columns, rows[:MAX_ROWS], len(rows) > MAX_ROWS
