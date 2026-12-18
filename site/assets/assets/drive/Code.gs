// Attendify Drive mirror. Keep this script private. No passwords or session tokens in configuration.
const PROJECT = '__PROJECT__';
const PUBLIC_KEY = '__PUBLIC_KEY__';
const CLASS_ID = '__CLASS_ID__';
const ADMIN_ID = '__ADMIN_ID__';
const FOLDER_NAME = 'Attendify - ' + CLASS_ID.slice(0,8);

function showClientId() {
  const id = ScriptApp.getIdentityToken();
  if (!id) throw Error('Enable the supplied manifest and authorize Google identity.');
  const payload = Utilities.newBlob(Utilities.base64DecodeWebSafe(id.split('.')[1]));
  console.log('Append this client ID to Supabase Google Client IDs, keeping the web client first.');
  console.log(JSON.parse(payload.getDataAsString()).aud);
}

function installMirror() {
  syncAttendify();
  stopMirror();
  ScriptApp.newTrigger('syncAttendify').timeBased().everyMinutes(15).create();
}

function stopMirror() {
  ScriptApp.getProjectTriggers().forEach(t => {
    if (t.getHandlerFunction() === 'syncAttendify') ScriptApp.deleteTrigger(t);
  });
}

function post_(path, data, token) {
  const headers = {apikey: PUBLIC_KEY};
  if (token) headers.Authorization = 'Bearer ' + token;
  const result = UrlFetchApp.fetch(PROJECT + path, {
    method: 'post', headers, contentType: 'application/json',
    payload: JSON.stringify(data), muteHttpExceptions: true, followRedirects: false
  });
  const status = result.getResponseCode();
  if (status < 200 || status >= 300) {
    throw Error('Attendify request failed (' + status + '). Check Google client IDs, project settings and class assignment.');
  }
  const body = result.getContentText();
  return body ? JSON.parse(body) : null;
}

function readClass_(device) {
  if (!/^https:\/\/[a-z0-9-]+\.supabase\.co$/.test(PROJECT) || !PUBLIC_KEY.startsWith('sb_publishable_')) {
    throw Error('Use the Drive setup downloaded from your signed-in Attendify class.');
  }
  const id = ScriptApp.getIdentityToken();
  if (!id) throw Error('Google identity authorization is required.');
  const auth = post_('/auth/v1/token?grant_type=id_token', {provider:'google', id_token:id});
  if (!auth.access_token) throw Error('Google sign-in failed.');
  try {
    if (!auth.user || auth.user.id !== ADMIN_ID) throw Error('Use the Google account assigned to this administrator.');
    const data = post_('/rest/v1/rpc/attendify_snapshot', {c:CLASS_ID,device}, auth.access_token);
    if (!data.settings || !Array.isArray(data.students) || !Array.isArray(data.subjects) || !Array.isArray(data.sessions)) {
      throw Error('Incomplete response. Previous Drive file preserved.');
    }
    // Allowlist fields so new credentials and audit fields cannot enter the mirror.
    const copy = (row, keys) => {
      const out = {};
      keys.split(' ').forEach(k=>{out[k]=row[k];});
      return out;
    };
    return {
      format: 'attendify-class-v1', class_id: CLASS_ID,
      settings:copy(data.settings,'institution program year_level section academic_year semester timezone'),
      students:data.students.map(p=>copy(p,'id number name email program year_level section archived created_at')),
      subjects:data.subjects.map(s=>copy(s,'id code name instructor schedule semester academic_year archived roster')),
      sessions:data.sessions.map(s=>{
        const meeting=copy(s,'id subject_id day start_at end_at late_at timed opened_at closed_at status generation roster');
        meeting.marks={};
        Object.keys(s.marks).sort().forEach(k=>{
          meeting.marks[k]=copy(s.marks[k],'status source recorded_at original_time version');
        });
        return meeting;
      })
    };
  } finally {
    // End this script's session only. The phone and dashboard stay signed in.
    post_('/auth/v1/logout?scope=local', {}, auth.access_token);
  }
}

function requirePrivate_(id, folder, parent) {
  const obj = Drive.Files.get(id,{fields:'id,ownedByMe,shared,trashed,mimeType,parents,md5Checksum'});
  if (!obj.ownedByMe || obj.shared !== false || obj.trashed ||
      obj.mimeType !== (folder ? 'application/vnd.google-apps.folder' : 'application/json') ||
      (parent && !(obj.parents || []).includes(parent))) {
    throw Error('Drive destination is shared, moved, unavailable or not owned by you. No data uploaded.');
  }
  return obj;
}

function syncAttendify() {
  const lock = LockService.getScriptLock();
  if (!lock.tryLock(10000)) throw Error('Another sync is running.');
  try {
    const props = PropertiesService.getUserProperties();
    const prefix = PROJECT + '/' + CLASS_ID + '/' + ADMIN_ID + '/';
    const get = key => props.getProperty(prefix + key);
    const save = (key,value) => props.setProperty(prefix + key, value);
    const device = get('device') || Utilities.getUuid();
    save('device', device);
    const snapshot = readClass_(device);
    let folder = get('folder');
    if (!folder) {
      folder = Drive.Files.create({name:FOLDER_NAME, mimeType:'application/vnd.google-apps.folder'}).id;
      save('folder',folder);
    }
    requirePrivate_(folder,true);
    const name = 'Attendify-class.json';
    const blob = Utilities.newBlob(JSON.stringify(snapshot,null,2),'application/json',name);
    let file = get('file');
    if (file) {
      const current = requirePrivate_(file,false,folder);
      // Drive uses MD5 for ordinary binary-file change detection only.
      const checksum = Utilities.computeDigest(Utilities.DigestAlgorithm.MD5,blob.getBytes())
        .map(x=>('0'+(x&255).toString(16)).slice(-2)).join('');
      if (current.md5Checksum !== checksum) Drive.Files.update({},file,blob);
    } else {
      file = Drive.Files.create({name, parents:[folder],mimeType:'application/json'},blob).id;
      save('file',file);
    }
    save('lastSuccess', new Date().toISOString());
    console.log('Class copy checked. Open My Drive / ' + FOLDER_NAME);
  } finally {
    lock.releaseLock();
  }
}
