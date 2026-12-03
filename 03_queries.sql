\set ON_ERROR_STOP on
SET search_path TO steam_catalog, public;
SET TIME ZONE 'UTC';

-- Q1. Which developers have games last updated in 2025?
SELECT developer.id, developer.name,
       COUNT(*) AS qualifying_games,
       MAX(game.game_last_updated_at) AS latest_game_update
FROM developers AS developer
JOIN application_developers AS link ON developer.id = link.developer_id
JOIN applications AS game ON link.appid = game.appid
WHERE game.type = 'game'
  AND EXTRACT(YEAR FROM game.game_last_updated_at) = 2025
GROUP BY developer.id, developer.name
ORDER BY qualifying_games DESC, developer.id;

-- Q2. Find free strategy games released after 2020.
SELECT game.appid, game.name, game.release_date, game.price_usd
FROM applications AS game
JOIN application_genres AS link ON game.appid = link.appid
JOIN genres AS genre ON link.genre_id = genre.id
WHERE game.type = 'game'
  AND game.is_free_to_play = true
  AND genre.name = 'Strategy'
  AND game.release_date >= '2021-01-01'
ORDER BY game.release_date DESC, game.appid;

-- Q3. Find games similar to Hades that cost less than $15.
-- This compares words in descriptions, not AI embeddings.
-- Similarity = shared words / total different words in both descriptions.
-- We use temporary tables to break the calculation into small steps.
BEGIN;

-- Step 1: split descriptions into lowercase words, keeping each word once per game.
-- The pattern [^a-z0-9]+ splits at spaces and punctuation.
CREATE TEMP TABLE description_words ON COMMIT DROP AS
SELECT DISTINCT appid,
       regexp_split_to_table(LOWER(description), '[^a-z0-9]+') AS word
FROM applications;

DELETE FROM description_words WHERE word = '';

-- Step 2: count the different words in each description.
CREATE TEMP TABLE word_counts ON COMMIT DROP AS
SELECT appid, COUNT(*) AS total_words
FROM description_words
GROUP BY appid;

-- Step 3: count words that each game shares with Hades (sample appid 1001).
CREATE TEMP TABLE shared_words ON COMMIT DROP AS
SELECT game.appid, COUNT(*) AS matching_words
FROM description_words AS game
JOIN description_words AS hades ON game.word = hades.word
WHERE hades.appid = 1001
GROUP BY game.appid;

-- Step 4: calculate the score, filter by price, and show the best matches.
-- Subtract shared words so they are not counted twice in the total.
SELECT game.appid, game.name, game.price_usd,
       ROUND(1.0 * shared.matching_words /
             (game_count.total_words + hades_count.total_words
              - shared.matching_words), 4) AS similarity
FROM applications AS game
JOIN shared_words AS shared ON game.appid = shared.appid
JOIN word_counts AS game_count ON game.appid = game_count.appid
JOIN word_counts AS hades_count ON hades_count.appid = 1001
WHERE game.appid <> 1001
  AND game.type = 'game'
  AND game.price_usd < 15
ORDER BY similarity DESC, game.appid
LIMIT 10;

-- COMMIT removes these temporary tables. The catalogue is unchanged.
COMMIT;

-- Q4. Find horror games that support Linux.
SELECT game.appid, game.name, platform.name AS platform, genre.name AS genre
FROM applications AS game
JOIN application_platforms AS game_platform ON game.appid = game_platform.appid
JOIN platforms AS platform ON game_platform.platform_id = platform.id
JOIN application_genres AS game_genre ON game.appid = game_genre.appid
JOIN genres AS genre ON game_genre.genre_id = genre.id
WHERE game.type = 'game'
  AND platform.name = 'Linux'
  AND genre.name = 'Horror'
ORDER BY game.appid;

-- Q5. Who has the most helpful votes on a Red Dead Redemption 2 review?
-- Sample appid 1002 identifies this game. MAX also lets us return tied winners.
SELECT game.name, review.author_steamid, review.recommendationid,
       review.votes_up, review.review_text
FROM reviews AS review
JOIN applications AS game ON review.appid = game.appid
WHERE game.appid = 1002
  AND review.votes_up = (
      SELECT MAX(votes_up)
      FROM reviews
      WHERE appid = 1002
  )
ORDER BY review.recommendationid;

-- Q6. How many games does each publisher have, and what is their average price?
-- LEFT JOIN keeps publishers even if they have no games.
SELECT publisher.id, publisher.name,
       COUNT(game.appid) AS game_count,
       ROUND(AVG(game.price_usd), 2) AS average_price_usd
FROM publishers AS publisher
LEFT JOIN application_publishers AS link ON publisher.id = link.publisher_id
LEFT JOIN applications AS game ON link.appid = game.appid AND game.type = 'game'
GROUP BY publisher.id, publisher.name
ORDER BY game_count DESC, publisher.id;

-- Q7. Search descriptions for the word "dungeon" (case-insensitive).
SELECT appid, name, description
FROM applications
WHERE type = 'game'
  AND description ILIKE '%dungeon%'
ORDER BY appid;

-- Run Q8-Q10 together, starting with BEGIN and ending with ROLLBACK.
-- These are console maintenance examples; the future AI agent can stay read-only.
BEGIN;

-- Q8. Add a game, then show the row we inserted.
INSERT INTO applications
    (appid, name, description, price_usd, is_free_to_play,
     release_date, game_last_updated_at)
VALUES
    (999001, 'Demo Strategy Game', 'strategy tactics planning',
     19.99, false, '2025-01-01', '2025-09-01 00:00:00+00');

INSERT INTO application_genres (appid, genre_id)
SELECT 999001, id
FROM genres
WHERE name = 'Strategy';

SELECT appid, name, price_usd
FROM applications
WHERE appid = 999001;

-- Q9. Change the price, then show the updated row.
UPDATE applications
SET price_usd = 14.99
WHERE appid = 999001;

SELECT appid, name, price_usd
FROM applications
WHERE appid = 999001;

-- Q10. Delete the game. Its genre link is deleted automatically by the foreign key.
DELETE FROM applications
WHERE appid = 999001;

-- Both counts should be zero.
SELECT COUNT(*) AS remaining_demo_games
FROM applications
WHERE appid = 999001;

SELECT COUNT(*) AS remaining_demo_genre_links
FROM application_genres
WHERE appid = 999001;

-- Undo the demo transaction so it is safe to repeat.
ROLLBACK;
