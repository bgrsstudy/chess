BEGIN;
ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_key varchar(64),
    ADD COLUMN IF NOT EXISTS avatar_image_compressed bytea,
    ADD COLUMN IF NOT EXISTS last_reward_day date;
CREATE TABLE IF NOT EXISTS game_rooms (
    id uuid PRIMARY KEY, code varchar(32) UNIQUE NOT NULL, mode varchar(32) NOT NULL,
    white_player_id uuid, black_player_id uuid, current_turn varchar(1) NOT NULL,
    current_fen varchar(200) NOT NULL, game_status varchar(32) NOT NULL,
    move_history text NOT NULL, version integer NOT NULL,
    created_at_utc timestamptz NOT NULL, updated_at_utc timestamptz NOT NULL
);
CREATE INDEX IF NOT EXISTS ix_games_white_recent ON game_rooms (white_player_id, updated_at_utc DESC);
CREATE INDEX IF NOT EXISTS ix_games_black_recent ON game_rooms (black_player_id, updated_at_utc DESC);
COMMIT;
