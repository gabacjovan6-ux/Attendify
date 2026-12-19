> **Historical only:** Absence emails, Google sign-in and the Drive copy were removed. The current local-only app has no email feature.

# Absence email setup

Use one private Google Apps Script project per class. The sending Google account must belong to an assigned admin. An existing Attendify Drive installation already has the class configuration. For a new script, complete the identity setup in the [Drive guide](cloud.md#google-drive) first. The Drive trigger is optional.

1. On the prepared Windows PC, open [Setup absence emails.cmd](../Setup%20absence%20emails.cmd) to copy the files. Alternatively use **Administrator settings → Download Drive setup** and extract the ZIP.
2. In [Google Apps Script](https://script.google.com/home), open the existing project containing `installMirror`. Preserve its personalized `Code.gs` and Drive schedule. Turn on **Show appsscript.json manifest file in editor** in Project Settings if needed.
3. For the standard Attendify manifest, replace the contents of `appsscript.json` with [mail-manifest.json](../app/assets/drive/mail-manifest.json). If you customized the manifest, add only the `https://www.googleapis.com/auth/script.send_mail` scope to the existing list.
4. Under **Files → + → Script**, name the file **Absences**. Replace the sample code with [Absences.gs](../app/assets/drive/Absences.gs). Save and run **installAbsenceEmails**. Review the send-mail permission in Google. The installer creates the trigger without sending a test message.
5. After the success log, refresh Attendify. Check **Administrator settings → Absence emails**. The sender shows as available if it checked in during the last 30 minutes. A new session then defaults to sending notices. Turn it off in **New session** for any session that should be excluded.

## How delivery works

- Each class session uses its own captured enrollment list. Opening the session starts collection. The scheduled end stops scans, even if the server timer runs a few seconds later. Only unmarked students become Absent. Reopened sessions require manual closure for corrections.
- Before the session ends, check student addresses and mark approved excuses. Sync offline scans immediately. A valid queued scan from before closing can replace an automatic absence until sending starts. Unsent corrections on disconnected devices are invisible to the server.
- A [five-minute trigger](https://developers.google.com/apps-script/reference/script/clock-trigger-builder#everyMinutes(Integer)) checks for eligible sessions. Allow at least five minutes after the scheduled end and closure. Typical delivery starts about 5–10 minutes after the end. Early manual closure does not advance delivery.
- Only a current Absent record is eligible. A private message identifies the subject, date and time and suggests contacting the administrator for corrections. Personal email takes priority. The institutional address is used only when the personal field is blank. Check addresses carefully. No group messages, QR codes or roster attachments are sent.
- The roster shows pending, sent or uncertain when a notice has been claimed. Sent means [MailApp](https://developers.google.com/apps-script/reference/mail/mail-app) accepted the request. Delivery to the inbox is not guaranteed. If delivery is uncertain, check the sender’s Sent folder before following up manually. A reservation prevents automatic resending after a timeout, duplicate trigger or reopening.
- [Google quotas](https://developers.google.com/apps-script/guides/services/quotas) can delay sending. Each run attempts up to 50 individual notices within the remaining quota. Unclaimed absences expire 24 hours after the scheduled end. Review **Apps Script → Executions** if delivery stops. Run **stopAbsenceEmails** to disconnect notices while preserving the Drive trigger. Reinstalling after a stop excludes sessions that ended before reactivation.
