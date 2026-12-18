# Technology review

> Phase 1 candidate review. The [resolved package versions](../app/pubspec.lock) and [Windows guide](windows.md) describe the actual build. It uses sqflite with encrypted payloads, file_picker and foreground sync retries.

**Reviewed December 17, 2026.** The proposed Windows baseline is [Flutter 3.50.3 stable and its bundled Dart 3.14.3](https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json), released December 10. Keep the SDK pair together. Choose Material 3, Android as the offline client, Flutter Web as an online dashboard, and Supabase Auth with PostgreSQL as the shared service.

The installed command search found VS Code, Chrome and Edge. Flutter, Dart and Git were unavailable on this terminal's PATH. A program installed outside the command path may still be on the computer. No tools or system settings were changed for this review.

## Candidate pins

The following exact versions are **candidates for the dependency solver**. The review compared pub.dev publication dates, package metadata, SDK constraints, platform tags and declared licenses. The listed Dart lower bounds fit 3.14.3 and published Flutter minimums fit 3.50.3. No package set has been resolved, compiled or device-tested yet. Recent publication is a maintenance signal, not a guarantee of ongoing support. Check issue activity, release notes, security advisories and native dependencies again before locking.

| Package | Version | Published | Dart minimum | License | Role and limitation |
| --- | --- | --- | --- | --- | --- |
| [supabase_flutter](https://pub.dev/packages/supabase_flutter/versions/2.18.5) | 2.18.5 | Dec 2026 | 3.9 | MIT | Auth and API. Configure Android session storage explicitly and review browser persistence. |
| [drift](https://pub.dev/packages/drift/versions/2.36.0) | 2.36.0 | Dec 2026 | 3.10 | MIT | Typed SQLite tables, queries, transactions and migrations. Encryption requires separate work. |
| [drift_flutter](https://pub.dev/packages/drift_flutter/versions/0.3.1) | 0.3.1 | Jul 2026 | 3.10 | MIT | Native database startup. Keep mobile storage behind the Android repository. |
| [mobile_scanner](https://pub.dev/packages/mobile_scanner/versions/7.5.1) | 7.5.1 | Dec 2026 | 3.7 | BSD-3 | Use bundled Android ML Kit for first-use offline scans. It increases app size. Test native SDK terms and permissions. |
| [pretty_qr_code](https://pub.dev/packages/pretty_qr_code/versions/3.6.0) | 3.6.0 | Jan 2026 | 2.17 | MIT | Render standard square codes. Keep contrast and a clear quiet zone. Check maintenance before locking. |
| [flutter_svg](https://pub.dev/packages/flutter_svg/versions/2.6.0) | 2.6.0 | Dec 2026 | 3.12 | MIT | Bundle Lucide SVGs. Flutter minimum 3.44. Test the SVG subset used by brand illustrations. |
| [flutter_secure_storage](https://pub.dev/packages/flutter_secure_storage/versions/11.2.0) | 11.2.0 | Sep 2026 | 3.8 | BSD-3 | Protect device secrets. Android minimum API 23 for this plugin. Web storage has a different threat model. |
| [connectivity_plus](https://pub.dev/packages/connectivity_plus/versions/7.3.2) | 7.3.2 | Oct 2026 | 3.2 | BSD-3 | Network change hints. Use timeouts on real requests. Follow its stricter documented SDK and Gradle requirements. |
| [uuid](https://pub.dev/packages/uuid/versions/4.7.0) | 4.7.0 | Dec 2026 | 3.0 | MIT | Stable event identifiers generated once before enqueueing. |
| [crypto](https://pub.dev/packages/crypto/versions/3.0.8) | 3.0.8 | Oct 2026 | 3.4 | BSD-3 | SHA-256 verifier lookup. Server-only issuer keys stay outside the client. |
| [csv](https://pub.dev/packages/csv/versions/8.1.0) | 8.1.0 | Dec 2026 | 3.10.1 | MIT | Spreadsheet imports and text exports. Add cell validation and spreadsheet formula protection. |
| [excel_community](https://pub.dev/packages/excel_community/versions/2.6.2) | 2.6.2 | Oct 2026 | 3.6 | MIT | XLSX output with filters. Verify all five sheets in Excel and LibreOffice. Avoid relying on formula evaluation. |
| [pdf](https://pub.dev/packages/pdf/versions/3.13.1) | 3.13.1 | Sep 2026 | 3.12 | Apache-2.0 | Multipage reports and card sheets. Embed licensed fonts and test long names. |
| [image](https://pub.dev/packages/image/versions/4.13.1) | 4.13.1 | Nov 2026 | 3.0 | MIT | PNG and JPG encoding. Bound memory by processing bulk cards in batches. |
| [file_selector](https://pub.dev/packages/file_selector/versions/1.1.0) | 1.1.0 | Nov 2025 | 3.9 | BSD-3 | User-selected imports. Check platform-specific save support separately. |
| [path_provider](https://pub.dev/packages/path_provider/versions/2.1.6) | 2.1.6 | Jun 2026 | 3.10 | BSD-3 | Android private app paths only. Exclude from browser imports. |
| [drift_dev](https://pub.dev/packages/drift_dev/versions/2.36.0) | 2.36.0 | Dec 2026 | 3.10 | MIT | Development-only code generation, matched to Drift. |
| [build_runner](https://pub.dev/packages/build_runner/versions/2.17.2) | 2.17.2 | Dec 2026 | 3.11 | BSD-3 | Development-only generator. Verify analyzer versions in the solver. |

Plan Flutter chart widgets with semantic labels and table equivalents. The first version needs only lines, bars and stacked totals. Use conditional platform adapters for browser downloads and Android's document picker. The save and encryption implementation choices must be tested before using real data. Review native ML Kit licensing separately from the scanner wrapper. A free software package does not cover cloud charges, quotas or platform service terms.

## Checks before accepting the pins

1. Use the [Flutter SDK archive](https://docs.flutter.dev/install/archive) and the [Windows setup guide](https://docs.flutter.dev/install/manual). Keep the SDK outside OneDrive, for example `%USERPROFILE%\develop\flutter`. The Dart SDK is included. Install Git and the Flutter and Dart extensions in VS Code. Follow [Android setup](https://docs.flutter.dev/platform-integration/android/setup) for Android Studio, SDK tools and a test emulator.
2. Verify `flutter --version`, `dart --version`, `git --version`, `flutter doctor -v` and `flutter devices`. Read and accept Android SDK licenses only after reviewing them. Check the highest Android API requirement across all packages. The connectivity plugin lists Java 17, Android Gradle Plugin 8.12.1 or later and Gradle 8.13 or later. Verify the generated template meets supported combinations.
3. Create the Flutter app in its own subdirectory. In the application's `pubspec.yaml`, specify the accepted versions exactly without caret ranges. Put generators under `dev_dependencies`. Introduce related packages in small groups. Keep generated code, platform-specific imports and package licenses under review.
4. From the Flutter app directory, run the commands below in order. They are for the next phase once that directory exists.

```powershell
flutter pub get
flutter pub deps --style=compact
flutter pub outdated
dart run build_runner build
flutter analyze
flutter test
flutter build web
flutter build apk --debug
```

The first command resolves direct and indirect versions. The next two expose conflicts, abandoned libraries and upgrades. The generator creates typed database code. Analysis, tests and both builds are separate checks. If two packages require incompatible versions, select matching stable releases and rerun the checks. Avoid forcing solver overrides. Commit the reviewed application's `pubspec.lock` and record the Flutter SDK version. A clean release build and physical camera test are additional gates.

5. Create a separate Supabase development project for fictional data only. Use [Supabase's Flutter guide](https://supabase.com/docs/guides/getting-started/quickstarts/flutter) and [API key guidance](https://supabase.com/docs/guides/api/api-keys). The client receives only the project URL and publishable key. Build-time variables are visible to a client. Keep privileged keys and signing material server-side. Apply migrations and test RLS before importing any real records.

## Preview assets and redistribution

The design preview uses local assets only. Their registry tarballs were checked against the published SHA-512 integrity values. These JavaScript and web font assets are separate from the future Flutter dependency list.

| Included asset | Purpose and notices |
| --- | --- |
| [lucide-static 0.468.0](https://www.npmjs.com/package/lucide-static/v/0.468.0) | [Bundled notice](preview/vendor/lucide-static/LICENSE). Lucide uses ISC with MIT-derived Feather portions. Selected SVG paths are also inlined in `glyphs.js` for reliable local-file rendering. See [Lucide licensing](https://lucide.dev/license). |
| [Fontsource Variable Inter 5.2.5](https://www.npmjs.com/package/@fontsource-variable/inter/v/5.2.5) | [Bundled SIL Open Font License](preview/vendor/inter/LICENSE). The preview contains the Latin variable web font. Include appropriate script coverage in production. |
| [qrcode-generator 1.4.4](https://www.npmjs.com/package/qrcode-generator/v/1.4.4) | [MIT notice](preview/vendor/qrcode-generator/LICENSE). Generates sample QR vectors only. No production secrets are present. |

For MIT, ISC and BSD packages keep applicable copyright, license and disclaimer text. BSD-3 also restricts use of contributor names for endorsement. Preserve applicable Apache notices and mark modifications. Include the font license, respect reserved names and retain upstream notices in distributed builds.
