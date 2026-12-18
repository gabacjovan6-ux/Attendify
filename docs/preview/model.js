// Phase 1 interaction model. No network, real identities, camera, or durable data.
'use strict';
function classroom() {
  const names = [
    'Amara Flores','Luis Dela Cruz','Mika Santos','Eli Navarro','Clara Reyes','Noel Ong',
    'Isa Ramos','Leo Pascual','Ivy Gomez','Marco Lim','Nina Rivera','Ari Mercado',
    'Kian Mendoza','Ava Sy','Mara Aquino','Nico Garcia','Ria Castillo','Ben Lopez',
    'Gio Santiago','Maya Cruz','Theo Valdez','Lia Diaz','Rafael Tan','Sofia Velasco',
    'Kai Domingo','Jana Lee','Cleo Torres','Sam Villanueva','Leah Chua','Jake Alba',
    'Aya Padilla','Max Bautista','Jo Vega','Zia Garcia','Paolo Medina','Alix Silva'
  ];
  const students = names.map((name, id) => ({id, name, number: '26-' + (1001 + id)}));
  const subjects = [
    ['IT 203','Database Management','database','blue','10:00 AM','11:30 AM'],
    ['IT 206','Computer Networking','network','purple','8:00 AM','9:30 AM'],
    ['IT 205','Web Development','globe','orange','1:00 PM','2:30 PM'],
    ['IT 202','Object-Oriented Programming','braces','green','3:00 PM','4:30 PM'],
    ['IT 204','Data Structures and Algorithms','layers','blue','9:00 AM','10:30 AM']
  ].map(([code,name,icon,tone,start,end],id) => ({
    id, code, name, icon, tone, start, end,
    roster: students.filter(s => s.id < [35,36,34,35,36][id]).map(s => s.id)
  }));
  const state = {
    students, subjects, sessions: [], pending: [], audit: [], online: true,
    synced: 0, failed: 0, lastSync: '10:13 AM', profile: 'Alex Garcia',
    institution: 'Northlake College', section: 'BSIT 2-A', clock: 615
  };
  const time = minutes => `${Math.floor(minutes/60)%12 || 12}:${String(minutes%60).padStart(2,'0')} ${minutes>=720?'PM':'AM'}`;
  function make(subject, day, status, start, end) {
    const meeting = {id: state.sessions.length, subject, day, status,
      start: start || subjects[subject].start, end: end || subjects[subject].end,
      roster: status === 'Scheduled' ? [] : [...subjects[subject].roster], marks: {}};
    state.sessions.push(meeting);
    return meeting;
  }
  [4,7,3,5,2,6,4,3,5,2].forEach((missing, i) => {
    const s = make([0,1,3,2,4,0,3,2,4,1][i], [3,4,7,8,9,10,11,14,15,17][i], 'Closed');
    s.roster.forEach((id,j) => {
      const pos = (j+5*i)%s.roster.length;
      const status = pos < missing ? 'Absent' : pos === missing ? 'Excused' : 'Present';
      s.marks[id] = {status, at: status === 'Present' ? s.start : s.end, source: status === 'Absent' ? 'closure' : 'sample'};
    });
  });
  const live = make(0,17,'Open');
  live.roster.slice(0,24).forEach((id, i) => {
    live.marks[id] = {status:'Present', at:time(600+Math.floor(i*0.62)), source:'scan'};
  });
  make(2,17,'Scheduled');
  function record(s, action, id, reason='', previous=null) {
    const item = {event:state.audit.length, session:s.id, action, id, reason, previous, at:time(state.clock++)};
    state.audit.unshift(item);
    state.pending.push(item);
    return item;
  }
  function counts(s) {
    const n = {Present:0, Absent:0, Excused:0, Waiting:0};
    for (const id of s.roster) n[s.marks[id]?.status || 'Waiting']++;
    return n;
  }
  function scan(s,id) {
    if (s.status !== 'Open') return 'Open a session first.';
    if (id === -1) return 'Invalid QR code. Try an Attendify card.';
    if (!students[id]) return 'Student not found on this device. Check sync status.';
    if (!s.roster.includes(id)) return 'Student is not enrolled in this session.';
    const previous = s.marks[id];
    if (previous) return previous.status === 'Present' ?
      'Already recorded as PRESENT. Original time ' + previous.at + '.' :
      'Marked ' + previous.status + '. Use a correction to change it.';
    const event = record(s,'Present',id);
    s.marks[id] = {status:'Present', at:event.at, source:'scan'};
    return '';
  }
  function edit(s,id,status,reason) {
    if (!reason.trim()) return 'Enter a reason for this change.';
    if (!s.roster.includes(id) || s.status === 'Scheduled') return 'Student is outside the session roster.';
    if (!['Present','Excused','Absent'].includes(status) ||
        (status === 'Absent' && s.status !== 'Closed')) return 'Absence is available after closure.';
    if (s.marks[id]?.status === status) return 'Choose a different status.';
    const event = record(s,status,id,reason.trim(),s.marks[id]);
    s.marks[id] = {status,at:event.at,source:'manual'};
    return '';
  }
  function close(s) {
    if (s.status !== 'Open') return false;
    const event = record(s,'Closed');
    for (const id of s.roster) {
      if (!s.marks[id]) s.marks[id] = {status:'Absent', at:event.at, source:'closure'};
    }
    s.status = 'Closed';
    s.closedAt = event.at;
    return true;
  }
  function open(s,reason='') {
    if (s.status === 'Open' || (s.status === 'Closed' && !reason.trim())) return false;
    if (s.status === 'Scheduled') s.roster = [...subjects[s.subject].roster];
    else {
      for (const id of s.roster) if (s.marks[id]?.source === 'closure') delete s.marks[id];
    }
    record(s,s.status === 'Closed' ? 'Reopened' : 'Opened',undefined,reason.trim());
    s.status = 'Open';
    delete s.closedAt;
    return true;
  }
  function totals(sessions,student=null) {
    const t = {Present:0,Absent:0,Excused:0,completed:0};
    for (const s of sessions) {
      if (s.status !== 'Closed' || (student != null && !s.roster.includes(student))) continue;
      t.completed++;
      for (const id of s.roster) if (student == null || id === student) t[s.marks[id].status]++;
    }
    return t;
  }
  function rate(t,include=false) {
    const denominator = t.Present + t.Absent + (include ? t.Excused : 0);
    return denominator ? 100*t.Present/denominator : null;
  }
  function sync(fail=false) {
    if (!state.online) return false;
    if (fail) { state.failed = state.pending.length; return false; }
    state.synced += state.pending.length;
    state.pending.length = 0;
    state.failed = 0;
    state.lastSync = time(state.clock);
    return true;
  }
  function register(name,number) {
    if (!name.trim() || !number.trim()) return 'Name and number are required.';
    if (students.some(s => s.number.toUpperCase() === number.trim().toUpperCase())) return 'Student number already in use.';
    students.push({id:students.length,name:name.trim(),number:number.trim()});
    return '';
  }
  return Object.assign(state,{time,make,counts,scan,edit,open,close,totals,rate,sync,register});
}
