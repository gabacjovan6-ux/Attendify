# attendify. 0.4.0

[Web app](https://attendify-eight-roan.vercel.app/) · [Android APK](https://github.com/gabacjovan6-ux/Attendify/releases/download/v0.4.0/Attendify.apk) · [Downloads at SHA-256](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.4.0)

Local-only na ang Attendify. Nasa device lang ang records: private encrypted storage sa Android at IndexedDB (may localStorage fallback) sa browser. May lokal na sign-in gamit ang registered class account, pero walang cloud database, Google sign-in, Google Drive copy o absence-email. Puwedeng mag-scan ng QR, mag-manage ng roster at subjects, magwasto ng attendance na may audit trail, at mag-download ng reports.

## Paano gamitin

1. Buksan ang [web app](https://attendify-eight-roan.vercel.app/) o i-install ang APK mula sa [GitHub Releases](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.4.0). Release mode ang APK at local Android SDK test certificate ang gamit para sa internal installation.
2. Basahin ang privacy notice, tapos mag-sign in gamit ang registered class account (`jovangabac2026`; hiwalay na ibinigay ang password). Sinusuri lang sa device ang account—walang cloud login. Sa unang Android launch, pipiliin kung papayagan ang camera; pwede ring gamitin ang manual roster.
3. I-edit ang class, students, subjects at sessions sa app. Lahat ng changes ay sine-save agad sa device. Gamitin ang **Settings → Encrypted backup** para sa portable copy; **Restore backup** para ibalik ito.

## Minimal na data ng estudyante

Limang field lang ang ini-record: **name**, **student ID / number**, **program**, **year level** at **section**. Walang email address o ibang contact detail. Parehong limang column ang CSV template, import, export at reports.

## Late at attendance

Sa **New session**, piliin ang subject, oras at duration. Naka-on ang **Mark late arrivals** na may 15 minutong allowance. Pindutin ang **Late from** para magtakda ng eksaktong oras sa Pilipinas. Halimbawa, sa 8:00–9:00 AM na session na may 8:15 AM cutoff, ang 8:14 AM ay Present at ang 8:15 AM ay Late. Kasama sa attendance rate ang Late. Hiwalay ang bilang sa reports. Awtomatikong nagsasara ang bagong bukas na session; ang scheduled session ay kailangang simulan.

## Student QR ID

Nasa ilalim ng pangalan ang program, year level at section. Halimbawa, ang BSCS, 2nd Year at Section A ay **BSCS 2A**. Pareho ang format sa preview, PNG, JPG, batch ZIP, CR80 at A4 PDF. Fictional ang record sa [sample PDF](deliverables/Attendify-QR-ID.pdf).

<img src="deliverables/Attendify-QR-ID.png" alt="Sample student ID with BSCS 2A below the name" width="270">

## Oras at data

Philippine time (Asia/Manila, UTC+8) ang attendance day, dashboard at reports.

| Lugar | Gamit |
| --- | --- |
| Android | Encrypted SQLite sa app-private storage para sa class, students, subjects, attendance at audit history. |
| Web | IndexedDB sa browser para sa parehong records; localStorage bilang fallback. |
| Backup | Encrypted `.atb` file na idina-download ng administrator; password ang nagprotekta rito. |

Kapag tinanggal ang app data o browser storage, mawawala ang records maliban na lang kung may backup. Huwag i-commit ang totoong student records.

## Pag-update ng web app

Nakakonekta ang `main` sa [Vercel project](https://vercel.com/saneo2/attendify). Pagkatapos mag-edit ng Dart, i-build ang web, patakbuhin ang `tools/stage-web.ps1`, isama ang updated na `site/` sa commit, at i-push sa `main`. Tingnan ang [live version](https://attendify-eight-roan.vercel.app/version.json) pagkatapos ng deployment. Pareho ang production URL sa bawat update.

## Para sa developers

- [Vercel deployment at Android signing](docs/deployment.md) · [Windows at VS Code](docs/windows.md) · [Verification](docs/validation.md)
- [Flutter source](app/lib/) · [Tests](app/test/)
- Ang `site/` ay compiled web build. Nasa [Start Attendify.cmd](Start%20Attendify.cmd) ang local launcher para sa Windows. Tinanggal na ang lumang `supabase/` at `app/assets/drive/` folders sa local-only setup na ito.
