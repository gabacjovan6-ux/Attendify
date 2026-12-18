// Simulated Apps Script. No HTTP, Gmail account or class data.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const assert = require('node:assert/strict');
const read = file => fs.readFileSync(path.join(__dirname,'../app/assets/drive',file),'utf8');
assert(JSON.parse(read('mail-manifest.json')).oauthScopes.includes('https://www.googleapis.com/auth/script.send_mail'));
assert(!JSON.parse(read('appsscript.json')).oauthScopes.includes('https://www.googleapis.com/auth/script.send_mail'));
let triggers = [{getHandlerFunction:()=> 'syncAttendify'}];
const messages = [], updates = [], queue = [];
let quota=4, fail=false, user='admin', locked=false;
const context = vm.createContext({
  console:{log:()=>{}}, PROJECT:'https://fixture.supabase.co', PUBLIC_KEY:'sb_publishable_mock',
  CLASS_ID:'class', ADMIN_ID:'admin',
  LockService:{getScriptLock:()=>({tryLock:()=>{locked=true; return true;},releaseLock:()=>{locked=false;}})},
  ScriptApp:{
    getIdentityToken:()=> 'mock',
    getProjectTriggers:()=>triggers.slice(),
    deleteTrigger:t=>{triggers=triggers.filter(x=>x!==t);},
    newTrigger:name=>({timeBased(){return this;},everyMinutes(n){assert.equal(n,5);return this;},
      create(){triggers.push({getHandlerFunction:()=>name});}})
  },
  MailApp:{getRemainingDailyQuota:()=>quota,sendEmail:message=>{if(fail)throw Error('Google failure');messages.push(message);}},
  post_(url,data,token) {
    if(url.startsWith('/auth/v1/token?'))return {access_token:'fixture',user:{id:user}};
    assert.equal(token,'fixture');
    if(url.startsWith('/auth/v1/logout?'))return;
    assert.equal(url,'/rest/v1/rpc/attendify_mail');
    assert.equal(data.c,'class');
    if(data.op==='claim')return queue.shift()||{};
    updates.push([data.op,data.receipt]);return {ok:true};
  }
});
vm.runInContext(read('Absences.gs'),context);
context.installAbsenceEmails();context.installAbsenceEmails();
assert.equal(triggers.length,2);
assert.equal(messages.length,0);
const item={receipt:'a',to:'one@example.test',day:'2026-12-19',code:'IT 101',subject:'Computing',start:'08:00 AM',end:'09:30 AM'};
queue.push(item,{...item,receipt:'b',to:'a@example.test,b@example.test'});
context.sendAbsenceEmails();
assert.equal(messages.length,1);
assert.equal(messages[0].to,item.to);
assert.match(messages[0].body,/Absent.*Computing.*09:30 AM/);
assert.deepEqual(updates.slice(-2),[['sent','a'],['uncertain','b']]);
quota=0;queue.push({...item,receipt:'c'});
context.sendAbsenceEmails();
assert.equal(queue.length,1);
quota=1;fail=true;context.sendAbsenceEmails();
assert.deepEqual(updates.at(-1),['uncertain','c']);
user='other';assert.throws(()=>context.sendAbsenceEmails(),/assigned/);
assert(!locked);
user='admin';context.stopAbsenceEmails();
assert.equal(triggers.length,1);
assert.equal(triggers[0].getHandlerFunction(),'syncAttendify');
console.log('Absence sender tests passed without external mail.');
