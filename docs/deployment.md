> **Note:** The current build is local-only. References below to Supabase credentials, Google/password login and scheduled Drive copies describe the previous cloud-enabled build and no longer apply.

# Deploying Attendify 0.4.0

The December 18 internal builds use the same hosted Supabase project. The project URL and publishable key are embedded. Public sign-ups are disabled. The administrator has a confirmed email and an assigned class. Google and password login are enabled. The app checks the Google provider when it opens. Keep the downloaded OAuth JSON outside the workspace and deployment files. Scheduled Drive copies require separate authorization.

The [public release](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.4.0) includes the Android APK, web ZIP, fictional sample cards and checksums. The [SQL template](../deliverables/Attendify-database.sql) is in the repository. The full deployment ZIP is generated locally by the packaging script.

| Local build output | Use |
| --- | --- |
| `Attendify.apk` | Android release-mode build signed with the local SDK debug certificate for internal installation. Compatible with the previous local test signature. |
| `Attendify-web.zip` | Compiled Flutter web release. Serve the contents from an approved HTTPS root or use the Windows launcher locally. |
| `Attendify-database.sql` | Four ordered migrations for an empty Supabase project. Run once. |
| `Attendify-deployment.zip` | Portable source, Android project, tests, migrations, setup scripts, compiled web dashboard and guides. Extract it first and open `Start Attendify.cmd` on Windows. The APK is separate. |
| `SHA256SUMS.txt` | Compare hashes with `Get-FileHash -Algorithm SHA256` in PowerShell. |

## First run and privacy

The app displays the supplied logo with the name **attendify.** and a loading skeleton while class resources load. The first-run notice names **attendify.iq**. A version, workspace identifier, acceptance timestamp and camera setup status are saved locally. A changed notice version or different Supabase project requires fresh acceptance. The app only requests camera permission for scanning. Android manages network access automatically and users select files through the system picker. In a browser, camera permission is requested when scanning.

The agreement records a local device choice. It does not establish consent from each student or replace an operator’s privacy assessment. Before using personal information, provide a reachable contact, specify retention and deletion procedures, review access and the applicable policies, and update the notice version in `app/lib/launch.dart`. Printed and downloaded cards expose names, IDs and email addresses. A QR scan alone does not prove the identity of the person holding the card.

## Internal builds

In PowerShell from the project root, use the [Windows guide](windows.md) to install dependencies. The Android SDK debug certificate must already exist on this PC. If necessary, run `build-apk` once to initialize it. No production credentials are needed for the commands below.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 build-all -Internal -Cloud
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\package-local.ps1 -Cloud
```

The commands use the public project settings at `%LOCALAPPDATA%\Attendify\cloud.json`. On another PC use `tools\attendify.ps1 setup` first or omit `-Cloud` from both commands to produce configurable clients. The supplied VS Code launch profiles use this same local JSON file.

Keep signing credentials, database passwords, CLI logins and private OAuth JSON outside source control and build folders. Maintain a secure backup accessible to the project owner.

The packaging script checks the version, Android signature, web assets and database templates and excludes private configuration. After any schema change, refresh the bundled SQL in `app/assets/drive/` from the ordered migrations and admin template before building. Use the [verification guide](validation.md) to check the result.

## Web deployment on Vercel

The [production site](https://attendify-eight-roan.vercel.app/) runs on Vercel Hobby. This repository ships the compiled Flutter release under `site/`. Vercel serves only that directory, with the response headers in [vercel.json](../vercel.json). Do not put secrets in Flutter build settings. Only the project URL and publishable key are required.

1. Configure the public project values on your build machine using `tools\attendify.ps1 setup`. Use a separate Supabase project for a fork. Never run the provisioning queries on an existing deployment.
2. From the repository root in PowerShell, rebuild and stage the web client.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\attendify.ps1 build-web -Cloud
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\tools\stage-web.ps1
```

3. Check the changes, commit the updated `site/` with the source and push to `main`. The [Vercel project](https://vercel.com/saneo2/attendify) is linked to [gabacjovan6-ux/Attendify](https://github.com/gabacjovan6-ux/Attendify) through the [GitHub integration](https://vercel.com/docs/deployments/git/vercel-for-github). Vercel deploys pushes to the production branch. Editing Dart alone leaves the published build unchanged.
4. For manual deployment, log into the [Vercel CLI](https://vercel.com/docs/cli/deploy) and run `vercel deploy . --project attendify --prod --scope saneo2` from the repository root as the owner. To import a fork, select the repository root, framework **Other**, output directory **site** and no custom install or build command.
5. Confirm the production URL loads over HTTPS. Check `/version.json`, sign-in, camera permissions and downloads. Compare the Git commit in Vercel with the latest commit on `main`. Always share the [stable production URL](https://attendify-eight-roan.vercel.app/) for Google sign-in. Temporary deployment addresses are outside the Supabase redirect list.

## Login and Drive after a domain change

- **Supabase** — Use the exact HTTPS production root with a trailing slash as Site URL. Allow that URL and the corresponding `/confirmed.html` in [redirect settings](https://supabase.com/docs/guides/auth/redirect-urls). Keep the Android callback and any trusted local launchers in use. Review [config.toml](../supabase/config.toml) when changing hosts. Avoid broad wildcard redirects.
- **Google Auth Platform** — Under the existing Web client, add `https://attendify-eight-roan.vercel.app` to **Authorized JavaScript origins** without a trailing slash. Keep `https://bymspefwslnwbjujrjii.supabase.co/auth/v1/callback` under **Authorized redirect URIs** while using the same project. See [Supabase Google setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google).
- **Google Drive** — The authorized Apps Script reads from Supabase. Moving the web frontend does not require a new Drive folder, trigger or OAuth client. Review the [Drive instructions](cloud.md#google-drive) if the database project or class changes.

## Attendance timer and email notices

Apply only [migration 004](../supabase/migrations/202612180004_attendance.sql) to an existing 0.3.1 project. It registers a once-per-minute job using [Supabase Cron](https://supabase.com/docs/guides/cron/quickstart). On a database without pg_cron, schedule `select attendify.close_due()` with a trusted database owner. Only new timed sessions are affected. See [sender installation](absence-emails.md) to enable optional mail separately.

## Android distribution

The APK in [GitHub Releases](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.4.0) is intended for internal installation. Use an owner-controlled signing key for store distribution. Before switching certificates, sync all pending changes and back up the device. An installation signed with a different key cannot update the existing app in place.
