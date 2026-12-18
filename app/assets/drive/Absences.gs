// Optional add-on for the existing private Attendify Apps Script.
// Keep Code.gs and its four class settings. No student data is written to the log.
function attendanceSender_(work) {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(10000)) throw Error('Sync in progress. Try again later.');
  try {
    if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(PROJECT) || !PUBLIC_KEY.startsWith('sb_publishable_')) {
      throw Error('Use the class-specific Code.gs from your private setup.');
    }
    const id = ScriptApp.getIdentityToken();
    if (!id) throw Error('Authorize the assigned account.');
    const auth = post_('/auth/v1/token?grant_type=id_token', {provider:'google', id_token:id});
    if (!auth.access_token) throw Error('Sign in failed.');
    try {
      if (!auth.user || auth.user.id !== ADMIN_ID) throw Error('Use the assigned Google account.');
      return work((op, receipt) => post_('/rest/v1/rpc/attendify_mail',
        {c:CLASS_ID, op, receipt:receipt || null}, auth.access_token));
    } finally {
      post_('/auth/v1/logout?scope=local', {}, auth.access_token);
    }
  } finally { lock.releaseLock(); }
}

function installAbsenceEmails() {
  MailApp.getRemainingDailyQuota();
  attendanceSender_(request => {
    if (!request('install').ok) throw Error('Unable to register sender.');
    const old = ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'sendAbsenceEmails');
    ScriptApp.newTrigger('sendAbsenceEmails').timeBased().everyMinutes(5).create();
    old.forEach(t => ScriptApp.deleteTrigger(t));
  });
  console.log('Absence email schedule active. No test email sent.');
}

function stopAbsenceEmails() {
  ScriptApp.getProjectTriggers().filter(t => t.getHandlerFunction() === 'sendAbsenceEmails')
    .forEach(t => ScriptApp.deleteTrigger(t));
  attendanceSender_(request => request('stop'));
}

function sendAbsenceEmails() {
  attendanceSender_(request => {
    // Reserve each recipient in the database immediately before sending.
    // Never replay a reservation when the provider outcome is unknown.
    let left = Math.min(50, MailApp.getRemainingDailyQuota());
    if (!left) {request('check'); console.log('Daily email quota reached.'); return;}
    const deadline = Date.now() + 210000;
    const field = value => String(value || '').replace(/[\r\n\t]+/g,' ').trim().slice(0,100);
    let sent = 0;
    while (left-- > 0 && Date.now() < deadline) {
      const item = request('claim');
      if (!item.receipt) break;
      try {
        if (typeof item.to !== 'string' || item.to.length > 254 ||
            !/^[^\s@,;<>:"\\()\[\]\x00-\x1f]+@[a-z0-9.-]+\.[a-z0-9-]+$/i.test(item.to)) {
          throw Error('Invalid single recipient');
        }
        MailApp.sendEmail({
          to:item.to, name:'Attendify', subject:'Attendance notice for ' + field(item.code),
          body:'Your attendance was recorded as Absent for ' + field(item.code) + ' – ' + field(item.subject) +
            ' on ' + field(item.day) + ', ' + field(item.start) + ' to ' + field(item.end) +
            ' (Philippine time).\n\nIf you attended or were excused, please contact your class administrator to review the record.\n\nAttendify'
        });
      } catch (_) {
        request('uncertain', item.receipt);
        console.log('One notice needs review. Check the class roster.');
        continue;
      }
      request('sent', item.receipt);
      sent++;
    }
    console.log('Absence notices submitted: ' + sent);
  });
}
