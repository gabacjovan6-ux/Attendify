# Attendify Flutter client

Open the [Windows setup and build guide](../docs/windows.md) from the project root. See the [first run guide](../README.md) for usage.

The entry point is `lib/main.dart`. The workspace and its panels live in `workspace.dart`, `registry.dart`, `attendance.dart` and `insights.dart`. Business rules are in `domain.dart`. `repository.dart` applies every change to a local snapshot; `launch.dart` runs the terms notice, the local account sign-in, the optional camera step and then opens that snapshot. The storage adapters select native encrypted SQLite on Android or browser IndexedDB (with a localStorage fallback) on web. See `vault.dart` for encryption and `exports.dart` for report formats.

This build is local-only: the sign-in is checked on the device and there is no cloud sync, Google sign-in, Google Drive copy or absence-email setup. The class starts from sample data and can be edited and backed up on the device. Keep the lockfile and the bundled font and icon notices together with the source.
