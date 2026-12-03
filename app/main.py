from datetime import date, datetime, timezone
from decimal import Decimal, InvalidOperation
from pathlib import Path

from dotenv import load_dotenv

BASE_DIR = Path(__file__).resolve().parent.parent
load_dotenv(BASE_DIR / ".env")

import psycopg  # noqa: E402
from fastapi import FastAPI, Form, Request  # noqa: E402
from fastapi.responses import HTMLResponse  # noqa: E402
from fastapi.staticfiles import StaticFiles  # noqa: E402
from fastapi.templating import Jinja2Templates  # noqa: E402
from psycopg import errors  # noqa: E402

from . import ask, db, queries  # noqa: E402

app = FastAPI(title="Steam Catalog")
app.mount("/static", StaticFiles(directory=BASE_DIR / "static"), name="static")
templates = Jinja2Templates(directory=BASE_DIR / "templates")
templates.env.filters["money"] = lambda value: "" if value is None else f"${value:,.2f}"


def render(request: Request, name: str, active: str, status_code: int = 200, **context):
    context["active"] = active
    return templates.TemplateResponse(request, name, context, status_code=status_code)


# ---------- input parsing (readable messages instead of 422 errors) ----------

def parse_int(value: str, label: str, minimum: int | None = None, maximum: int | None = None) -> int:
    try:
        number = int(value.strip())
    except ValueError:
        raise ValueError(f"{label} must be a whole number.") from None
    if (minimum is not None and number < minimum) or (maximum is not None and number > maximum):
        raise ValueError(f"{label} must be between {minimum} and {maximum}.")
    return number


def parse_price(value: str, label: str) -> Decimal:
    try:
        number = Decimal(value.strip())
    except InvalidOperation:
        raise ValueError(f"{label} must be a number, for example 9.99.") from None
    if not number.is_finite():
        raise ValueError(f"{label} must be a number, for example 9.99.")
    return number


def parse_date(value: str, label: str) -> date:
    try:
        return date.fromisoformat(value.strip())
    except ValueError:
        raise ValueError(f"{label} must be a date (YYYY-MM-DD).") from None


def parse_timestamp(value: str, label: str) -> datetime:
    try:
        moment = datetime.fromisoformat(value.strip())
    except ValueError:
        raise ValueError(f"{label} must be a date and time.") from None
    return moment if moment.tzinfo else moment.replace(tzinfo=timezone.utc)


def escape_like(text: str) -> str:
    return text.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")


# ---------- database error messages ----------

CHECK_MESSAGES = {
    "applications_appid_check": "App ID must be greater than 0.",
    "applications_name_check": "Name cannot be blank.",
    "applications_description_check": "Description cannot be blank.",
    "applications_price_usd_check": "Price cannot be negative.",
    "applications_check": "A free-to-play game must have a price of 0.",
    "applications_check1": "Last updated cannot be earlier than the release date.",
}


def db_error_message(exc: psycopg.Error) -> str:
    diag = exc.diag
    if isinstance(exc, errors.UniqueViolation):
        return "An application with this App ID already exists."
    if isinstance(exc, errors.CheckViolation):
        return CHECK_MESSAGES.get(
            diag.constraint_name, f"The value breaks the rule '{diag.constraint_name}'."
        )
    if isinstance(exc, errors.NotNullViolation):
        return f"A value is required for '{diag.column_name}'."
    if isinstance(exc, errors.ForeignKeyViolation):
        return "This change refers to a record that does not exist."
    return f"The database rejected the change: {diag.message_primary or type(exc).__name__}."


# ---------- 1. Browse ----------

@app.get("/", response_class=HTMLResponse)
def browse(
    request: Request,
    keyword: str = "",
    genre: str = "",
    platform: str = "",
    max_price: str = "",
    free_only: str = "",
    after_year: str = "",
):
    form = {
        "keyword": keyword, "genre": genre, "platform": platform,
        "max_price": max_price, "free_only": bool(free_only), "after_year": after_year,
    }
    params = {
        "keyword": f"%{escape_like(keyword.strip())}%" if keyword.strip() else None,
        "genre": genre or None,
        "platform": platform or None,
        "max_price": None,
        "free_only": bool(free_only),
        "after_year": None,
    }
    error = None
    try:
        if max_price.strip():
            params["max_price"] = parse_price(max_price, "Max price")
        if after_year.strip():
            params["after_year"] = parse_int(after_year, "Released after year", 1, 9998)
    except ValueError as exc:
        error = str(exc)

    with db.connect() as conn:
        genres = [row["name"] for row in conn.execute(queries.GENRE_NAMES)]
        platforms = [row["name"] for row in conn.execute(queries.PLATFORM_NAMES)]
        games = [] if error else conn.execute(queries.BROWSE, params).fetchall()

    return render(
        request, "browse.html", "browse",
        form=form, genres=genres, platforms=platforms, games=games, error=error,
    )


# ---------- 2 + 3. Game detail with similar games ----------

@app.get("/games/{appid}", response_class=HTMLResponse)
def game_detail(request: Request, appid: int, max_price: str = "15"):
    similar_error = None
    try:
        price_limit = parse_price(max_price, "Max price")
    except ValueError as exc:
        similar_error, price_limit = str(exc), None

    with db.connect() as conn:
        game = conn.execute(queries.GAME_DETAIL, {"appid": appid}).fetchone()
        if game is None:
            return render(request, "game.html", "browse", 404, game=None, appid=appid)
        reviews = conn.execute(queries.GAME_REVIEWS, {"appid": appid}).fetchall()
        similar = []
        if price_limit is not None:
            similar = conn.execute(
                queries.SIMILAR_GAMES, {"appid": appid, "max_price": price_limit}
            ).fetchall()

    return render(
        request, "game.html", "browse",
        game=game, reviews=reviews, similar=similar,
        max_price=max_price, similar_error=similar_error,
    )


# ---------- 4. Stats ----------

@app.get("/stats", response_class=HTMLResponse)
def stats(request: Request, year: str = "2025"):
    error = None
    developers = []
    with db.connect() as conn:
        try:
            year_number = parse_int(year, "Year", 1, 9999)
            developers = conn.execute(
                queries.DEVELOPERS_BY_UPDATE_YEAR, {"year": year_number}
            ).fetchall()
        except ValueError as exc:
            error = str(exc)
        publishers = conn.execute(queries.PUBLISHER_STATS).fetchall()
    return render(
        request, "stats.html", "stats",
        year=year, developers=developers, publishers=publishers, error=error,
    )


# ---------- 5. Admin ----------

def admin_page(request: Request, status_code: int = 200, **overrides):
    with db.connect() as conn:
        genres = [row["name"] for row in conn.execute(queries.GENRE_NAMES)]
        applications = conn.execute(queries.ALL_APPLICATIONS).fetchall()
    context = {
        "genres": genres, "applications": applications,
        "add": {"type": "game"}, "add_error": None, "add_ok": None,
        "edit": None, "edit_error": None, "edit_ok": None,
        "delete": None, "delete_error": None, "delete_ok": None,
    }
    context.update(overrides)
    return render(request, "admin.html", "admin", status_code, **context)


def load_game_for_form(appid_text: str) -> dict:
    appid = parse_int(appid_text, "App ID")
    with db.connect() as conn:
        game = conn.execute(queries.EDIT_FORM_GAME, {"appid": appid}).fetchone()
    if game is None:
        raise ValueError(f"No application with App ID {appid}.")
    return game


@app.get("/admin", response_class=HTMLResponse)
def admin(request: Request, edit: str = "", delete: str = ""):
    overrides = {}
    if edit:
        try:
            game = load_game_for_form(edit)
            overrides["edit"] = {**game, "price_usd": str(game["price_usd"])}
        except ValueError as exc:
            overrides["edit_error"] = str(exc)
    if delete:
        try:
            overrides["delete"] = load_game_for_form(delete)
        except ValueError as exc:
            overrides["delete_error"] = str(exc)
    return admin_page(request, **overrides)


@app.post("/admin/add", response_class=HTMLResponse)
def admin_add(
    request: Request,
    appid: str = Form(""),
    name: str = Form(""),
    type: str = Form("game"),
    description: str = Form(""),
    price: str = Form(""),
    free: str = Form(""),
    release_date: str = Form(""),
    last_updated: str = Form(""),
    genre: str = Form(""),
):
    form = {
        "appid": appid, "name": name, "type": type, "description": description,
        "price": price, "free": bool(free), "release_date": release_date,
        "last_updated": last_updated, "genre": genre,
    }
    try:
        params = {
            "appid": parse_int(appid, "App ID"),
            "name": name,
            "type": type,
            "description": description,
            "price": parse_price(price, "Price"),
            "free": bool(free),
            "release_date": parse_date(release_date, "Release date"),
            "last_updated": parse_timestamp(last_updated, "Last updated"),
            "genre": genre,
        }
        if type not in ("game", "dlc"):
            raise ValueError("Type must be game or dlc.")
        if not genre:
            raise ValueError("Choose a genre.")
        with db.connect() as conn, conn.transaction():
            conn.execute(queries.INSERT_APPLICATION, params)
            linked = conn.execute(queries.INSERT_APPLICATION_GENRE, params)
            if linked.rowcount != 1:
                raise ValueError(f"Unknown genre '{genre}'.")
    except ValueError as exc:
        return admin_page(request, 400, add=form, add_error=str(exc))
    except psycopg.Error as exc:
        return admin_page(request, 400, add=form, add_error=db_error_message(exc))
    return admin_page(
        request, add_ok=f"Added '{name}' (App ID {params['appid']}).",
    )


@app.post("/admin/edit", response_class=HTMLResponse)
def admin_edit(
    request: Request,
    appid: str = Form(""),
    name: str = Form(""),
    description: str = Form(""),
    price: str = Form(""),
    free: str = Form(""),
):
    form = {
        "appid": appid, "name": name, "description": description,
        "price_usd": price, "is_free_to_play": bool(free),
    }
    try:
        params = {
            "appid": parse_int(appid, "App ID"),
            "name": name,
            "description": description,
            "price": parse_price(price, "Price"),
            "free": bool(free),
        }
        with db.connect() as conn:
            updated = conn.execute(queries.UPDATE_APPLICATION, params).fetchone()
        if updated is None:
            raise ValueError(f"No application with App ID {params['appid']}.")
    except ValueError as exc:
        return admin_page(request, 400, edit=form, edit_error=str(exc))
    except psycopg.Error as exc:
        return admin_page(request, 400, edit=form, edit_error=db_error_message(exc))
    return admin_page(
        request, edit=form, edit_ok=f"Saved changes to App ID {params['appid']}.",
    )


@app.post("/admin/delete", response_class=HTMLResponse)
def admin_delete(request: Request, appid: str = Form(""), confirm: str = Form("")):
    try:
        appid_number = parse_int(appid, "App ID")
        if confirm != "yes":
            raise ValueError("Deletion was not confirmed.")
        with db.connect() as conn:
            deleted = conn.execute(queries.DELETE_APPLICATION, {"appid": appid_number}).fetchone()
        if deleted is None:
            raise ValueError(f"No application with App ID {appid_number}.")
    except ValueError as exc:
        return admin_page(request, 400, delete_error=str(exc))
    except psycopg.Error as exc:
        return admin_page(request, 400, delete_error=db_error_message(exc))
    return admin_page(
        request, delete_ok=f"Deleted '{deleted['name']}' (App ID {deleted['appid']}).",
    )


# ---------- 6. Ask ----------

@app.get("/ask", response_class=HTMLResponse)
def ask_form(request: Request, q: str = ""):
    return render(
        request, "ask.html", "ask",
        question=q, examples=ask.EXAMPLE_QUESTIONS,
        sql=None, columns=[], rows=[], truncated=False, error=None,
        max_rows=ask.MAX_ROWS,
    )


@app.post("/ask", response_class=HTMLResponse)
def ask_run(request: Request, question: str = Form("")):
    context = {
        "question": question, "examples": ask.EXAMPLE_QUESTIONS,
        "sql": None, "columns": [], "rows": [], "truncated": False, "error": None,
        "max_rows": ask.MAX_ROWS,
    }
    if not question.strip():
        context["error"] = "Type a question first."
        return render(request, "ask.html", "ask", 400, **context)
    try:
        context["sql"] = ask.generate_sql(question)
        statement = ask.validate_select(context["sql"])
        context["columns"], context["rows"], context["truncated"] = ask.run_readonly(statement)
    except ask.AskError as exc:
        context["error"] = str(exc)
    return render(request, "ask.html", "ask", **context)
