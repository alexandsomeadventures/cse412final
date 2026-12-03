# Phase 2 report: Steam catalogue database

Group members: Madi Mykhayev, Arsen Talgat, Rufat Babayev

## 1. Scope and changes from Phase 1

The database supports browsing games and DLC, developers, publishers, genres, categories, platforms, and reviews. It implements the five example questions in the proposal through SQL, with an explicit lexical definition of description similarity. It also supports keyword searches, aggregations, and administrative insert/update/delete operations.

This phase delivers the PostgreSQL database and console demonstration. The LLM agent, FastAPI server, user interface, and external model integration are future application work. The supplied phase instructions do not require a GUI demonstration. A deployed agent would need separate implementation and read-only database permissions; this submission does not claim to implement that agent.

The Phase 1 diagram already uses table-like entities. Its 12-table structure is preserved, with these corrections:

| Proposal gap | Implemented resolution |
|---|---|
| No price column | `applications.price_usd NUMERIC(10,2)`, nonnegative, with USD explicitly fixed for this sample |
| No free-to-play indicator | `is_free_to_play BOOLEAN`; a free-to-play entry must have zero price |
| No release date | `release_date DATE`; distinct from database creation time |
| Ambiguous update date | `game_last_updated_at TIMESTAMPTZ` for game events; `created_at` and `updated_at` for database records |
| No raw description / undefined embeddings | `description TEXT` plus an executable Jaccard word-similarity query; unused `description_embedding` and `review_embedding` fields are omitted |
| Mixed epoch and timestamp representations | Review event times use `TIMESTAMPTZ`; a future epoch import must convert source values consistently |
| Unclear review-author model | Preserve `author_steamid` and author snapshot fields in reviews; no separate user account entity was present in the diagram |

Lexical similarity is a documented scope adjustment. It compares words, not semantic embeddings, and cannot recognize synonyms reliably. This submission does not claim AI-powered semantic matching. The sample only needs English tokenization. A future semantic version would require an embedding model, vector storage, and a defined distance metric.

System requirements mentioned as dataset metadata in the proposal are not modeled in its ER diagram or requested in the example queries. They are not implemented here. This is not a complete mirror of every Steam metadata field, a regional price-history database, or a production Steam API importer.

## 2. ER-to-relational transformation

Each entity becomes a relation with a primary key. Applications to reviews is one-to-many: `reviews.appid` references `applications.appid`. Each application-to-lookup many-to-many relationship becomes a junction table with a composite primary key.

| Relation | Primary key | Referenced relations / relationship |
|---|---|---|
| applications | appid | Game or DLC catalogue entry |
| reviews | recommendationid | appid -> applications |
| developers | id | Developer lookup |
| publishers | id | Publisher lookup |
| genres | id | Genre lookup |
| categories | id | Feature/category lookup |
| platforms | id | Platform lookup |
| application_developers | (appid, developer_id) | applications and developers |
| application_publishers | (appid, publisher_id) | applications and publishers |
| application_genres | (appid, genre_id) | applications and genres |
| application_categories | (appid, category_id) | applications and categories |
| application_platforms | (appid, platform_id) | applications and platforms |

Junction relations avoid comma-separated values and support multiple developers, publishers, genres, categories, and platforms per game. The sample contains multiple links to exercise these relationships. Lookup names are unique. Primary keys prohibit null identifiers and duplicate relationships. Foreign keys prevent orphan reviews and links.

Deleting an application cascades to its reviews and relationship rows. Deleting a referenced lookup entry is rejected by the default foreign-key action. Reviews have an additional unique constraint on `(appid, author_steamid)`, representing at most one current review per author/application. Revision history is outside scope. Author statistics are retained as review snapshots, not maintained as current user-profile attributes.

The enum types constrain application kind to game/DLC and platforms to Windows/macOS/Linux. Prices use exact decimal `NUMERIC(10,2)` instead of integer or approximate floating-point values. This supports cents and meets the rubric's intent that price data not lose fractional values. Booleans represent yes/no facts, dates represent release days, timezone-aware timestamps represent events, and text stores descriptions and identifiers that are not used arithmetically. Review vote scores are bounded decimal values between 0 and 1. Playtime values are nonnegative minutes; review and recent playtime cannot exceed lifetime playtime.

The database enforces nonempty names, nonnegative prices/counts, valid date ordering, and zero prices for free-to-play entries. Zero price does not imply free-to-play because a paid title could temporarily be free. Update triggers maintain database-record modification timestamps. Timezone comparisons use UTC for reproducible calendar boundaries. Indexes support review ranking, common price/release filters, and traversal from lookup values to applications. At this small sample size, query correctness is the priority; no large-scale performance claim is made.

## 3. Data preparation and loading

The assignment permits synthetic data. Every row in this submission is synthetic, including metadata, prices, descriptions, developer/publisher associations, and reviews associated with the names Hades and Red Dead Redemption 2. The application IDs are local fixture IDs, not official Steam app IDs. Account identifiers are fictitious. The original proposed Steam dataset was not downloaded or verified for this submission.

`02_sample_data.sql` uses a sequence of `INSERT VALUES` and `INSERT SELECT` statements. PostgreSQL `generate_series` produces deterministic sample rows directly in SQL. It loads lookup tables, applications, junction tables, and finally reviews, satisfying foreign-key dependencies. A transaction prevents partially loaded data. No COPY step is necessary because INSERT is explicitly permitted.

| Table | Loaded rows |
|---|---:|
| applications | 120 (109 games, 11 DLC entries) |
| reviews | 600 |
| developers | 12 |
| publishers | 6 |
| genres | 6 |
| categories | 4 |
| platforms | 3 |
| application_developers | 122 |
| application_publishers | 121 |
| application_genres | 124 |
| application_categories | 250 |
| application_platforms | 220 |

There are five reviews per catalogue entry. Five fictitious authors each review all 120 entries. This intentionally compact fixture is sufficient for joins and ranking, but is not intended to model real user behavior. The dataset includes free/paid entries, multiple release years, both game and DLC types, platform differences, and enough text overlap for similarity ranking.

## 4. Queries and observed results

All statements appear in `03_queries.sql`. Game-search queries explicitly exclude DLC. Results refer only to the provided synthetic dataset.

| Query | Application purpose / SQL concepts | Observed result |
|---|---|---|
| Q1 | Developers with games last updated in 2025; joins, EXTRACT of the update year, COUNT, MAX, GROUP BY | 9 developers; Synthetic Developer 2 has 9 qualifying games |
| Q2 | Free strategy games released after 2020; joins and conjunctive filtering | 7 games, including Synthetic Free Strategy |
| Q3 | Games similar in description to Hades and under $15; temporary tables, word counts, joins, score ordering | Top 10 results; Synthetic Underworld Escape ranks first at 0.7143 |
| Q4 | Horror games supporting Linux; joins across two junction tables | Synthetic Linux Horror |
| Q5 | Most helpful-voted review author for Red Dead Redemption 2; aggregate subquery, ties preserved | Author 90000000000000005, with 51 helpful votes |
| Q6 | Catalogue size and average game price by publisher; LEFT JOIN, COUNT, AVG | 6 publisher groups |
| Q7 | Search descriptions for dungeon; ILIKE filtering | 25 games |
| Q8 | Insert a game and its genre relationship; INSERT followed by SELECT | Demo game 999001 at $19.99 |
| Q9 | Update the demo price; UPDATE followed by SELECT | Demo game at $14.99 |
| Q10 | Delete the demo game; DELETE followed by count checks and cascade verification | Zero remaining demo games and genre links |

Q1 interprets "last updated in 2025" as a game-event timestamp in calendar year 2025. Q2 interprets "after 2020" as January 1, 2021 onward. Q3 defines Jaccard similarity as the number of distinct words shared by two descriptions divided by the number of distinct words in their union. Descriptions are lowercased and split into alphanumeric tokens, duplicate tokens are removed, the reference game is excluded, and only games with shared words and prices below the threshold are shown. Temporary tables split tokenization, word counting, and shared-word counting into separate steps. They are removed at COMMIT. Results are ordered by the displayed score rounded to four decimal places, then by application ID. It is an actual text-comparison calculation rather than hardcoded result matching.

Q5 uses helpful-vote count (`votes_up`), not the review's positive/negative opinion (`voted_up`), and returns every tied winner. Q6 includes publishers with no games and leaves their average as NULL. A game with several publishers counts once within each associated publisher's group.

The write operations are grouped inside a transaction and end in ROLLBACK so the demonstration can be repeated without changing the seeded database. SELECT statements show the inserted and updated row, and count checks confirm deletion of the game and its genre link. These are administrator console operations; the planned agent can still be restricted to SELECT.

## 5. Rubric coverage and demonstration

| Rubric item | Evidence |
|---|---|
| Entity and relationship transformation: 3 points | Section 2 mapping, `01_schema.sql`, console table/key inspection |
| Completion relative to proposal: 1 point | All 12 diagram tables and five example questions; explicit changes and remaining application scope in Section 1 |
| Data import and populated tables: 3 points | SQL INSERT load script; Run SELECT * from each of the 12 populated tables in psql |
| Information representation/types: 1 point | Explicit decimal prices, date/time values, booleans, identifiers, keys, and constraints; `\d` inspection |
| INSERT demo: 1 point | Q8 |
| UPDATE demo: 1 point | Q9 |
| DELETE demo: 0.5 points | Q10 |
| Two SELECT demos: 1.5 points | Q2 and Q4, plus five additional SELECT examples |
| Report and PostgreSQL console demonstration | This report and the three SQL scripts, run in numbered order through psql |

The rubric allows the data import to be completed before the demonstration. We can show the import script, populated tables, and then execute the application and modification queries directly in psql. No GUI is required. The completion point remains subject to the instructor's interpretation of the documented scope changes, especially lexical rather than semantic similarity.

## 6. Verification

The package was tested on PostgreSQL 18.6 in a new isolated cluster, using a local Unix socket and no network listener. The complete setup, all queries, and the full console demonstration completed successfully. Verification ran before and after the write demonstration and confirmed unchanged table counts.

Development-time verification validated all 12 expected row counts and key query fixtures. It also confirmed rejection of negative prices, nonzero free-to-play prices, orphan foreign keys, duplicate relationship keys, invalid review scores, game updates preceding release, null required names, and deletion of referenced genres. Rejected test statements were isolated in exception subtransactions. The cascade demonstration confirms that deleting the demo application removes its genre link.

The generated fixtures establish query behavior; they do not validate actual Steam data quality or large-catalogue performance. The lexical similarity method, synthetic provenance, and omitted application components should be disclosed when presenting the work.
