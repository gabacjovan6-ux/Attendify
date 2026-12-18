'use strict';
// Runs on a fresh in-memory classroom. No network, test runner or student data required.
(function checkPreview(){
  let total=0;
  const errors=[];
  const check=(condition,detail)=>{ total++; if (!condition) errors.push(detail); };
  const click=action=>document.querySelector('[data-do="'+action+'"]').click();
  const change=(field,value)=>{
    const el=document.getElementById(field);
    el.value=String(value);
    el.dispatchEvent(new Event('change',{bubbles:true}));
  };
  try {
    const f=classroom(), s=f.sessions[10];
    check(f.students.length===36 && f.subjects.length===5,'class fixture');
    check(f.sessions.length===12 && f.totals(f.sessions).completed===10,'session fixture');
    check(f.register('Robin','26-1037')===''&&f.students.length===37,'new student');
    check(!!f.register('Repeat',' 26-1037 '),'duplicate student number');
    check(f.counts(s).Absent===0&&f.counts(s).Waiting===11,'unscanned stays unmarked');
    check(f.scan(s,-1).includes('Invalid'),'invalid QR');
    check(f.scan(s,-2).includes('not found'),'unknown student');
    check(f.scan(s,35).includes('not enrolled'),'unenrolled student');
    check(f.scan(f.sessions[11],24).includes('Open'),'scheduled meeting');
    f.online=false;
    check(!f.scan(s,24)&&s.marks[24].status==='Present','offline simulated scan');
    const at=s.marks[24].at;
    check(f.scan(s,24).includes('Already recorded as PRESENT. Original time '+at)&&f.pending.length===1,'duplicate preserves time and queue');
    check(!f.sync()&&f.pending.length===1,'offline queue retained');
    f.online=true;
    check(!f.sync(true)&&f.failed===1&&f.pending.length===1,'transient failure retained');
    check(f.sync()&&f.sync()&&f.synced===1&&!f.pending.length&&s.marks[24].at===at,'retry count and original time');
    check(!!f.edit(s,25,'Present','  '),'blank reason rejected');
    check(!!f.edit(s,25,'Absent','early'),'early absence rejected');
    check(!f.edit(s,25,'Excused','Approved')&&!!f.scan(s,25),'excuse preserved');
    check(f.totals([s]).completed===0,'live meeting excluded');
    check(f.close(s)&&!f.close(s)&&f.counts(s).Absent===9,'close once');
    check(f.totals([s],25).Excused===1&&f.totals([s],25).Absent===0,'excused is independent');
    check(f.rate(f.totals([]))===null&&f.rate(f.totals([s],25))===null,'zero denominator');
    check(f.rate(f.totals([s]))===2500/34&&f.rate(f.totals([s]),true)===2500/35,'both rates');
    check(!f.edit(s,26,'Present','Paper log')&&f.audit[0].previous.status==='Absent','history');
    check(!f.open(s,'')&&f.open(s,'Late arrivals')&&!s.marks[27]&&s.marks[26].source==='manual','reopen only automatic absence');
    const m=f.sessions[11];
    f.open(m);f.subjects[m.subject].roster.pop();
    check(m.roster.length===34&&f.scan(m,0)===''&&s.marks[0].at==='10:00 AM','frozen and independent rosters');
    for (const page of Object.keys(views)) {
      go(page);
      check(Boolean($('h1')?.textContent),page+' title');
      check(document.documentElement.scrollWidth<=window.innerWidth+1,page+' page overflow');
      check(!$('#main').innerHTML.includes('undefined'),page+' unresolved value');
      if(page==='qr')check(!!document.querySelector('.idcard svg path'),'sample QR vector');
    }
    go('home'); click('scanner:10');click('try');
    check($('#result').textContent.includes('Recorded as PRESENT'),'scan confirmation');
    click('try');check($('#result').textContent.includes('Already recorded'),'duplicate feedback');
    change('chosen',35);click('try');check($('#result').textContent.includes('not enrolled'),'enrollment feedback');
    click('close');$('#form').requestSubmit();check(meeting().status==='Closed'&&count(meeting(),'Absent')===10,'dialog close');
    click('reopen');$('#form [name=reason]').value='Verified';$('#form').requestSubmit();
    check(meeting().status==='Open'&&count(meeting(),'Waiting')===10,'dialog reopen');
    go('analytics');change('include',1);check(ui.include&&$('#main').textContent.includes('Including excused'),'denominator selector');
    go('students');click('add');$('#form [name=name]').value='<b>Fiction</b>';$('#form [name=number]').value='26-1038';$('#form').requestSubmit();
    check($('#matches').innerHTML.includes('&lt;b&gt;Fiction&lt;/b&gt;'),'escape input');
    go('home');
  } catch(e) {errors.push(e.message+' '+e.stack);}
  const result=document.getElementById('results');
  result.textContent=(errors.length?'FAIL':'PASS')+' · '+total+' design checks · '+innerWidth+' px '+errors.join(' / ').replace(/\s+/g,' ');
  result.style.background=errors.length?'#F9E8D5':'#DDF1E7';
  for(const el of document.querySelectorAll('body > :not(#results)')) el.remove();
})();
