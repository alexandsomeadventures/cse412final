"""SQL used by the app, adapted from 03_queries.sql with bound parameters."""

GENRE_NAMES = "SELECT name FROM genres ORDER BY name"
PLATFORM_NAMES = "SELECT name::text AS name FROM platforms ORDER BY id"
ALL_APPLICATIONS = "SELECT appid, name, type::text AS type FROM applications ORDER BY appid"

# Browse: games only (Q7 style search), every filter optional, combined with AND.
# "Released after YEAR" follows Q2: release_date >= January 1 of YEAR + 1.
BROWSE = """
SELECT game.appid, game.name, game.price_usd, game.is_free_to_play, game.release_date
FROM applications AS game
WHERE game.type = 'game'
  AND (%(keyword)s::text IS NULL
       OR game.name ILIKE %(keyword)s
       OR game.description ILIKE %(keyword)s)
  AND (%(genre)s::text IS NULL OR EXISTS (
        SELECT 1
        FROM application_genres AS link
        JOIN genres AS genre ON link.genre_id = genre.id
        WHERE link.appid = game.appid AND genre.name = %(genre)s))
  AND (%(platform)s::text IS NULL OR EXISTS (
        SELECT 1
        FROM application_platforms AS link
        JOIN platforms AS platform ON link.platform_id = platform.id
        WHERE link.appid = game.appid AND platform.name::text = %(platform)s))
  AND (%(max_price)s::numeric IS NULL OR game.price_usd <= %(max_price)s::numeric)
  AND (NOT %(free_only)s::boolean OR game.is_free_to_play = true)
  AND (%(after_year)s::int IS NULL
       OR game.release_date >= make_date(%(after_year)s::int + 1, 1, 1))
ORDER BY game.name, game.appid
"""

GAME_DETAIL = """
SELECT game.appid, game.name, game.type::text AS type, game.description,
       game.price_usd, game.is_free_to_play, game.release_date,
       game.game_last_updated_at,
       ARRAY(SELECT developer.name
             FROM application_developers AS link
             JOIN developers AS developer ON link.developer_id = developer.id
             WHERE link.appid = game.appid ORDER BY developer.name) AS developers,
       ARRAY(SELECT publisher.name
             FROM application_publishers AS link
             JOIN publishers AS publisher ON link.publisher_id = publisher.id
             WHERE link.appid = game.appid ORDER BY publisher.name) AS publishers,
       ARRAY(SELECT genre.name
             FROM application_genres AS link
             JOIN genres AS genre ON link.genre_id = genre.id
             WHERE link.appid = game.appid ORDER BY genre.name) AS genres,
       ARRAY(SELECT category.name
             FROM application_categories AS link
             JOIN categories AS category ON link.category_id = category.id
             WHERE link.appid = game.appid ORDER BY category.name) AS categories,
       ARRAY(SELECT platform.name::text
             FROM application_platforms AS link
             JOIN platforms AS platform ON link.platform_id = platform.id
             WHERE link.appid = game.appid ORDER BY platform.id) AS platforms
FROM applications AS game
WHERE game.appid = %(appid)s
"""

# Q5, for any game: every review by votes_up DESC; the top one(s), ties
# included, are flagged with the same MAX(votes_up) comparison.
GAME_REVIEWS = """
SELECT review.recommendationid, review.author_steamid, review.voted_up,
       review.votes_up, review.votes_funny, review.review_text,
       review.timestamp_created,
       review.votes_up = (
           SELECT MAX(votes_up)
           FROM reviews
           WHERE appid = %(appid)s
       ) AS most_helpful
FROM reviews AS review
WHERE review.appid = %(appid)s
ORDER BY review.votes_up DESC, review.recommendationid
"""

# Q3 with the reference game and max price as parameters. The temporary
# tables of Q3 are written as CTEs (same steps) so it runs as one statement.
SIMILAR_GAMES = """
WITH
-- Step 1: split descriptions into lowercase words, keeping each word once per game.
description_words AS (
    SELECT DISTINCT appid, word
    FROM (SELECT appid,
                 regexp_split_to_table(LOWER(description), '[^a-z0-9]+') AS word
          FROM applications) AS split
    WHERE word <> ''
),
-- Step 2: count the different words in each description.
word_counts AS (
    SELECT appid, COUNT(*) AS total_words
    FROM description_words
    GROUP BY appid
),
-- Step 3: count words that each game shares with the reference game.
shared_words AS (
    SELECT game.appid, COUNT(*) AS matching_words
    FROM description_words AS game
    JOIN description_words AS reference ON game.word = reference.word
    WHERE reference.appid = %(appid)s
    GROUP BY game.appid
)
-- Step 4: calculate the score, filter by price, and show the best matches.
SELECT game.appid, game.name, game.price_usd,
       ROUND(1.0 * shared.matching_words /
             (game_count.total_words + reference_count.total_words
              - shared.matching_words), 4) AS similarity
FROM applications AS game
JOIN shared_words AS shared ON game.appid = shared.appid
JOIN word_counts AS game_count ON game.appid = game_count.appid
JOIN word_counts AS reference_count ON reference_count.appid = %(appid)s
WHERE game.appid <> %(appid)s
  AND game.type = 'game'
  AND game.price_usd < %(max_price)s
ORDER BY similarity DESC, game.appid
LIMIT 10
"""

# Q1 with the year as a parameter.
DEVELOPERS_BY_UPDATE_YEAR = """
SELECT developer.id, developer.name,
       COUNT(*) AS qualifying_games,
       MAX(game.game_last_updated_at) AS latest_game_update
FROM developers AS developer
JOIN application_developers AS link ON developer.id = link.developer_id
JOIN applications AS game ON link.appid = game.appid
WHERE game.type = 'game'
  AND EXTRACT(YEAR FROM game.game_last_updated_at) = %(year)s
GROUP BY developer.id, developer.name
ORDER BY qualifying_games DESC, developer.id
"""

# Q6, unchanged.
PUBLISHER_STATS = """
SELECT publisher.id, publisher.name,
       COUNT(game.appid) AS game_count,
       ROUND(AVG(game.price_usd), 2) AS average_price_usd
FROM publishers AS publisher
LEFT JOIN application_publishers AS link ON publisher.id = link.publisher_id
LEFT JOIN applications AS game ON link.appid = game.appid AND game.type = 'game'
GROUP BY publisher.id, publisher.name
ORDER BY game_count DESC, publisher.id
"""

# Q8: add a game and link one genre by name.
INSERT_APPLICATION = """
INSERT INTO applications
    (appid, name, type, description, price_usd, is_free_to_play,
     release_date, game_last_updated_at)
VALUES
    (%(appid)s, %(name)s, %(type)s, %(description)s, %(price)s, %(free)s,
     %(release_date)s, %(last_updated)s)
"""

INSERT_APPLICATION_GENRE = """
INSERT INTO application_genres (appid, genre_id)
SELECT %(appid)s, id
FROM genres
WHERE name = %(genre)s
"""

EDIT_FORM_GAME = """
SELECT appid, name, description, price_usd, is_free_to_play
FROM applications
WHERE appid = %(appid)s
"""

# Q9: change the editable fields.
UPDATE_APPLICATION = """
UPDATE applications
SET name = %(name)s,
    description = %(description)s,
    price_usd = %(price)s,
    is_free_to_play = %(free)s
WHERE appid = %(appid)s
RETURNING appid
"""

# Q10: links and reviews are removed by ON DELETE CASCADE.
DELETE_APPLICATION = """
DELETE FROM applications
WHERE appid = %(appid)s
RETURNING appid, name
"""
