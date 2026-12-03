\set ON_ERROR_STOP on
-- ALL rows are synthetic classroom fixtures, including metadata for real titles.
-- No live Steam prices, user records, reviews, or release dates are claimed.
-- Run once after 01_schema.sql. Duplicate keys deliberately reject repeat loads.
BEGIN;
SET search_path TO steam_catalog, public;
INSERT INTO developers (name)
SELECT 'Synthetic Developer ' || n FROM generate_series(1,12) AS s(n) ORDER BY n;
INSERT INTO publishers (name)
SELECT 'Synthetic Publisher ' || n FROM generate_series(1,6) AS s(n) ORDER BY n;
INSERT INTO genres (name) VALUES
('Action'), ('Strategy'), ('Horror'), ('RPG'), ('Adventure'), ('Simulation');
INSERT INTO categories (name) VALUES
('Single-player'), ('Multi-player'), ('Co-op'), ('Controller support');
INSERT INTO platforms (name) VALUES ('Windows'), ('macOS'), ('Linux');

INSERT INTO applications
    (appid, name, type, description, price_usd, is_free_to_play, release_date, game_last_updated_at)
VALUES
(1001, 'Hades', 'game', 'roguelike action dungeon combat mythology escape', 24.99, false, '2020-09-17', '2025-05-01 00:00:00+00'),
(1002, 'Red Dead Redemption 2', 'game', 'western adventure open world story exploration', 59.99, false, '2019-11-05', '2025-03-01 00:00:00+00'),
(1003, 'Synthetic Underworld Escape', 'game', 'roguelike action dungeon combat mythology adventure', 9.99, false, '2022-01-01', '2025-06-01 00:00:00+00'),
(1004, 'Synthetic Free Strategy', 'game', 'strategy tactics empire turn based planning', 0, true, '2023-04-01', '2025-07-01 00:00:00+00'),
(1005, 'Synthetic Linux Horror', 'game', 'horror survival mystery darkness exploration', 12.50, false, '2021-10-01', '2024-08-01 00:00:00+00'),
(1006, 'Synthetic Dungeon Tactics', 'game', 'roguelike dungeon combat strategy tactics', 14.99, false, '2024-02-01', '2025-08-01 00:00:00+00');

INSERT INTO applications
    (appid, name, type, description, price_usd, is_free_to_play, release_date, game_last_updated_at)
SELECT 1000+n, 'Synthetic Catalog Item ' || n,
       CASE WHEN n % 10 = 0 THEN 'dlc'::app_type ELSE 'game'::app_type END,
       CASE n % 4
         WHEN 0 THEN 'strategy tactics empire turn based planning'
         WHEN 1 THEN 'horror survival mystery darkness exploration'
         WHEN 2 THEN 'roguelike action dungeon combat adventure'
         ELSE 'simulation building management city exploration' END,
       CASE WHEN n % 4 = 0 THEN 0 ELSE (n % 30) + 0.99 END,
       n % 4 = 0,
       DATE '2019-01-01' + n * 17,
       CASE WHEN n % 2 = 0 THEN TIMESTAMPTZ '2025-09-01 00:00:00+00'
            ELSE TIMESTAMPTZ '2024-09-01 00:00:00+00' END
FROM generate_series(7,120) AS s(n);

INSERT INTO application_developers
SELECT appid, ((appid-1001) % 12 + 1)::integer FROM applications;
INSERT INTO application_developers VALUES (1001,2), (1003,5);
INSERT INTO application_publishers
SELECT appid, ((appid-1001) % 6 + 1)::integer FROM applications;
INSERT INTO application_publishers VALUES (1001,2);
INSERT INTO application_genres
SELECT appid, ((appid-1001) % 6 + 1)::integer FROM applications;
INSERT INTO application_genres VALUES (1004,2), (1005,3), (1003,1), (1006,2);
INSERT INTO application_categories
SELECT appid, 1 FROM applications;
INSERT INTO application_categories
SELECT appid, 2 FROM applications WHERE appid % 3 = 0;
INSERT INTO application_categories
SELECT appid, 3 FROM applications WHERE appid % 4 = 0;
INSERT INTO application_categories
SELECT appid, 4 FROM applications WHERE appid % 2 = 0;
INSERT INTO application_platforms SELECT appid, 1 FROM applications;
INSERT INTO application_platforms SELECT appid, 2 FROM applications WHERE appid % 2 = 0;
INSERT INTO application_platforms SELECT appid, 3 FROM applications WHERE appid % 3 = 0;

-- Five reviews per application, from five fictitious account identifiers.
-- Repeated author snapshot values are consistent within this sample.
INSERT INTO reviews (
    recommendationid, appid, author_steamid, author_num_games_owned,
    author_num_reviews, author_playtime_forever, author_playtime_last_two_weeks,
    author_playtime_at_review, author_last_played, language, review_text,
    timestamp_created, timestamp_updated, voted_up, votes_up, votes_funny,
    weighted_vote_score, comment_count, steam_purchase, received_for_free,
    written_during_early_access)
SELECT 'SYN-' || a.appid || '-' || r,
       a.appid, (90000000000000000::bigint + r)::text, 150+r, 120,
       1000+r*100, r*20, 800+r*100, TIMESTAMPTZ '2025-09-20 00:00:00+00',
       'english', 'Synthetic review ' || r || ' for ' || a.name || '. Classroom sample only.',
       TIMESTAMPTZ '2025-09-10 00:00:00+00', TIMESTAMPTZ '2025-09-11 00:00:00+00',
       r <> 1, r*10 + a.appid % 7, r, r::numeric/5, r*2, true, false, false
FROM applications a CROSS JOIN generate_series(1,5) AS s(r);
COMMIT;
