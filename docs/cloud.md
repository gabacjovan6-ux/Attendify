> **Historical only:** This describes the previous cloud-enabled build. The current app is local-only (device storage + browser IndexedDB); these setup steps and tools no longer apply.

# I-connect ang Attendify sa bagong Supabase project

[Unang gabay](../README.md) · [Windows](windows.md) · [Mga test](validation.md)

**Nakakonekta na ang kasalukuyang builds.** Na-apply na ang apat na migration at na-provision ang verified admin sa [Attendify project](https://supabase.com/dashboard/project/bymspefwslnwbjujrjii). Naka-enable na ang Google at password login. Naka-off ang public registration. Huwag ulitin ang migration, admin SQL o pag-create ng OAuth client sa project na iyon. Para sa kasalukuyang class, pumunta sa [sync check](#4-patunayan-ang-sync) o sa opsyonal na [Drive setup](#google-drive).

Ang steps 1–3 ay para sa hiwalay at bagong project. Gawin ito bilang project owner. Ang isang project ay puwedeng gamitin ng parehong Android at web. Subukan muna gamit ang fictional records bago maglagay ng totoong student data.

## 1. Gumawa ng database

1. Sa [Supabase dashboard](https://supabase.com/dashboard), gumawa ng bagong project sa aprubadong organization at region. Itago ang database password sa password manager. Hintaying matapos ang project setup.
2. Sa **SQL Editor → New query**, kopyahin ang buong [Attendify-database.sql](../deliverables/Attendify-database.sql) at i-run nang isang beses sa bagong project. Makukuha rin ito sa **Connect your workspace → Setting up a new project? → Download database SQL**. Nasa file ang apat na migration sa tamang order. Puwedeng tumakbo ang query na walang ibinabalik na rows.
3. Panatilihing private ang `attendify` schema. Kailangan ng Data API para sa `public` schema. Limang restricted functions ang ginagamit ng app. Ang SQL sa `supabase/tests` ay pang-disposable database lang. Kung may dati nang schema, mag-backup at i-apply lang ang kulang na [migrations](../supabase/migrations/) ayon sa filename.

## 2. I-set up ang admin

Para magamit ang parehong Google at password, maunang i-register ang verified Gmail address sa **Authentication → Users → Add user** gamit ang sarili at hiwalay na Attendify password. I-verify ang pagmamay-ari ng email bago ito i-confirm. I-enable ang email/password provider. Para sa ibang admin, gumamit ng ligtas na account provisioning na hindi nangangailangan ng pag-share ng password sa chat. Maaaring gumamit ng password login habang hindi pa naka-configure ang Google.

- Sa Attendify, ang username ay eksaktong bahagi ng registered Gmail bago ang `@gmail.com`. Para sa ibang email domain, gamitin ang buong address. Walang hiwalay na custom alias. Hindi kailanman hinihingi ng app ang Gmail password.
- Para sa Google-only account, tapusin ang Google configuration sa ibaba, ikonekta ang app sa step 3, saka mag-**Continue with Google** para mag-create ng verified Auth user kung pinapayagan ng project ang sign-ups. Normal ang mensaheng walang assigned class. Balikan ang admin assignment pagkatapos ng unang login.
- Gamitin ang eksaktong parehong confirmed email sa dalawang login method. Tingnan ang [Supabase identity linking](https://supabase.com/docs/guides/auth/auth-identity-linking). Suriin sa Auth dashboard na pareho ang user ID bago mag-assign ng class. Huwag mag-create ng pangalawang class para sa kaparehong admin.

### Google login sa web at Android

Para sa kasalukuyang project, ang **Authorized redirect URI** sa Google ay `https://bymspefwslnwbjujrjii.supabase.co/auth/v1/callback`. Ang web origin sa PC ay `http://127.0.0.1:8734`. Naka-configure na sa Supabase ang return URLs sa web at Android. Huwag ulitin ang class provisioning. Gamitin ang eksaktong parehong verified Gmail account sa unang Google login.

1. Sundin ang [Supabase Google provider setup](https://supabase.com/docs/guides/auth/social-sign-in/auth-google). Sa Google Cloud, i-configure ang app audience at consent screen. Kung Testing ang status, isama ang approved admin sa test users. Gumawa ng OAuth client na **Web application**.
2. Sa Google Cloud, ilagay sa **Authorized redirect URIs** ang callback na ipinapakita ng Supabase Google provider, karaniwang `https://<project-ref>.supabase.co/auth/v1/callback`. Sa **Authorized JavaScript origins**, idagdag ang web origin na ginagamit mo, gaya ng `http://127.0.0.1:8734` o ang sarili mong HTTPS domain. I-save ang web client ID at client secret sa **Supabase → Authentication → Providers → Google** at i-enable ito. Sa Supabase lang ilalagay ang Google secret.
3. Sa **Supabase → Authentication → URL Configuration**, ilagay ang tamang web site URL at idagdag ang eksaktong return URLs sa ibaba para sa mga ginagamit na platform. Magkaiba ang Google callback sa step 2 at ang mga [app redirect URL](https://supabase.com/docs/guides/auth/redirect-urls) na ito.

| Platform | Supabase redirect allowlist |
| --- | --- |
| Windows launcher | `http://127.0.0.1:8734/` |
| Android | `org.attendify.attendify://login/callback` |
| Flutter Chrome development | `http://localhost:8740/` kung ito ang gamit na origin |
| Hosted web | `https://attendify-eight-roan.vercel.app/` at `https://attendify-eight-roan.vercel.app/confirmed.html` para sa kasalukuyang deployment. Gamitin ang sariling domain sa bagong project. |

4. Huwag paganahin ang single-session restriction kung sabay gagamitin ang phone, browser at scheduled Drive copy. [Supabase session settings](https://supabase.com/docs/guides/auth/sessions) ang susundin ng project. Pagkatapos ng provisioning, i-review ang signup policy. Kahit makapag-login ang ibang Google user, kailangan pa rin nila ng active admin assignment bago makakita ng class.

### I-assign ang verified account

1. Buksan ang [provision-admin.sql](../supabase/provision-admin.sql) sa hiwalay na query, o kunin mula sa **Download admin SQL**. Palitan ang `REPLACE-ME@example.test` ng confirmed email ng admin. Sa tawag sa `attendify.provision`, palitan sa tamang pagkakasunod ang admin name, school, program, year level, section, academic year at semester. Panatilihin ang single quotes. I-run nang isang beses. Lumilikha ito ng **bagong school at empty class**. Para sa co-admin ng existing class, kailangang mag-assign ng membership sa class na iyon sa halip na magprovision ulit.
2. I-run nang paisa-isa ang tatlong query sa [verify.sql](../supabase/verify.sql). Sa bagong project, dapat 18 ang protected tables at true ang tatlong checks. Dapat lima ang functions na may signed-in execute, lahat false sa anonymous execute. Dapat 1 ang active admin assignment.
3. Kung naka-sign in na gamit ang Google, piliin ang **Refresh classes**. Kung walang class, i-check ang confirmed email, project, user ID at active membership. Huwag luwagan ang permissions ng tables.

## 3. Ikonekta ang Android at web

1. Kunin ang **Project URL** at [publishable key](https://supabase.com/docs/guides/api/api-keys) mula sa **Connect** o **Settings → API Keys**. Public values lang na `https://<project-ref>.supabase.co` at `sb_publishable_…` ang kailangan. Huwag gumamit ng database password, `sb_secret_`, `service_role`, Google secret o connection string.
2. Buksan ang [Start Attendify.cmd](../Start%20Attendify.cmd) sa Windows at ang APK na binuo para sa sarili mong project sa Android. Sa bawat device piliin ang **Connect workspace** pagkatapos ilagay ang dalawang value. Susuriin ng app ang public auth settings. Ang unconfigured build ang nangangailangan ng setup sa bawat bagong browser origin o profile.
3. Basahin ang notice at mag-sign in. Gamitin ang **Continue with Google** sa system browser o ang username at Attendify password. Walang sample roster. Para magpalit ng project, i-sync muna, mag-sign out at piliin ang **Change workspace**. Huwag mag-clear ng app storage habang may pending attendance.
4. Optional sa maintainer ang `tools\attendify.ps1 setup` at `build-all -Cloud` para sa build na nakatali sa iisang project. Ang karaniwang build ay nagtatanong ng public settings sa unang bukas. Tingnan ang [build options](windows.md).

## 4. Patunayan ang sync

1. Mag-sign in online sa web at Android gamit ang test admin sa parehong class. Dapat walang sample students mula sa demo. Sadyang magkahiwalay ang demo at cloud data.
2. Sa web, i-check ang class sa **Settings**. Sa **Students**, piliin ang **Template**, i-fill ang sample CSV at i-**Import CSV**. I-check ang preview bago i-save. Gumamit ng dalawang fictional students at `example.test` email addresses. I-format bilang text ang student numbers na may leading zeros.
3. Sa **Subjects**, gumawa ng subject at piliin ang **Enrollment**. I-enroll ang dalawa. Sa **Attendance sessions → New session**, simulan ang meeting. I-display ang QR ng unang student sa laptop.
4. Sa phone, **Synchronization → Synchronize now**. I-check ang roster at oras ng huling sync. I-on ang airplane mode, mag-scan, isara at buksan muli ang app. Dapat naroon pa ang attendance at pending change. Huwag munang isara ang meeting sa kabilang device.
5. Ibalik ang internet. Buksan ang app at i-sync hanggang zero ang pending at walang warning. Sa web, i-refresh ang class. I-check kung isang present lang ang nadagdag, kasama ang oras. Isara ang session at i-check ang isang automatic absent sa dalawang device.
6. Mag-correct gamit ang reason. I-check ang **Activity history** at i-compare ang Excel, CSV at PDF sa closed roster. Subukang mag-sign in bilang ibang test user na walang membership. Dapat walang class access.

Ang Android sync ay tumatakbo pagkatapos ng local write at sumusubok muli kada 30 segundo habang aktibo ang app. Mag-sync bago at pagkatapos ng class. Ang registration, enrollment, card issuance, settings, reopening at cloud exports ay kailangan ng connection. Ang isang na-revoke na QR ay maaaring tanggapin pansamantala sa offline device bago ito ma-validate sa server. I-check ang identity ng may hawak ng card.

## Automatic absence notices

[Pag-activate sa linked Google account at pag-check ng delivery](absence-emails.md)

## Google Drive

Kung may umiiral nang 15-minute schedule, buksan ang **My Drive → Attendify - `<class-prefix>` → Attendify-class.json**. Gamitin ang umiiral na proyekto sa [Apps Script](https://script.google.com/home). Walang kailangang baguhin sa script o folder kapag web hosting lang ang nagbago.

- Sa **Executions**, tingnan kung may matagumpay na time-driven run ng `syncAttendify`. Kapag pareho ang laman, hindi na muling isinusulat ang JSON kaya puwedeng hindi magbago ang modified time sa Drive.
- Para mag-update agad, i-sync muna ang pending attendance sa phone at patakbuhin ang `syncAttendify` mula sa Apps Script editor.
- Para ihinto, patakbuhin ang `stopMirror`. Mananatili ang dating kopya hanggang hiwalay itong burahin ng owner. Gumagana pa rin ang Google login at Supabase sync.

Ang Supabase ang shared database. Puwedeng gumawa ang isang assigned admin ng hiwalay na **one-way copy kada 15 minuto** kahit nakasara ang app. Bawat class ay may sariling folder sa My Drive. Huwag gumamit ng personal na Drive para sa student data nang walang pahintulot ng school. Puwedeng gamitin ang Google login nang hindi ina-activate ang Drive.

Sa Windows, puwedeng gamitin ang [lokal na setup window](../tools/drive-setup.ps1) para sa steps 2–3. Kung naka-save na ang personalized files para sa class, puwedeng gamitin ang folder na iyon ulit. Huwag gumawa ng pangalawang script o trigger para sa parehong class. Sa PowerShell mula sa project root, ilagay ang path sa folder na may `appsscript.json` at `Code.gs`.

```powershell
$folder = Read-Host 'Folder with the extracted Drive setup files'
powershell.exe -NoProfile -STA -ExecutionPolicy RemoteSigned -File .\tools\drive-setup.ps1 -Folder $folder
```

Ang dalawang copy button ay para ilipat ang laman ng mga file sa Apps Script editor. Ang **Save client ID on this PC** ay nagsusulat lang ng public client ID sa `client-id.txt` sa setup folder. Kailangan pa ring i-register ito sa Supabase at patakbuhin ang `installMirror` sa Google account. Huwag i-paste ang Google client secret, identity token o password.

1. I-enable muna ang Google provider sa itaas. Sa parehong Gmail account, mag-**Continue with Google** at kumpirmahin ang class. Mag-sync online. Buksan ang **Settings → Google Drive → Download Drive setup**. I-extract ang ZIP. May project URL, public key, user ID at class ID ang script. Walang password, session token o student list.
2. Sa [Google Apps Script](https://script.google.com/), gumawa ng standalone project sa approved account. I-enable ang **Show appsscript.json manifest file in editor** sa Project Settings. Palitan ang laman ng `appsscript.json` at `Code.gs` ng laman ng parehong files mula sa ZIP at i-save. Naka-enable sa manifest ang [advanced Drive service](https://developers.google.com/apps-script/advanced/drive). Kung gumagamit ng custom Cloud project, i-enable din doon ang Drive API.
3. Piliin at patakbuhin ang `showClientId`. Suriin ang permissions at mag-authorize kung sang-ayon. Sa execution log, kopyahin ang client ID. Idagdag ito sa **Supabase → Google → Client IDs** pagkatapos ng web client ID, pinaghihiwalay ng comma. Iwanang una ang web client at huwag baguhin ang secret. Huwag i-deploy ang script bilang public web app.
4. Patakbuhin ang `installMirror`. Nagsusulat muna ito ng isang kopya at saka nag-i-install ng [time-driven trigger](https://developers.google.com/apps-script/guides/triggers/installable). Sa My Drive, hanapin ang `Attendify - <unang 8 character ng class ID>/Attendify-class.json`. Iwanang private ang folder, file at script. [drive.file](https://developers.google.com/workspace/drive/api/guides/api-specific-auth) ang ginagamit para sa app-created files.
5. Magbago ng isang test record sa app, i-sync sa Supabase, saka patakbuhin ang `syncAttendify` o hintayin ang susunod na schedule. Suriin ang file at **Apps Script → Executions**. Kapag may error, i-check ang user ID, Google client IDs, trigger authorization, folder sharing at class access. Hihinto ang pagsulat kapag shared ang destination. Kung nabura ang file, gumawa ng bagong setup sa bagong script pagkatapos ihinto ang luma.
6. Para ihinto ang schedule, patakbuhin ang `stopMirror`. Hiwalay ang pag-revoke ng Google access at pagbura ng mga naunang kopya. Walang awtomatikong pagbura ng dating file kapag na-revoke ang class membership.

Ang JSON ay mababasa ng may access sa file. Kasama ang names, student numbers, institutional emails, subjects at attendance. Hindi kasama ang personal email field, QR secrets, audit history at pending edits sa phone. Hindi ibinabalik sa app ang edits sa Drive. Panatilihin ang hiwalay na database backup.

## Recovery at security

- **May pending o conflict** — Gumawa muna ng encrypted backup. Sa **Synchronization**, i-review ang pending list at **Compare server decision**. Ang **Archive queue and accept server** ay mag-a-archive ng *lahat* ng pending proposals sa device at gagamit ng server data. Magbigay ng dahilan at i-reapply ang valid corrections mula sa archived list. I-check ang audit history pagkatapos.
- **Backup sa phone** — **Settings → Encrypted backup**. Gumamit ng unique passphrase na hindi bababa sa 12 characters at i-save ito nang hiwalay sa `.atb` file. Walang password recovery. Protect downloads, printed cards at exports separately. Hindi encrypted ng Attendify ang exported reports o QR images.
- **Paglipat ng phone** — Mag-sign in online sa parehong account at class. Lalabas ang confirmed records mula sa server. Kapag walang pending sa bagong phone, gamitin ang **Settings → Restore backup** sa Android para mabawi ang queue mula sa dating backup. Mananatiling authoritative ang server at muling susuriin ang event IDs. Hindi na mababawi ang changes na nasa nawalang device lang at walang backup.
- **Nawalang device** — Ipa-revoke sa project owner ang access at sessions, at kung kailangan, ang membership at registered device. Gumamit ng device lock at remote wipe kung available. Hindi awtomatikong mabubura ng cloud revocation ang local copy habang offline. I-review muna ang pending events mula sa revoked device bago mag-reconcile.
- **Hosted recovery** — I-verify sa owner ang [Supabase backup options](https://supabase.com/docs/guides/platform/backups) at retention ng aktuwal na plan. Magtakda ng regular encrypted database backups, hiwalay na access control at restore drill sa isolated test project. Isama ang private schema, issuer, functions, grants at Auth identities sa recovery plan. I-check ang counts, permissions, isang dating QR at isang report pagkatapos mag-restore. Ang `.atb` file o spreadsheet ay hindi sapat para ma-restore ang hosted database.
- **Bago ang totoong klase** — Kailangan pa ng school authorization, privacy at retention review, physical-device testing, release signing at live sync checks. Walang enforced multi-factor challenge sa kasalukuyang app. Protektahan ang project-owner account at i-review ang authentication requirements ng school.
