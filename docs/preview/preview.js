'use strict';
const db = classroom();
const $ = selector => document.querySelector(selector);
const html = text => String(text).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const icon = (name,size=20) => `<svg aria-hidden="true" class="icon" width="${size}" height="${size}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${lucideGlyphs[name]}</svg>`;
const btn = (action,label,symbol='',style='btn') => `<button type="button" class="${style}" data-do="${action}">${symbol?icon(symbol,18):''}${label}</button>`;
const square = (action,label,symbol) => `<button class="square" type="button" data-do="${action}" aria-label="${label}" title="${label}">${icon(symbol)}</button>`;
const initials = name => html(name.trim().split(/\s+/).map(x=>x[0]).slice(0,2).join('').toUpperCase());
const brand = '<div class="brand"><img src="mark.svg" alt=""><span>Attendify</span></div>';
const avatar = s => `<span class="avatar ${['blue','purple','green','orange'][s.id%4]}">${initials(s.name)}</span>`;
const person = (s,meta='') => `<div class="person">${avatar(s)}<div><b>${html(s.name)}</b><small>${meta || html(s.number)}</small></div></div>`;
const tile = (symbol,tone) => `<div class="tile ${tone}">${icon(symbol,21)}</div>`;
const tones = {Present:'green',Open:'green',Closed:'grey',Absent:'orange',Excused:'purple',Scheduled:'blue',Unscanned:'grey'};
const badge = status => `<span class="badge ${tones[status]}">${status==='Open'?'<i class="dot"></i>':''}${status}</span>`;
const pct = n => n == null ? '—' : n.toFixed(1)+'%';
const dayName = day => 'Dec '+day+', 2026';
const subject = s => db.subjects[s.subject];
const meeting = () => db.sessions[ui.session];
const byRecent = (a,b) => b.day-a.day || b.id-a.id;
const openMeetings = () => db.sessions.filter(s=>s.status==='Open');
const today = () => db.sessions.filter(s=>s.day===17);
const closed = (id=-1) => db.sessions.filter(s=>s.status==='Closed' && (id<0 || s.subject===id));
const count = (s,status) => db.counts(s)[status];
const head = (title,desc='',actions='') => `<div class="heading"><div><h1>${title}</h1>${desc?`<p>${desc}</p>`:''}</div><div class="actions">${actions}</div></div>`;
const option = (value,text,selected) => `<option value="${value}" ${value===selected?'selected':''}>${html(text)}</option>`;
const select = (id,label,options,compact=false) => `<select id="${id}" aria-label="${label}" class="select ${compact?'compact':''}">${options}</select>`;
const subjectOptions = (value,all=true) => (all?option(-1,'All subjects',value):'')+db.subjects.map(s=>option(s.id,s.name,value)).join('');
const search = (hint) => `<label class="search">${icon('search',18)}<input type="search" id="search" aria-label="${hint}" placeholder="${hint}"></label>`;
const empty = text => `<p class="empty">${text}</p>`;
const table = (labels,rows) => `<div class="tablewrap"><table><thead><tr>${labels.map(x=>`<th scope="col">${x}</th>`).join('')}</tr></thead><tbody>${rows.map(row=>`<tr>${row.map(x=>`<td>${x}</td>`).join('')}</tr>`).join('')}</tbody></table></div>`;
const tabs = {
  home:['Dashboard','layout-dashboard'], students:['Students','users'], subjects:['Subjects','book-open'],
  sessions:['Attendance sessions','clipboard-check'], qr:['QR generator','qr-code'],
  analytics:['Analytics','chart-no-axes-combined'], reports:['Reports','file-spreadsheet'], settings:['Settings','settings'],
  scan:['Scan','scan-line'],more:['More','menu']
};
const ui = {page:'home',session:10,trend:-1,filter:-1,student:0,include:false,roster:'All',
  report:'Subject summary',result:null,chosen:24};
function nav(page,label=null,mobile=false) {
  const [title,symbol] = tabs[page];
  const active = (ui.page==='roster' ? 'sessions' : ui.page)===page;
  return `<button data-do="go:${page}" title="${title}" aria-label="${label||title}" ${active?'aria-current="page"':''} class="${page==='scan'?'scanner':''}">${icon(symbol,mobile?22:20)}<span>${label||title}</span></button>`;
}
function chrome() {
  const links = pages => pages.map(p=>nav(p)).join('');
  $('#sidebar').innerHTML = brand + `<nav class="navlist" aria-label="Class management"><div class="navlabel">Workspace</div>
    ${links(['home','students','subjects','sessions','qr'])}</nav>
    <nav class="navlist" aria-label="Insights"><div class="navlabel">Insights</div>${links(['analytics','reports'])}</nav>
    <div class="navfoot"><div class="navlist">${nav('settings')}</div>
      <button class="syncbox" data-do="go:sync" title="Synchronization"><b class="flex">${icon(db.online?'cloud-upload':'wifi-off',19)}<span>${db.pending.length?db.pending.length+' pending':db.online?'All changes synced':'Working offline'}</span></b>
      <small>Last sync at ${db.lastSync}</small></button>
    </div>`;
  $('#bar').innerHTML = brand + `<button class="context" data-do="go:settings">${icon('graduation-cap',22)}${html(db.section)}<span>First semester · 2026–27</span></button>
    <button class="badge push ${db.online?'green':'orange'}" data-do="go:sync" aria-label="Connection and pending changes"><i class="dot"></i>${db.online?'Online':'Offline'}${db.pending.length?' · '+db.pending.length:''}</button>
    <div class="desktop">${square('alerts','Notifications','bell')}</div>
    <div class="mobileonly">${square('go:more','More navigation','menu')}</div>
    <button class="person" data-do="go:settings" aria-label="Administrator settings"><span class="avatar">${initials(db.profile)}</span>
    <div><b>${html(db.profile)}</b><small>Class president</small></div>${icon('chevron-down',16)}</button>`;
  $('#bottom').innerHTML = [['home','Home'],['students'],['scan'],['subjects'],['reports']].map(([p,label])=>nav(p,label,true)).join('');
}
function stat(label,value,symbol,tone,action) {
  return `<button data-do="${action}" class="card stat">${tile(symbol,tone)}<div><span>${label}</span><b>${value}</b></div></button>`;
}
function progress(s) {
  const n=db.counts(s), size=s.roster.length;
  return `<div class="progress"><div class="spread"><small><b>${n.Present} of ${size}</b> present</small><small>${n.Waiting} left</small></div>
    <div class="track"><i style="width:${size?100*n.Present/size:0}%"></i></div></div>`;
}
function hero() {
  const s = openMeetings()[0];
  return `<section class="card hero"><img src="books.svg" alt="">
    ${s ? `<div class="flex"><span class="badge green"><i class="dot"></i>Live session</span><small>${subject(s).code}</small></div>
      <h2>${subject(s).name}</h2><p class="flex meta">${icon('clock-3',16)}${s.start} – ${s.end}</p>
      ${progress(s)}
      <div class="actions">${btn('scanner:'+s.id,'Scan QR code','scan-line','btn primary')}${btn('meet:'+s.id,'View roster','','btn light')}</div>` :
      `<h2>No session in progress</h2><p>Choose a subject to take attendance.</p>${btn('new','New session','plus','btn primary')}`}
    </section>`;
}
function sessionRow(s,showDay=false) {
  const sub=subject(s);
  return `<button class="row" data-do="meet:${s.id}"><div class="pair">${tile(sub.icon,sub.tone)}
    <div><b>${sub.name}</b><small>${showDay?dayName(s.day)+' · ':''}${s.start} – ${s.end}</small></div></div>${badge(s.status)}</button>`;
}
function chart(id) {
  const list=closed(id).filter(s=>db.rate(db.counts(s),ui.include)!=null).slice(-7);
  const points=list.map((s,i)=>({x:list.length===1?300:i*600/(list.length-1),rate:db.rate(db.counts(s),ui.include),day:s.day,sub:subject(s).code}));
  const min=Math.min(70,...points.map(p=>Math.floor(p.rate/10)*10));
  const y = n => (100-n)*150/(100-min);
  const path = points.map((p,i)=> i===0 ? `M${p.x} ${y(p.rate)}` :
    `C${(points[i-1].x+p.x)/2} ${y(points[i-1].rate)} ${(points[i-1].x+p.x)/2} ${y(p.rate)} ${p.x} ${y(p.rate)}`).join(' ');
  const desc=points.map(p=>`Dec ${p.day} ${p.sub} ${pct(p.rate)}`).join(', ');
  const ticks=Array.from({length:4},(_,i)=>Math.round(100-i*(100-min)/3));
  return `<section class="card"><div class="spread"><h2>Attendance trend</h2>
    ${select('trend','Filter trend by subject',subjectOptions(id),true)}</div>
    <div class="pair"><b class="trendNumber">${pct(db.rate(db.totals(list),ui.include))}</b><small>Across ${list.length} completed ${list.length===1?'session':'sessions'}</small></div>
    ${!list.length ? empty('No completed sessions in this selection.') : `<div class="plot"><div class="y-axis">${ticks.map(n=>`<span>${n}%</span>`).join('')}</div>
      <div class="chart"><svg role="img" aria-label="${desc}" viewBox="0 0 600 150" preserveAspectRatio="none">
      <defs><linearGradient id="fill" x2="0" y2="1"><stop stop-color="#A9C9E8" stop-opacity=".64"/><stop offset="1" stop-color="#DCEBFA" stop-opacity=".1"/></linearGradient></defs>
      ${ticks.map(n=>`<path d="M0 ${y(n)}H600" stroke="#dce4ed" stroke-dasharray="5 5" vector-effect="non-scaling-stroke"/>`).join('')}
      <path d="${path} L${points.at(-1).x} 150 H${points[0].x} Z" fill="url(#fill)"/>
      <path d="${path}" stroke="#598bbc" stroke-width="3" fill="none" vector-effect="non-scaling-stroke"/>
      ${points.map(p=>`<circle cx="${p.x}" cy="${y(p.rate)}" r="4.6" fill="white" stroke="#598bbc" stroke-width="2.5" vector-effect="non-scaling-stroke"><title>Dec ${p.day} · ${p.sub} · ${pct(p.rate)}</title></circle>`).join('')}</svg>
      <div class="axis" style="${points.length===1?'justify-content:center':''}">${points.map(p=>`<span>Dec ${p.day}</span>`).join('')}</div></div></div>`}
    </section>`;
}
function feed() {
  const fresh=db.audit.filter(e=>e.id!=null).map(e=>({id:e.id,s:db.sessions[e.session],at:e.at,status:e.action}));
  const seeded=Array.from({length:4},(_,i)=>({id:23-i,s:db.sessions[10],at:db.time(600+Math.floor((23-i)*.62)),status:'Present'}));
  return `<section class="card feed"><div class="spread"><h2>Recent activity</h2>${btn('go:audit','View all','','link')}</div>
    <div class="rows activity">${fresh.concat(seeded).slice(0,4).map(e=>`<button class="row" data-do="meet:${e.s.id}">${person(db.students[e.id],subject(e.s).code+' · '+e.at)}${badge(e.status)}</button>`).join('')}</div></section>`;
}
function dashboard() {
  const sum = status => today().reduce((n,s)=>n+count(s,status),0);
  return head('Dashboard','Thursday, December 17, 2026',
    btn('add','Add student','user-plus','btn desktop')+btn('new','New session','plus','btn primary'))+
    `<div class="stack"><div class="stats">${stat('Total students',db.students.length,'users','blue','go:students')}
    ${stat('Active subjects',db.subjects.length,'book-open','purple','go:subjects')}
    ${stat('Present today',sum('Present'),'circle-check','green','go:sessions')}
    ${stat('Absent today',sum('Absent'),'circle-x','orange','go:sessions')}</div>
    <div class="grid">${hero()}<section class="card schedule"><div class="spread"><h2>Today’s sessions <span class="small">(${today().length})</span></h2>${btn('go:sessions','View all','','link')}</div>
    <div class="rows">${today().map(s=>sessionRow(s)).join('')}</div></section></div>
    <div class="grid">${chart(ui.trend)}${feed()}</div>
    <div class="card"><div class="spread"><h2>Subject overview</h2>${btn('go:subjects','Manage subjects','','link')}</div>${subjectTable()}</div>
    <div class="actions">${btn('go:qr','Generate QR card','qr-code')}${btn('go:analytics','View analytics','chart-no-axes-combined')}${btn('go:reports','Generate report','file-spreadsheet')}</div></div>`;
}
function subjectTable() {
  return table(['Subject','Enrolled','Completed sessions','Attendance rate'],db.subjects.map(s=>{
    const t=db.totals(closed(s.id));
    return [`<button class="pair" data-do="subject:${s.id}">${tile(s.icon,s.tone)}${s.name}</button>`,s.roster.length,t.completed,pct(db.rate(t,ui.include))];
  }));
}
function subjects() {
  return head('Subjects',html(db.section)+' · First semester, 2026–27',btn('new','New session','plus','btn primary'))+
    `<section class="card rows">${db.subjects.map(s=>`<button class="row" data-do="subject:${s.id}"><div class="pair">${tile(s.icon,s.tone)}<div><b>${s.name}</b><small>${s.code} · ${s.roster.length} students · ${s.start} – ${s.end}</small></div></div>${icon('chevron-right')}</button>`).join('')}</section>`;
}
function students() {
  return head('Students',db.students.length+' registered · Fictional records only',btn('add','Add student','user-plus','btn primary'))+
    `<section class="card"><div class="spread">${search('Search name or number')}${btn('go:qr','QR generator','qr-code')}</div>
    <div id="matches">${studentRows('')}</div></section>`;
}
function studentRows(q) {
  const data=db.students.filter(s=>(s.name+' '+s.number).toLowerCase().includes(q.toLowerCase()));
  return data.length?table(['Student','Student number','Section','Subjects',''],data.map(s=>[
    person(s,'Year 2'),html(s.number),html(db.section),db.subjects.filter(sub=>sub.roster.includes(s.id)).length,
    btn('card:'+s.id,'QR card','qr-code','btn compact')])):empty('No student matches that search.');
}
function sessions() {
  return head('Attendance sessions','Select a meeting to open its roster.',btn('new','New session','plus','btn primary'))+
    `<div class="stack"><section class="card schedule"><div class="spread"><h2>Today</h2><small>December 17, 2026</small></div>
    <div class="rows">${today().map(s=>sessionRow(s)).join('')}</div></section>
    <section class="card"><div class="spread"><h2>Earlier meetings</h2></div><div class="rows">${db.sessions.filter(s=>s.day!==17).sort(byRecent).map(s=>sessionRow(s,true)).join('')}</div></section></div>`;
}

function roster() {
  const s=meeting(), sub=subject(s), n=db.counts(s);
  const actions = s.status==='Open'?btn('close','Close session')+btn('scanner:'+s.id,'Scan QR code','scan-line','btn primary'):
    s.status==='Scheduled'?btn('start','Start session','play','btn primary'):btn('reopen','Reopen session','rotate-ccw');
  const ids=s.status==='Scheduled'?sub.roster:s.roster;
  const rows=ids.filter(id=>ui.roster==='All' || (s.marks[id]?.status||'Unscanned')===ui.roster);
  return head(sub.name,`${dayName(s.day)} · ${s.start} – ${s.end} · ${s.status}`,actions)+
    `<div class="stack">${s.status==='Scheduled'?'<div class="note blue">Starting this session will capture the current enrollment list.</div>':
      `<div class="actions">${Object.entries(n).map(([k,v])=>`<span class="badge ${tones[k]||'blue'}">${k==='Waiting'?'Unscanned':k} · ${v}</span>`).join('')}</div>`}
    <section class="card"><div class="spread"><h2>Session roster · ${ids.length}</h2>${s.status==='Scheduled'?'':select('roster','Filter attendance',['All','Unscanned','Present','Excused','Absent'].map(k=>option(k,k,ui.roster)).join(''),true)}</div>
    <div class="rows">${rows.map(id=>{
      const m=s.marks[id];
      return `<div class="row">${person(db.students[id],html(db.students[id].number)+(m?' · '+m.at:''))}
       ${s.status==='Scheduled'?'':`<div class="flex">${badge(m?.status||'Unscanned')}${square('edit:'+id,'Edit attendance for '+html(db.students[id].name),'pencil')}</div>`}</div>`;
    }).join('')||empty('No students in this view.')}</div></section></div>`;
}
function scanner() {
  const s=meeting(), sub=subject(s);
  const latest=Object.entries(s.marks).filter(([,m])=>m.source==='scan').reverse().sort((a,b)=>a[1].at===b[1].at?0:b[1].at.localeCompare(a[1].at)).slice(0,4);
  return head('Scan attendance',sub.name+' · '+dayName(s.day),btn('meet:'+s.id,'View roster','clipboard-check'))+
    `<div class="grid"><section class="stack card"><div class="spread"><h2>${count(s,'Present')} of ${s.roster.length} present</h2>${badge(s.status)}</div>
      <div class="viewer">${icon('scan-qr-code',92)}<div><strong>Scanner preview</strong><p>Choose a sample card below. No camera is used.</p></div></div>
      <label>Sample QR card${select('chosen','Sample QR card',db.students.map(st=>option(st.id,st.name+' · '+st.number,ui.chosen)).join('')+option(-1,'Invalid code',ui.chosen)+option(-2,'Unknown student',ui.chosen))}</label>
      <div class="actions">${btn('try','Simulate scan','scan-line','btn primary')}${btn('manual','Manual entry','pencil')}</div>
      <div id="result" role="status" class="result ${ui.result?.tone||'blue'}">${ui.result?.body||'Select a student and simulate a scan. Scan again to test duplicate detection.'}</div>
      </section><div class="stack" style="align-content:start">
      <section class="card"><div class="spread"><h2>Scan history</h2><small>Latest four</small></div>
       <div class="rows">${latest.map(([i,m])=>`<div class="row">${person(db.students[i],m.at)}${badge(m.status)}</div>`).join('')||empty('No scans yet.')}</div></section>
      <section class="card stack"><h2>${count(s,'Waiting')} unscanned</h2><p>Unscanned students remain unmarked until you close the session.</p>
      ${btn('close','Close session','clipboard-check')}${btn('go:sync',db.pending.length+' pending changes','cloud-upload','link')}</section></div></div>`;
}
function qr() {
  const st=db.students[ui.student];
  const code=qrcode(0,'M');
  code.addData('ATTENDIFY-DEMO-ONLY-'+String(st.id).padStart(4,'0'));
  code.make();
  return head('QR generator','Sample cards cannot record real attendance.')+
    `<div class="grid printable"><div class="card stack" style="align-content:start"><h2>Student card</h2>
      <label>Student${select('student','Choose student',db.students.map(s=>option(s.id,s.name+' · '+s.number,st.id)).join(''))}</label>
      <div class="note yellow">${icon('info')}This example encodes a demo reference only. Production cards require a securely issued token.</div>
      <div class="actions">${btn('print','Print sample card','printer','btn primary')}</div></div>
      <div class="idcard">${brand}${code.createSvgTag(5,20)}<h2>${html(st.name)}</h2><b>${html(st.number)}</b><p>${html(db.section)} · Year 2</p><small>Show this code to your class president.</small><span class="badge blue">Sample only</span></div></div>`;
}
function studentStats(list) {
  return db.students.map(s=>({s,t:db.totals(list,s.id)})).filter(x=>x.t.completed);
}
function detailTable(list,kind) {
  if (!list.length) return empty('No closed sessions to report.');
  if (kind==='Session history') return table(['Date','Subject','Present','Absent','Excused','Rate'],[...list].sort(byRecent).map(s=>{
    const n=db.counts(s);return [dayName(s.day),subject(s).code,n.Present,n.Absent,n.Excused,pct(db.rate(n,ui.include))];
  }));
  if (kind==='Absence monitoring') {
    const absent=studentStats(list).filter(x=>x.t.Absent);
    return absent.length?table(['Student','Absences','Dates and subjects','Rate'],absent.map(({s,t})=>[html(s.name),t.Absent,list.filter(m=>m.marks[s.id]?.status==='Absent').map(m=>'Dec '+m.day+' · '+subject(m).code).join('<br>'),pct(db.rate(t,ui.include))])):empty('No recorded absences.');
  }
  if(kind==='Subject summary') return table(['Subject','Sessions','Present','Absent','Excused','Rate'],db.subjects.filter(sub=>list.some(m=>m.subject===sub.id)).map(sub=>{
    const t=db.totals(list.filter(m=>m.subject===sub.id));return [sub.name,t.completed,t.Present,t.Absent,t.Excused,pct(db.rate(t,ui.include))];
  }));
  return table(['Student','Number','Present','Absent','Excused','Rate'],studentStats(list).map(({s,t})=>[html(s.name),html(s.number),t.Present,t.Absent,t.Excused,pct(db.rate(t,ui.include))]));
}
function analytics(report=false) {
  const list=closed(ui.filter),t=db.totals(list),kind=report?ui.report:'Student attendance';
  return head(report?'Reports':'Analytics',html(db.institution)+' · '+html(db.section)+' · December 2026',
    report?btn('print','Print preview','printer','btn primary'):btn('go:reports','Generate report','file-spreadsheet','btn primary'))+
    `<div class="stack"><div class="actions">
      ${report?select('report','Report type',['Subject summary','Student attendance','Session history','Absence monitoring'].map(k=>option(k,k,kind)).join('')):''}
      ${select('filter','Subject',subjectOptions(ui.filter))}
      ${select('include','Rate denominator',option(0,'Exclude excused',+ui.include)+option(1,'Include excused',+ui.include))}
      </div><section class="card stack"><h2>${ui.filter<0?'All subjects':db.subjects[ui.filter].name} · ${t.completed} closed sessions</h2>
      <div class="actions"><b class="trendNumber">${pct(db.rate(t,ui.include))}</b>${['Present','Absent','Excused'].map(k=>`<span class="badge ${tones[k]}">${k} ${t[k]}</span>`).join('')}</div>
      <p>${ui.include?'Present ÷ (present + absent + excused)':'Present ÷ (present + absent)'} · Counts are student visits across completed meetings.</p></section>
      ${report?'':chart(ui.filter)}
      <section class="card"><div class="spread"><h2>${kind}</h2><small>${ui.include?'Including':'Excluding'} excused</small></div>${detailTable(list,kind)}</section></div>`;
}
function audit() {
  const rows=db.audit.map(e=>[e.at,subject(db.sessions[e.session]).code,e.id==null?'Session':html(db.students[e.id].name),e.previous?e.previous.status:'—',e.action,html(e.reason||'—')]);
  for(let i=23;i>=0;i--)rows.push([db.time(600+Math.floor(i*.62)),'IT 203',html(db.students[i].name),'—','Present','Sample scan']);
  return head('Activity history','Sample events and changes made during this preview.')+
    `<section class="card">${table(['Time','Subject','Student','Before','After','Reason'],rows)}</section>`;
}
function syncView() {
  return head('Synchronization','This simulates connection changes in memory. Refreshing clears the sample queue.')+
    `<div class="stack"><section class="card stack"><div class="spread"><h2 class="flex">${icon(db.online?'wifi':'wifi-off')}${db.online?'Online':'Offline'} · Last sync ${db.lastSync}</h2>${btn('toggle',db.online?'Go offline':'Reconnect',db.online?'wifi-off':'wifi')}</div>
    <div class="actions"><span class="badge blue">${db.pending.length} pending</span><span class="badge green">${db.synced} synced</span><span class="badge orange">${db.failed} failed</span></div>
    <div class="actions">${btn('sync','Synchronize now','refresh-cw','btn primary')}${btn('fail','Simulate failure','circle-alert')}${btn('go:scan','Scan attendance','scan-line')}</div></section>
    <section class="card"><div class="spread"><h2>Pending changes</h2></div>${db.pending.length?table(['Event','Meeting','Student','Action','Time'],db.pending.map(e=>[e.event+1,subject(db.sessions[e.session]).code,e.id==null?'—':html(db.students[e.id].name),e.action,e.at])):empty('No changes waiting to sync.')}</section></div>`;
}
function settings() {
  return head('Settings','Preview values reset on refresh.')+
    `<div class="grid"><form id="settings" class="card stack"><h2>Class information</h2>
    ${[['profile','Administrator'],['institution','Institution'],['section','Program and section']].map(([id,label])=>`<label>${label}<input name="${id}" maxlength="48" required pattern=".*\S.*" value="${html(db[id])}"></label>`).join('')}
    <div class="actions"><button class="btn primary">Save preview</button></div></form>
    <section class="card stack" style="align-content:start"><h2>Device and history</h2>
    ${btn('go:sync','Synchronization','cloud-upload')}${btn('go:audit','Activity history','history')}
    <div class="note yellow">Fictional data only. This design has no account, secure storage, or cloud connection.</div></section></div>`;
}
function more() {
  return head('More')+`<div class="card navlist">${['sessions','qr','analytics','reports','settings'].map(x=>nav(x)).join('')}${btn('go:sync','Synchronization','cloud-upload')}${btn('go:audit','Activity history','history')}</div>`;
}

const views={home:dashboard,students,subjects,sessions,scan:scanner,roster,qr,analytics,reports:()=>analytics(true),sync:syncView,settings,more,audit};
function draw() {
  chrome();
  $('#main').innerHTML=views[ui.page]();
  document.body.classList.toggle('print-card',ui.page==='qr');
  document.title=$('h1').textContent+' · Attendify preview';
}
function go(page) {
  if (page==='scan') {
    const live=openMeetings();
    if (!live.length) return newSession();
    if (live.length>1) return dialog('Choose a live session',`<div class="stack">${live.map(s=>btn('scanner:'+s.id,subject(s).name+' · '+s.start,'scan-line')).join('')}</div>`);
    return startScan(live[0].id);
  }
  ui.page=page;
  ui.roster='All';
  draw();
  window.scrollTo(0,0);
  $('#main').focus({preventScroll:true});
}
function startScan(id) {
  ui.session=id;
  ui.result=null;
  const s=meeting();
  ui.chosen=s.roster.find(x=>!s.marks[x])??s.roster[0];
  ui.page='scan';
  draw();
  window.scrollTo(0,0);
}
let toastTimer;
function toast(text) {
  clearTimeout(toastTimer);
  $('#toast').textContent=text;
  toastTimer=setTimeout(()=>$('#toast').textContent='',3600);
}
const modal=$('#modal');
function dialog(title,body,save='',onSave=null) {
  modal.innerHTML=`<div class="spread"><h2 id="dialog-title">${title}</h2>${square('dismiss','Dismiss','x')}</div>
    <form id="form" class="stack">${body}<p class="error" role="alert"></p>
    ${save?`<div class="actions">${btn('dismiss','Cancel')}<button class="btn primary">${save}</button></div>`:''}</form>`;
  $('#form').onsubmit=e=>{
    e.preventDefault();
    const err=onSave?.(Object.fromEntries(new FormData(e.currentTarget)));
    if(err) $('#form .error').textContent=err;
    else modal.close();
  };
  modal.showModal();
}
function newSession(id=0) {
  dialog('New attendance session',`<label>Subject${select('pick','Choose subject',subjectOptions(id,false))}</label>
    <p>Today · December 17, 2026. The sample uses the subject’s scheduled hours.</p>
    <label>Start<select name="mode" class="select"><option value="now">Open now</option><option value="later">Keep scheduled</option></select></label>`,'Create session',data=>{
    const sub=Number($('#pick').value);
    if(today().some(s=>s.subject===sub&&s.status!=='Closed'))return 'There is already a live or scheduled meeting. Open it from Attendance sessions.';
    const s=db.make(sub,17,'Scheduled');
    if(data.mode==='now') db.open(s);
    ui.session=s.id;
    go('roster');
  });
}
const reasonField='<label>Reason<textarea name="reason" rows="3" required maxlength="250" placeholder="Explain this change"></textarea></label>';
function editMark(id) {
  const s=meeting();
  if(!s.roster.includes(id)) return toast('Choose a student on this roster first.');
  const choices=['Present','Excused'].concat(s.status==='Closed'?['Absent']:[]).filter(k=>k!==s.marks[id]?.status);
  dialog('Update attendance',person(db.students[id])+
    `<p>Current status · ${s.marks[id]?.status||'Unscanned'}</p><label>New status<select name="mark" class="select">${choices.map(k=>option(k,k,null)).join('')}</select></label>`+reasonField,'Save change',data=>{
    const err=db.edit(s,id,data.mark,data.reason);
    if(err)return err;
    ui.result=null;draw();toast('Attendance updated. Reason added to history.');
  });
}
document.addEventListener('click',e=>{
  const el=e.target.closest('[data-do]');
  if(!el)return;
  const [action,arg]=el.dataset.do.split(':'), id=Number(arg);
  if(modal.open)modal.close();
  switch(action) {
    case 'dismiss':break;
    case 'go':go(arg);break;
    case 'new':newSession();break;
    case 'meet':ui.session=id;go('roster');break;
    case 'scanner':startScan(id);break;
    case 'card':ui.student=id;go('qr');break;
    case 'print':window.print();break;
    case 'subject':{
      const sub=db.subjects[id];
      dialog(sub.name,`<p>${sub.code} · ${sub.start} – ${sub.end}</p>
        <div class="actions">${btn('history:'+id,'Attendance history','history')}${btn('create:'+id,'New session','plus')}</div>
        <h3>Enrolled students · ${sub.roster.length}</h3><div class="rows">${sub.roster.map(i=>`<div class="row">${person(db.students[i])}</div>`).join('')}</div>`);
      break;
    }
    case 'create':newSession(id);break;
    case 'history':ui.filter=id;ui.report='Session history';go('reports');break;
    case 'alerts':dialog('Notifications',`<p>${db.pending.length} changes waiting to sync · ${openMeetings().length} live sessions.</p>
      ${btn('go:sync','Check synchronization','cloud-upload')}${btn('go:sessions','View sessions','clipboard-check')}`);break;
    case 'add':dialog('Add a sample student',`<p>Use a fictional name and number. This preview does not save records after a refresh.</p>
      <label>Full name<input name="name" maxlength="48" placeholder="Robin Chan" required></label>
      <label>Student number<input name="number" maxlength="24" placeholder="26-1037" required></label>`,'Add student',data=>{
      const err=db.register(data.name,data.number);
      if(err)return err;
      go('students');toast('Added to the class. Existing rosters stay unchanged.');
    });break;
    case 'try':{
      const s=meeting(),st=db.students[ui.chosen];
      const problem=db.scan(s,ui.chosen);
      ui.result={tone:problem?'yellow':'green',body:`<b>${problem||'Recorded as PRESENT'}</b>
        ${st?`<p>${html(st.name)} · ${html(st.number)}</p>`:''}<p>${subject(s).name} · ${dayName(s.day)} ${problem?'':s.marks[ui.chosen].at}</p>`};
      draw();$('#result').scrollIntoView({block:'nearest'});break;
    }
    case 'manual':editMark(ui.chosen);break;
    case 'edit':editMark(id);break;
    case 'start':db.open(meeting());draw();toast('Session open. Roster captured.');break;
    case 'close':{
      const s=meeting(),n=db.counts(s);
      dialog('Close this session?',`<p>${subject(s).name} · ${dayName(s.day)}</p>
        <div class="note yellow">${n.Waiting} unscanned students will be marked absent.</div><p>${n.Present} present and ${n.Excused} excused will stay unchanged.</p>`,'Close session',()=>{
        db.close(s);go('roster');toast('Session closed. Analytics updated.');
      });break;
    }
    case 'reopen':dialog('Reopen session?',`<p>Automatic absences will return to unscanned. Manual changes stay in place. This session will leave final reports until it closes again.</p>`+reasonField,'Reopen session',d=>{
      if(!db.open(meeting(),d.reason))return 'A reason is required.';
      go('roster');
    });break;
    case 'toggle':db.online=!db.online;if(db.online)db.sync();draw();break;
    case 'sync':case 'fail':{
      if(!db.pending.length) return toast('No changes waiting. Simulate a scan first.');
      const ok=db.sync(action==='fail');
      draw();toast(ok?'Sample changes synced.':'Changes kept on this device. Retry when online.');break;
    }
  }
});
document.addEventListener('change',e=>{
  const {id,value}=e.target;
  if(id==='chosen'){ui.chosen=Number(value);return;}
  if(id==='trend')ui[ui.page==='analytics'?'filter':'trend']=Number(value);
  else if(['filter','student'].includes(id))ui[id]=Number(value);
  else if(id==='include')ui.include=value==='1';
  else if(['roster','report'].includes(id))ui[id]=value;
  else return;
  draw();$('#'+id)?.focus({preventScroll:true});
});
document.addEventListener('input',e=>{
  if(e.target.id==='search')$('#matches').innerHTML=studentRows(e.target.value.trim());
});
document.addEventListener('submit',e=>{
  if(e.target.id!=='settings')return;
  e.preventDefault();
  for(const [key,value] of new FormData(e.target))db[key]=value.trim();
  draw();toast('Preview settings updated.');
});
draw();
