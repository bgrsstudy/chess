# Chess Academy mobile rollout

Release the API before distributing the Flutter client. The app reads /api/club and submits authenticated commands to the same route. The feature uses the existing Journal, Seat, users and game room schema. Check the database against docs/arena.sql in staging and back it up first. Do not rerun the full schema script on an existing database.

## Economy

- Players earn the existing 200 daily coins and arena prizes. They may exchange ten coins for one gem in fixed packs. Each confirmed exchange uses a fresh request ID. The server checks funds and records the debit atomically.
- Pro, Master and Supreme chests are one-time permanent collections costing 100, 200 and 520 gems. Tap a chest to inspect the exact contents. Cosmetic choices are stored per player on each device. They never modify game rules or balances.
- A qualifying arena win has ten or more half-moves. Every third qualifying win earns a level and five gems. Only server-settled games count. The pass is free and has no expiry.
- A player can send one friend ten of their own coins daily, resetting at midnight UTC. Exchanges are one-way. There are no cash purchases, advertisements, subscriptions or cash withdrawals.

## Release checks

Use two staging accounts to verify friend code sharing, acceptance, challenge joining and clearing, inbox refresh, gift balances and daily limits. Verify a 10-minute arena match, timeout, rematch, replay and the third qualifying win. Verify balances after reopening the app and with intermittent connectivity. Check PostgreSQL transaction and concurrency behavior on staging. Confirm real devices display the selected board, pieces and clocks at large font sizes.

The project uses a debug signature if android/key.properties is absent. Configure a private upload key, confirm the production application ID and API_BASE_URL, and build the store bundle in a secure release environment. Keep signing secrets out of Git. Review the backend security rollout checklist and run closed testing before distribution.
