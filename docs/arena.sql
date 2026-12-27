START TRANSACTION;
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_image_compressed bytea;

ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_key character varying(64);

ALTER TABLE users ADD COLUMN IF NOT EXISTS best_win_streak integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS coins integer NOT NULL DEFAULT 1500;

ALTER TABLE users ADD COLUMN IF NOT EXISTS computer_games_played integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS computer_games_won integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS current_win_streak integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS games_played integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS games_won integer NOT NULL DEFAULT 0;

ALTER TABLE users ADD COLUMN IF NOT EXISTS gems integer NOT NULL DEFAULT 10;

ALTER TABLE users ADD COLUMN IF NOT EXISTS last_reward_day date;

ALTER TABLE users ADD COLUMN IF NOT EXISTS stars integer NOT NULL DEFAULT 1;

ALTER TABLE game_rooms ADD "BlackMs" bigint NOT NULL DEFAULT 0;

ALTER TABLE game_rooms ADD "FastMoves" integer NOT NULL DEFAULT 0;

ALTER TABLE game_rooms ADD "Minutes" integer NOT NULL DEFAULT 0;

ALTER TABLE game_rooms ADD "Stake" integer;

ALTER TABLE game_rooms ADD "Tick" timestamp with time zone;

ALTER TABLE game_rooms ADD "WhiteMs" bigint NOT NULL DEFAULT 0;

ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS current_turn character varying(1) NOT NULL DEFAULT '';

ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS game_status character varying(32) NOT NULL DEFAULT '';

ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS move_history text NOT NULL DEFAULT '';

ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS version integer NOT NULL DEFAULT 0;

CREATE TABLE "Category" (
    "Stake" integer NOT NULL,
    "Prize" integer NOT NULL,
    "Enabled" boolean NOT NULL,
    CONSTRAINT "PK_Category" PRIMARY KEY ("Stake")
);

CREATE TABLE "Journal" (
    "Key" text NOT NULL,
    "Player" uuid NOT NULL,
    "Delta" integer NOT NULL,
    "Detail" text NOT NULL,
    "At" timestamp with time zone NOT NULL,
    CONSTRAINT "PK_Journal" PRIMARY KEY ("Key")
);

CREATE TABLE "Seat" (
    "Player" uuid NOT NULL,
    "Ticket" uuid NOT NULL,
    "Connection" text NOT NULL,
    "Room" text,
    "Ready" boolean NOT NULL,
    "Stake" integer NOT NULL,
    "Prize" integer NOT NULL,
    "Minutes" integer NOT NULL,
    "Ping" integer NOT NULL,
    "Rating" integer NOT NULL,
    "Joined" timestamp with time zone NOT NULL,
    "Seen" timestamp with time zone NOT NULL,
    "Offline" timestamp with time zone,
    CONSTRAINT "PK_Seat" PRIMARY KEY ("Player")
);

INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (0, TRUE, 0);
INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (100, TRUE, 200);
INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (200, TRUE, 400);
INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (500, TRUE, 1000);
INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (1000, TRUE, 2000);
INSERT INTO "Category" ("Stake", "Enabled", "Prize")
VALUES (5000, TRUE, 10000);

ALTER TABLE users ADD CONSTRAINT coins_positive CHECK (coins >= 0);

CREATE INDEX "IX_Journal_Player_At" ON "Journal" ("Player", "At");

CREATE INDEX "IX_Seat_Room" ON "Seat" ("Room");

CREATE FUNCTION protect_arena_journal() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN RAISE EXCEPTION 'Append only journal'; END; $$;
CREATE TRIGGER journal_guard BEFORE UPDATE OR DELETE OR TRUNCATE ON "Journal"
    FOR EACH STATEMENT EXECUTE FUNCTION protect_arena_journal();
ALTER TABLE "Seat" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "Category" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "Journal" ENABLE ROW LEVEL SECURITY;

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261227133122_Arena', '10.0.16');

COMMIT;

START TRANSACTION;
ALTER TABLE "Seat" ADD "Rematch" text;

INSERT INTO "__EFMigrationsHistory" ("MigrationId", "ProductVersion")
VALUES ('20261227133430_Rematch', '10.0.16');

COMMIT;
