\set ON_ERROR_STOP on
-- Replaces the placeholder text from 02_sample_data.sql with invented,
-- realistic-looking text. All names are fictional.
--   applications.name : "Synthetic Catalog Item N" -> invented title;
--                       "Synthetic X" (appids 1003-1006) -> "X".
--   developers.name / publishers.name : invented studio / publisher names.
--   reviews.review_text : a short review that fits the game's description
--                         and is positive when voted_up, negative otherwise.
-- Only those text columns change. Every update matches placeholder text only,
-- so rows already changed are left alone and the file is safe to re-run.
-- Run after 02_sample_data.sql.
BEGIN;
SET search_path TO steam_catalog, public;

-- The touch_updated_at triggers would also rewrite updated_at. Switch them
-- off for this transaction only so no other column changes (needs superuser).
SET LOCAL session_replication_role = replica;

-- ---------------------------------------------------------------- names ---
CREATE TEMP TABLE new_application_names (
    appid bigint PRIMARY KEY,
    new_name text NOT NULL UNIQUE
) ON COMMIT DROP;

INSERT INTO new_application_names (appid, new_name) VALUES
-- Sample titles: drop the "Synthetic " prefix.
(1003, 'Underworld Escape'),
(1004, 'Free Strategy'),
(1005, 'Linux Horror'),
(1006, 'Dungeon Tactics'),
-- Strategy: "strategy tactics empire turn based planning"
(1008, 'Throne of Vellmark'),
(1012, 'Ashgrove Dominion'),
(1016, 'Kestrelfall Accord'),
(1020, 'Throne of Vellmark: Winter Campaign'),          -- DLC
(1024, 'Banners over Orlath'),
(1028, 'The Quorvan Pact'),
(1032, 'Embervale Conquest'),
(1036, 'Sablecrest Tactics'),
(1040, 'Ashgrove Dominion: Iron Coast'),                -- DLC
(1044, 'Dunmarrow Empires'),
(1048, 'Halvern Marches'),
(1052, 'Cindral Command'),
(1056, 'Tessaline Wars'),
(1060, 'Kestrelfall Accord: The Southern Reach'),       -- DLC
(1064, 'Grimhallow Regency'),
(1068, 'Veyrith Sovereigns'),
(1072, 'Lanterns of Qalmora'),
(1076, 'Pellucid Crown'),
(1080, 'Banners over Orlath: Sea Lords'),               -- DLC
(1084, 'Duskmere Gambit'),
(1088, 'Thornwick Assembly'),
(1092, 'Varrowmoor Strategium'),
(1096, 'Zephrine Turnfront'),
(1100, 'The Quorvan Pact: Broken Oaths'),               -- DLC
(1104, 'Mirefall Hegemony'),
(1108, 'Hollowpeak Ledger'),
(1112, 'Brassmoor Chancellery'),
(1116, 'Ivoryspire Doctrine'),
(1120, 'Embervale Conquest: Ashen Frontier'),           -- DLC
-- Horror: "horror survival mystery darkness exploration"
(1009, 'Whispers under Corvalle'),
(1013, 'The Hollins Lantern'),
(1017, 'Nightwell Sanatorium'),
(1021, 'Ossuary of Vane'),
(1025, 'Black Pines Signal'),
(1029, 'The Drowned Chapel of Ilmor'),
(1033, 'Quietfield Hollow'),
(1037, 'Murkwater Lodge'),
(1041, 'Ashen Cradle'),
(1045, 'Velmoor Static'),
(1049, 'The Grey Orchard'),
(1053, 'Lamplight Below Harrow'),
(1057, 'Cellar of Seven Bells'),
(1061, 'Hushwood Parish'),
(1065, 'The Pale Tenant'),
(1069, 'Sorrowmarsh'),
(1073, 'Tallowgrave'),
(1077, 'Under Wenlock Mill'),
(1081, 'The Ninth Room of Esk'),
(1085, 'Fogbound Vigil'),
(1089, 'Hemlock Terminus'),
(1093, 'Grievance Hill'),
(1097, 'The Stillwater Recordings'),
(1101, 'Moth Hour'),
(1105, 'Blackthorn Cistern'),
(1109, 'Carrion Belfry'),
(1113, 'Wraithmere Station'),
(1117, 'The Unlit Hallway of Odd'),
-- Roguelike: "roguelike action dungeon combat adventure"
(1010, 'Cryptborne: Sunken Halls'),                     -- DLC
(1014, 'Cryptborne'),
(1018, 'Shardfall Depths'),
(1022, 'Gravelight Descent'),
(1026, 'Runebreaker Pit'),
(1030, 'Shardfall Depths: Molten Floors'),              -- DLC
(1034, 'Vaultdiver'),
(1038, 'Hexcrawl Brigade'),
(1042, 'Ironmaw Catacombs'),
(1046, 'Bonefire Gauntlet'),
(1050, 'Vaultdiver: The Last Lock'),                    -- DLC
(1054, 'Sigil & Sabre'),
(1058, 'Deepwarren'),
(1062, 'Grimlantern Run'),
(1066, 'Spireward'),
(1070, 'Hexcrawl Brigade: Curse Pack'),                 -- DLC
(1074, 'Skarn of the Undervault'),
(1078, 'Ashpit Rogues'),
(1082, 'Cinderdelve'),
(1086, 'Wyrmhollow'),
(1090, 'Cinderdelve: Ember Relics'),                    -- DLC
(1094, 'Thrice-Slain'),
(1098, 'Splintercrown'),
(1102, 'Labyrinth of Okkar'),
(1106, 'Dreadmaze Exiles'),
(1110, 'Wyrmhollow: Brood Mother'),                     -- DLC
(1114, 'Tombfang'),
(1118, 'Ravelstone Keep'),
-- City building: "simulation building management city exploration"
(1007, 'Brickharbor'),
(1011, 'Lanternport Builders'),
(1015, 'Millbrook Charter'),
(1019, 'Quarrytown Ledger'),
(1023, 'Saltmarsh Settlement Co.'),
(1027, 'Copperfield Council'),
(1031, 'Riverbend Foundry'),
(1035, 'Hearthstead'),
(1039, 'Tidewater Planning Office'),
(1043, 'Canal & Crane'),
(1047, 'Mosshaven Works'),
(1051, 'Greywharf Municipal'),
(1055, 'Highmoor Townworks'),
(1059, 'Elmsford Engineers'),
(1063, 'Sunvale Zoning'),
(1067, 'Stonecairn Commons'),
(1071, 'Orchardline'),
(1075, 'Port Vessaly'),
(1079, 'Kilnworth Outpost'),
(1083, 'Fallowmere Frontier'),
(1087, 'Bellhaven Market'),
(1091, 'Driftwood Borough'),
(1095, 'Cobblewick'),
(1099, 'Meridian Quay'),
(1103, 'Ploughgate Estates'),
(1107, 'Windmill Republic'),
(1111, 'Glasswater Metro'),
(1115, 'Northerly Hamlets'),
(1119, 'Terrace & Tram');

UPDATE applications AS game
SET name = n.new_name
FROM new_application_names AS n
WHERE game.appid = n.appid
  AND game.name IN ('Synthetic Catalog Item ' || (n.appid - 1000),
                    'Synthetic ' || n.new_name);

UPDATE developers AS developer
SET name = n.new_name
FROM (VALUES
    (1,  'Quillfeather Studios'),
    (2,  'Bramblegate Games'),
    (3,  'Tinmoth Interactive'),
    (4,  'Saltglass Works'),
    (5,  'Velvet Anvil Studio'),
    (6,  'Hollowreed Games'),
    (7,  'Copperkite Interactive'),
    (8,  'Mistral Pine Studios'),
    (9,  'Gloamwick Studios'),
    (10, 'Ninefold Forge'),
    (11, 'Driftmark Interactive'),
    (12, 'Pebbleworks Collective')
) AS n(id, new_name)
WHERE developer.id = n.id
  AND developer.name = 'Synthetic Developer ' || n.id;

UPDATE publishers AS publisher
SET name = n.new_name
FROM (VALUES
    (1, 'Harborlight Publishing'),
    (2, 'Kestrel & Vine'),
    (3, 'Ostrel Media'),
    (4, 'Fernwhistle Digital'),
    (5, 'Bluequarry Entertainment'),
    (6, 'Amberline Publishing')
) AS n(id, new_name)
WHERE publisher.id = n.id
  AND publisher.name = 'Synthetic Publisher ' || n.id;

-- -------------------------------------------------------------- reviews ---
-- Each review = one sentence about the game + one verdict, taken from the
-- pool that matches the game's description and the review's voted_up value.
-- The k-th review in a pool gets opener k mod n and a verdict offset by
-- k / n, so no two reviews in a pool get the same pair.
CREATE TEMP TABLE review_pools (
    kind text NOT NULL,
    voted_up boolean NOT NULL,
    openers text[] NOT NULL,
    verdicts text[] NOT NULL,
    PRIMARY KEY (kind, voted_up)
) ON COMMIT DROP;

INSERT INTO review_pools (kind, voted_up, openers, verdicts) VALUES
('roguelike', true, ARRAY[
    'Every run feels different, and the combat is tight enough that dying never feels cheap.',
    'The dungeon layouts keep surprising me even after dozens of attempts.',
    'Combat has a great rhythm once you learn to dodge and counter instead of button-mashing.',
    'I keep telling myself "one more run" and then it''s 2 a.m.',
    'The build variety is excellent; no two clears have played the same way.',
    'Controls are snappy and every hit lands with real weight.',
    'Starting out is brutal, but the slow progression makes each new floor feel earned.',
    'Bosses have clear patterns that are fun to learn and satisfying to beat.',
    'The art direction makes even the tenth trip through the same area look good.',
    'Short runs make it perfect for a quick session after work.',
    'Upgrades carry over just enough that a bad run still feels useful.',
    'The difficulty curve is steep but fair, and the game respects your time.'
], ARRAY[
    'Easy recommendation for anyone who likes action roguelikes.',
    'Worth every cent.',
    'Already past 40 hours and still finding new things.',
    'Highly recommended.',
    'This one is staying installed.',
    'Can''t wait to see what the next update adds.',
    'One of the better roguelikes I''ve played in years.',
    'Grab it, especially on sale.',
    'Plays best with a controller.',
    'My go-to game this year.',
    'A real gem of the genre.'
]),
('roguelike', false, ARRAY[
    'Runs start to feel the same after a few hours because the room pool is tiny.',
    'The combat feels floaty and enemies hit far harder than their wind-ups suggest.',
    'Too much of the progression is locked behind a slow grind.',
    'Random item drops can ruin a run before the first boss through no fault of your own.',
    'Frame rate drops in the busier fights make dodging a gamble.',
    'The difficulty spikes feel unfair rather than challenging.'
], ARRAY[
    'Can''t recommend it in its current state.',
    'Wait for a few patches.',
    'Refunded after two hours.',
    'There are better roguelikes for the price.',
    'Maybe it gets better later, but I ran out of patience.',
    'Not for me.'
]),
('strategy', true, ARRAY[
    'The turn-based combat rewards careful planning instead of just bringing the bigger army.',
    'Managing the empire''s economy alongside the wars is deeply satisfying.',
    'Every faction plays differently, which gives the campaign a lot of replay value.',
    'The AI actually adapts to your tactics and punishes sloppy moves.',
    'I love how a single bad turn can ripple through the whole campaign.',
    'Diplomacy is more than an afterthought here; alliances really matter.',
    'The tutorial eases you into systems that look intimidating at first.',
    'Late-game turns still resolve quickly, even on large maps.',
    'Planning a three-front campaign and watching it come together is a great feeling.',
    'The map is readable at a glance, which matters a lot in a game this deep.',
    'Tactical battles are short, sharp and full of meaningful choices.',
    'It scratches the same itch as the classics while adding its own ideas.'
], ARRAY[
    'Lost a whole weekend to it.',
    'A must for turn-based strategy fans.',
    'Highly recommended.',
    'Already planning my next campaign.',
    'Hard to believe this is free.',
    'One of the best strategy games in my library.',
    'Recommended for anyone who enjoys thinking several turns ahead.',
    'Easy thumbs up.',
    'Nothing to lose by trying it.',
    'Looking forward to more factions.',
    'Can''t put it down.'
]),
('strategy', false, ARRAY[
    'The AI cheats openly on higher difficulties instead of playing smarter.',
    'Turns drag on forever once the map fills up.',
    'The interface buries important information under layers of menus.',
    'Balance is off; one strategy wins almost every match.',
    'The tutorial explains almost nothing, so the first campaign is pure guesswork.',
    'The late game turns into a slog of micromanagement.'
], ARRAY[
    'Uninstalled.',
    'Not recommended until it gets a balance pass.',
    'Free or not, my time is worth more.',
    'Disappointing after such a promising start.',
    'Hard to recommend.',
    'Stick with the classics.'
]),
('horror', true, ARRAY[
    'The sound design alone had me checking over my shoulder.',
    'It builds dread slowly instead of relying on cheap jump scares.',
    'Scavenging for supplies in the dark makes every room tense.',
    'The mystery kept me hooked right up to the final reveal.',
    'Exploring with only a weak flashlight is terrifying in the best way.',
    'Resource management is tight, so every encounter feels dangerous.',
    'The atmosphere is thick enough to cut with a knife.',
    'I played it with headphones at night and regretted it, in a good way.',
    'The environmental storytelling rewards looking in every corner.',
    'Few games have made me this nervous to open a door.',
    'Survival mechanics add pressure without becoming a chore.',
    'The pacing is excellent, with quiet stretches that make the scares land harder.'
], ARRAY[
    'A must-play for horror fans.',
    'Highly recommended, lights off.',
    'Still thinking about the ending.',
    'Absolutely worth it.',
    'Recommended, but not before bed.',
    'One of the scariest games I''ve played in years.',
    'Easy recommendation.',
    'Can''t wait for whatever the developers make next.',
    'Bring a friend to hold your hand.',
    'Great value for the scares it delivers.',
    'Hoping for a sequel.'
]),
('horror', false, ARRAY[
    'It leans on jump scares so often that they stop working after the first hour.',
    'The darkness is so extreme that you can barely see where you''re going.',
    'Enemies are more annoying than frightening.',
    'The mystery sets up a lot and pays off very little.',
    'Backtracking through the same corridors kills the tension.',
    'Save points are so far apart that dying means replaying long stretches.'
], ARRAY[
    'Not scary, just frustrating.',
    'Wouldn''t recommend.',
    'Gave up halfway.',
    'Wait for a deep discount.',
    'Disappointing.',
    'There are scarier games for the money.'
]),
('simulation', true, ARRAY[
    'Watching a tiny settlement grow into a busy city never gets old.',
    'Road planning and zoning are deep without being overwhelming.',
    'The production chains are satisfying to optimise.',
    'Exploring the map for new building sites adds a nice sense of discovery.',
    'It''s the kind of relaxing management game you can play for hours.',
    'Every district I build ends up with its own character.',
    'The budget system makes you think twice before every big project.',
    'Citizens react to your choices in ways that are easy to follow.',
    'Building the perfect transport network is weirdly addictive.',
    'Small details, like workers walking to the quarry, make the city feel alive.',
    'There''s always one more thing to improve in the city.',
    'It handles large cities without slowing to a crawl.'
], ARRAY[
    'Perfect for winding down in the evening.',
    'Highly recommended for city-builder fans.',
    'Sunk far too many hours into it already.',
    'Easy recommendation.',
    'Worth every penny.',
    'My favourite builder in a long time.',
    'Looking forward to more building types.',
    'Recommended.',
    'Great value.',
    'A calm, satisfying game.',
    'Will be playing this for months.'
]),
('simulation', false, ARRAY[
    'Traffic pathing breaks down as soon as the city gets big.',
    'The economy is so tight that one mistake bankrupts the whole city.',
    'There''s not much to do once the main buildings are unlocked.',
    'Performance tanks in the late game.',
    'The menus make simple tasks like placing roads frustrating.',
    'Exploration is shallow; the map has little worth finding.'
], ARRAY[
    'Can''t recommend it yet.',
    'Needs a lot more polish.',
    'Refunded.',
    'Back to my old favourite.',
    'Not worth the price right now.',
    'Disappointed.'
]),
('western', true, ARRAY[
    'The open world is huge and full of small stories worth stopping for.',
    'Riding across the frontier at sunset never gets old.',
    'The main story is slow to start but becomes genuinely moving.',
    'Exploration is rewarded everywhere, from hunting camps to hidden cabins.'
], ARRAY[
    'One of the best westerns in any medium.',
    'Highly recommended.',
    'Took my time and loved every hour.',
    'A masterpiece.'
]),
('western', false, ARRAY[
    'The pacing is painfully slow and the controls feel heavy for an action game.'
], ARRAY[
    'Beautiful, but not for me.'
]);

WITH classified AS (
    SELECT review.recommendationid, review.voted_up,
           CASE WHEN game.description LIKE '%roguelike%'  THEN 'roguelike'
                WHEN game.description LIKE '%horror%'     THEN 'horror'
                WHEN game.description LIKE '%strategy%'   THEN 'strategy'
                WHEN game.description LIKE '%simulation%' THEN 'simulation'
                WHEN game.description LIKE '%western%'    THEN 'western'
           END AS kind
    FROM reviews AS review
    JOIN applications AS game ON review.appid = game.appid
    WHERE review.review_text LIKE 'Synthetic review %'
),
numbered AS (
    SELECT classified.*,
           ROW_NUMBER() OVER (PARTITION BY kind, voted_up
                              ORDER BY recommendationid) - 1 AS k
    FROM classified
)
UPDATE reviews AS review
SET review_text =
        pool.openers[1 + n.k % cardinality(pool.openers)] || ' ' ||
        pool.verdicts[1 + (n.k / cardinality(pool.openers)
                           + n.k % cardinality(pool.openers))
                          % cardinality(pool.verdicts)]
FROM numbered AS n
JOIN review_pools AS pool ON pool.kind = n.kind AND pool.voted_up = n.voted_up
WHERE review.recommendationid = n.recommendationid;

COMMIT;
