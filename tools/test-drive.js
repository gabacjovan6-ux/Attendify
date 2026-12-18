// Offline test of the Apps Script using in-memory Google and HTTP services.
// Run with node tools/test-drive.js. No account or network is used.
function testDrive(source) {
  const check = (condition, label) => { if (!condition) throw Error(label); };
  const script = source.replace('__PROJECT__','https://fixture.supabase.co')
    .replace('__PUBLIC_KEY__','sb_publishable_fixtureOnly000')
    .replace('__CLASS_ID__','class-id').replace('__ADMIN_ID__','admin-id');
  const state = {}, objects = {};
  let writes=0, logouts=0, triggers=[], lock=false, admin='admin-id', status=200;
  const dataset = {
    settings:{institution:'school', profile:'private'},
    students:[{id:'a',name:'person',email:'a@example.test',personal:'private',digest:'private'}],
    subjects:[{name:'subject',roster:['a']}],
    sessions:[{roster:['a'],marks:{a:{status:'Absent',actor_id:'private'}}}],
    audit:[{reason:'private'}]
  };
  const fakeDrive = {Files:{
    create(meta,blob) {
      const id = blob?'file':'folder';
      check(!objects[id], 'should reuse existing destination');
      objects[id]={...meta,id,ownedByMe:true,shared:false,trashed:false};
      if(blob) this.update({},id,blob);
      return {id};
    },
    get(id) {return objects[id];},
    update(meta,id,blob) {
      check(id==='file','incorrect destination');
      objects[id].text=blob.text;
      objects[id].md5Checksum='ff';
      writes++;
    }
  }};
  const app = {
    getIdentityToken:()=> 'private-token',
    newTrigger(handler) {
      return {
        timeBased(){return this;},
        everyMinutes(n){check(n===15,'schedule');return this;},
        create(){triggers.push({getHandlerFunction:()=>handler});}
      };
    },
    getProjectTriggers:()=>triggers.slice(),
    deleteTrigger:t=>{triggers=triggers.filter(other=>other!==t);}
  };
  const fetcher = { fetch(url,options) {
    check(url.startsWith('https://fixture.supabase.co/') && !options.followRedirects,'project origin');
    check(options.headers.apikey==='sb_publishable_fixtureOnly000','public API key');
    const data=JSON.parse(options.payload);
    const result=(value,code=200)=>({getResponseCode:()=>code,getContentText:()=>value?JSON.stringify(value):''});
    if(url.endsWith('/token?grant_type=id_token')){
      check(data.provider==='google' && data.id_token==='private-token','identity token');
      return result({user:{id:admin},access_token:'temporary'});
    }
    check(options.headers.Authorization==='Bearer temporary','authenticated read');
    if(url.endsWith('/logout?scope=local')) {logouts++;return result(null,204);}
    check(url.endsWith('/rpc/attendify_snapshot') && data.device==='uuid' && data.c==='class-id','class/device scope');
    return result(dataset,status);
  }};
  const properties={getUserProperties:()=>({getProperty:k=>state[k],setProperty:(k,v)=>{state[k]=v;}})};
  const locks={getScriptLock:()=>({tryLock:()=>{if(lock)return false;return lock=true;},releaseLock:()=>{lock=false;}})};
  const utils={getUuid:()=> 'uuid',newBlob:text=>({text,getBytes:()=>[]}),computeDigest:()=>[-1],DigestAlgorithm:{MD5:1}};
  const run=new Function('Drive','ScriptApp','UrlFetchApp','PropertiesService','LockService','Utilities','console',
    script + '\nreturn {installMirror,syncAttendify,stopMirror};');
  const api=run(fakeDrive,app,fetcher,properties,locks,utils,{log(){}});
  api.installMirror();
  api.installMirror();
  check(writes===1 && triggers.length===1,'repeat install and unchanged file');
  check(objects.file.parents[0]==='folder' && objects.file.name==='Attendify-class.json','folder creation');
  check(!objects.file.text.includes('private') && !JSON.stringify(state).includes('temporary'),'excluded sensitive fields');
  dataset.sessions[0].marks.a.status='Present';
  objects.file.md5Checksum='old';
  api.syncAttendify();
  check(writes===2 && JSON.parse(objects.file.text).sessions[0].marks.a.status==='Present','update existing file');
  function denied(reason){
    let failed=false;
    try{api.syncAttendify();} catch (e){failed=e.message.includes(reason);}
    check(failed && !lock && writes===2,'must preserve previous file on '+reason);
  }
  objects.folder.shared=true;denied('Drive destination');objects.folder.shared=false;
  objects.file.parents=[];denied('Drive destination');objects.file.parents=['folder'];
  objects.file.trashed=true;denied('Drive destination');objects.file.trashed=false;
  admin='other';denied('Google account');admin='admin-id';
  status=403;denied('403');status=200;
  dataset.sessions=null;denied('Incomplete response');
  api.stopMirror();
  check(triggers.length===0 && logouts===9,'stop and end only temporary sessions');
  return 'Drive mirror tests passed with simulated Google and Supabase services';
}
if (typeof require==='function') {
  console.log(testDrive(require('fs').readFileSync(require('path').join(__dirname,'../app/assets/drive/Code.gs'),'utf8')));
}
