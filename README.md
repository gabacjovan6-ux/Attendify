# attendify. 0.3.1

[Web app](https://attendify-eight-roan.vercel.app/) · [Android APK](https://github.com/gabacjovan6-ux/Attendify/releases/download/v0.3.1/Attendify.apk) · [Downloads at SHA-256](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.3.1)

Para sa authorized class administrators ang Attendify. Iisang Supabase project ang gamit ng web at Android. Puwedeng mag-scan ng QR, mag-manage ng roster at subjects, magwasto ng attendance na may audit trail, at mag-download ng reports.

## Paano gamitin

1. Buksan ang [web app](https://attendify-eight-roan.vercel.app/) o i-install ang APK mula sa [GitHub Releases](https://github.com/gabacjovan6-ux/Attendify/releases/tag/v0.3.1). Release mode ang APK at local Android SDK test certificate ang gamit para sa internal installation.
2. Basahin ang privacy notice. Mag-sign in gamit ang **Continue with Google** o ang registered Gmail username at sariling Attendify password. Ang username ay ang bahagi bago ang `@gmail.com`. Puwede rin ang buong registered email. Naka-off ang public registration at kailangan ng active admin assignment.
3. Buksan ang assigned class. Sa Android, i-sync muna habang online bago gumamit ng offline scanning. Sa **Synchronization**, gamitin ang **Synchronize now** at tingnan kung may pending changes. Habang aktibo ang app, susubukan nitong mag-sync kada 30 segundo.

## Student QR ID

Nasa ilalim ng pangalan ang program, year level at section. Halimbawa, ang BSCS, 2nd Year at Section A ay **BSCS 2A**. Pareho ang format sa preview, PNG, JPG, batch ZIP, CR80 at A4 PDF. Fictional ang record sa [sample PDF](deliverables/Attendify-QR-ID.pdf).

<img src="deliverables/Attendify-QR-ID.png" alt="Sample student ID with BSCS 2A below the name" width="270">

## Oras at data

Philippine time (Asia/Manila, UTC+8) ang attendance day, dashboard at reports. Sa Singapore ang Supabase database at UTC ang timestamps para sa sync.

| Lugar | Gamit |
| --- | --- |
| Supabase Postgres | Shared records, QR credentials, attendance at audit history kapag tinanggap na ng server ang changes. |
| Android | Encrypted SQLite cache at pending changes. Buksan muli habang online para mag-sync. |
| Web | Nasa browser session ang login. Mag-sign out sa shared PC. |
| Google Drive | Ang authorized Apps Script ay gumagawa ng private `Attendify-class.json` tuwing 15 minuto. One-way ang kopya. Hindi ini-import ang edits mula sa Drive. |

## Pag-update ng web app

Nakakonekta ang `main` sa [Vercel project](https://vercel.com/saneo2/attendify). Pagkatapos mag-edit ng Dart, patakbuhin ang [web build at staging commands](docs/deployment.md#web-deployment-on-vercel), isama ang updated na `site/` sa commit, at i-push sa `main`. Tingnan ang [live version](https://attendify-eight-roan.vercel.app/version.json) pagkatapos ng deployment. Pareho ang production URL sa bawat update.

## Para sa developers

- [Vercel deployment at Android signing](docs/deployment.md) · [Windows at VS Code](docs/windows.md) · [Verification](docs/validation.md)
- [Setup ng hiwalay na project, Google at Drive](docs/cloud.md) · [Migrations](supabase/migrations/) · [Flutter source](app/lib/)
- Ang `site/` ay compiled web build. Nasa [Start Attendify.cmd](Start%20Attendify.cmd) ang local launcher para sa Windows. Gamitin ang sariling Supabase project para sa development. Huwag i-commit ang private keys, OAuth JSON, Drive copies o totoong student records.
