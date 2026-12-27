using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

#pragma warning disable CA1814 // Prefer jagged arrays over multidimensional

namespace Chess.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class Arena : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_image_compressed bytea;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_key character varying(64);");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS best_win_streak integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS coins integer NOT NULL DEFAULT 1500;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS computer_games_played integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS computer_games_won integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS current_win_streak integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS games_played integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS games_won integer NOT NULL DEFAULT 0;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS gems integer NOT NULL DEFAULT 10;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS last_reward_day date;");

            migrationBuilder.Sql("ALTER TABLE users ADD COLUMN IF NOT EXISTS stars integer NOT NULL DEFAULT 1;");

            migrationBuilder.AddColumn<long>(
                name: "BlackMs",
                table: "game_rooms",
                type: "bigint",
                nullable: false,
                defaultValue: 0L);

            migrationBuilder.AddColumn<int>(
                name: "FastMoves",
                table: "game_rooms",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<int>(
                name: "Minutes",
                table: "game_rooms",
                type: "integer",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<int>(
                name: "Stake",
                table: "game_rooms",
                type: "integer",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "Tick",
                table: "game_rooms",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.AddColumn<long>(
                name: "WhiteMs",
                table: "game_rooms",
                type: "bigint",
                nullable: false,
                defaultValue: 0L);

            migrationBuilder.Sql("ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS current_turn character varying(1) NOT NULL DEFAULT '';");

            migrationBuilder.Sql("ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS game_status character varying(32) NOT NULL DEFAULT '';");

            migrationBuilder.Sql("ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS move_history text NOT NULL DEFAULT '';");

            migrationBuilder.Sql("ALTER TABLE game_rooms ADD COLUMN IF NOT EXISTS version integer NOT NULL DEFAULT 0;");

            migrationBuilder.CreateTable(
                name: "Category",
                columns: table => new
                {
                    Stake = table.Column<int>(type: "integer", nullable: false),
                    Prize = table.Column<int>(type: "integer", nullable: false),
                    Enabled = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Category", x => x.Stake);
                });

            migrationBuilder.CreateTable(
                name: "Journal",
                columns: table => new
                {
                    Key = table.Column<string>(type: "text", nullable: false),
                    Player = table.Column<Guid>(type: "uuid", nullable: false),
                    Delta = table.Column<int>(type: "integer", nullable: false),
                    Detail = table.Column<string>(type: "text", nullable: false),
                    At = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Journal", x => x.Key);
                });

            migrationBuilder.CreateTable(
                name: "Seat",
                columns: table => new
                {
                    Player = table.Column<Guid>(type: "uuid", nullable: false),
                    Ticket = table.Column<Guid>(type: "uuid", nullable: false),
                    Connection = table.Column<string>(type: "text", nullable: false),
                    Room = table.Column<string>(type: "text", nullable: true),
                    Ready = table.Column<bool>(type: "boolean", nullable: false),
                    Stake = table.Column<int>(type: "integer", nullable: false),
                    Prize = table.Column<int>(type: "integer", nullable: false),
                    Minutes = table.Column<int>(type: "integer", nullable: false),
                    Ping = table.Column<int>(type: "integer", nullable: false),
                    Rating = table.Column<int>(type: "integer", nullable: false),
                    Joined = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    Seen = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    Offline = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_Seat", x => x.Player);
                });

            migrationBuilder.InsertData(
                table: "Category",
                columns: new[] { "Stake", "Enabled", "Prize" },
                values: new object[,]
                {
                    { 0, true, 0 },
                    { 100, true, 200 },
                    { 200, true, 400 },
                    { 500, true, 1000 },
                    { 1000, true, 2000 },
                    { 5000, true, 10000 }
                });

            migrationBuilder.AddCheckConstraint(
                name: "coins_positive",
                table: "users",
                sql: "coins >= 0");

            migrationBuilder.CreateIndex(
                name: "IX_Journal_Player_At",
                table: "Journal",
                columns: new[] { "Player", "At" });

            migrationBuilder.CreateIndex(
                name: "IX_Seat_Room",
                table: "Seat",
                column: "Room");
            migrationBuilder.Sql("""
                CREATE FUNCTION protect_arena_journal() RETURNS trigger LANGUAGE plpgsql AS $$
                BEGIN RAISE EXCEPTION 'Append only journal'; END; $$;
                CREATE TRIGGER journal_guard BEFORE UPDATE OR DELETE OR TRUNCATE ON "Journal"
                    FOR EACH STATEMENT EXECUTE FUNCTION protect_arena_journal();
                ALTER TABLE "Seat" ENABLE ROW LEVEL SECURITY;
                ALTER TABLE "Category" ENABLE ROW LEVEL SECURITY;
                ALTER TABLE "Journal" ENABLE ROW LEVEL SECURITY;
                """);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "Category");

            migrationBuilder.DropTable(
                name: "Journal");
            migrationBuilder.Sql("DROP FUNCTION protect_arena_journal();");

            migrationBuilder.DropTable(
                name: "Seat");

            migrationBuilder.DropCheckConstraint(
                name: "coins_positive",
                table: "users");

        }
    }
}
