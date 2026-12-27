# Online play

For an existing PostgreSQL installation with the users table, back up the database and apply [online-play.sql](online-play.sql) before deploying the API. This script adds the avatar and daily reward fields and creates the game table if absent. Verify existing game tables match the EF mapping.

Set ConnectionStrings__DefaultConnection and Jwt__SigningKey on the API host and add the web origin to Cors__AllowedOrigins__0. Use HTTPS and enable WebSockets. Run a single API instance for now because the matchmaking queue and SignalR connections are process-local. Restarting the API clears waiting players. Joined games are stored in PostgreSQL.

Build both clients against the same API origin without a trailing slash. Set VITE_API_BASE_URL before npm run build in frontend/chess-web. In mobile/chess_app run flutter build apk --release --dart-define=API_BASE_URL=https://your-api.example. Configure production signing before publishing the Android build.

Sign in with distinct accounts. In a browser choose New Room and share the code. On mobile choose Play Friend and enter the code. For automatic pairing use Human vs Random on web and Quick Chess on mobile. Rejoin an existing game with its code after restarting the app.

## Cross-client tests

With Node, Flutter and .NET installed, restore dependencies in each client using npm ci and flutter pub get. From the repository root in PowerShell run:

    $env:CHESS_CLIENT_TEST = '1'
    dotnet test Chess.slnx -c Release

The optional test uses an ephemeral loopback server and EF in-memory database. It runs the JavaScript SignalR client and a Flutter test peer. It does not exercise the deployed database, browser rendering or physical phone networking.

## Release checks

Set Jwt__SigningKey to a private random secret containing at least 32 bytes. Production startup fails without it. Confirm the database connection and the health endpoint before sending users to the new build. Apply the SQL update first, then deploy the API before either client.

For Android, configure mobile/chess_app/android/key.properties locally with storeFile, storePassword, keyAlias and keyPassword. The keystore path is absolute or relative to the android directory. Keep credentials and keys outside version control. A local APK uses debug signing when no upload key is available. The release bundle task requires a configured upload key. Run flutter build appbundle --release with the production API_BASE_URL.

Verify a login, avatar change, daily claim, completed AI game and a resumed online game on staging with two accounts. The last 30 games are visible in history. Only finished AI games whose move history can be replayed are saved. Local two-player games remain on the device. Failed offline practice uploads are not queued.
