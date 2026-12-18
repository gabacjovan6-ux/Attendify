# Attendify Flutter client

Open the [Windows setup and build guide](../docs/windows.md) from the project root. See the [first run guide](../README.md) for initial workspace setup and [cloud setup](../docs/cloud.md) for shared attendance.

The entry point is `lib/main.dart`. The workspace and its panels live in `workspace.dart`, `registry.dart`, `attendance.dart` and `insights.dart`. Business rules are in `domain.dart`. The sync queue and Supabase RPC adapter live in `repository.dart`. The storage adapters select native SQLite or browser storage. See `vault.dart` for encryption and `exports.dart` for report formats.

The normal entry point requires a verified Supabase connection and an assigned admin. See `connection.dart` and `project.dart` for setup, `launch.dart` for PKCE, and `drive.dart` for per-class Drive configuration. Offline fictional data is only used by test fixtures. Only a project URL and a publishable key belong in build-time configuration. Keep the lockfile and the bundled font and icon notices together with the source.
