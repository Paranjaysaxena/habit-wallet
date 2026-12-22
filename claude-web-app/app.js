/* Habit Wallet screens. Data comes from Store (the person's Google Sheet); rules come from Logic. */
{
const L = Logic, $ = id => document.getElementById(id);
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const ls = { get: k => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } }, set: (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); } catch {} } };
const HABIT_COLORS = ['#7C5CFF', '#5B8DEF', '#22B8CF', '#20C997', '#51CF66', '#FCC419', '#FF922B', '#FF6B6B', '#F06595', '#CC5DE8', '#A9784F', '#868E96'];
const CAT_COLORS = ['#338CED', '#E76624', '#00A888', '#D28E05', '#E24D8B', '#0AAC23', '#9887EF', '#EB6263', '#8A8F98'];
const SUGGEST = [['🧘', 'Meditate 10 min'], ['💧', 'Drink 8 glasses of water'], ['📚', 'Read 20 pages'], ['🏋️', 'Gym workout'], ['🏃', 'Go for a run'], ['🚶', 'Walk 10k steps'], ['📵', 'No phone after 10 pm'], ['🥗', 'Eat a healthy meal'], ['😴', 'Sleep by 11 pm'], ['✍️', 'Write a journal entry'], ['🎸', 'Practise guitar'], ['🚭', 'No smoking']];
const EMOJI = '🧘 💧 📚 🏋️ 🏃 🚶 🚴 🏊 🧗 ⚽ 🏀 🎾 🥗 🍎 🥦 🍳 🚫 📵 🚭 🍺 🍬 ☕ 😴 🛏️ 🌅 🌙 ✍️ 📝 📖 🎓 💻 🧠 🎯 📈 💰 🪙 💸 🧾 🎸 🎹 🎨 📷 🎮 🧩 🌱 🪴 🧹 🧺 🍽️ 🦷 🧴 💊 🩺 ❤️ 🙏 😊 🤝 📞 👪 🐶 🌍 ♻️ 🚰 🧊 ⏰ ✅ ⭐ 🔥 💪 🏆 🎉 🛍️ 🍔 🎬 🚕 📱 💡 🎁 ✈️ 🍿'.split(' ');
const ICON = {
  edit: '<svg viewBox="0 0 24 24"><path d="M4 20h4L19 9l-4-4L4 16z"/><path d="m14 6 4 4"/></svg>',
  x: '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6 6 18"/></svg>',
  up: '<svg viewBox="0 0 24 24"><path d="m6 15 6-6 6 6"/></svg>', down: '<svg viewBox="0 0 24 24"><path d="m6 9 6 6 6-6"/></svg>',
  left: '<svg viewBox="0 0 24 24"><path d="m15 6-6 6 6 6"/></svg>', right: '<svg viewBox="0 0 24 24"><path d="m9 6 6 6-6 6"/></svg>',
  ext: '<svg viewBox="0 0 24 24"><path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/></svg>',
  check: '<svg viewBox="0 0 24 24"><path d="m5 12 5 5 9-10"/></svg>', cross: '<svg viewBox="0 0 24 24"><path d="M7 7l10 10M17 7 7 17"/></svg>'
};

/* ---------- state ---------- */
let D = null, M = null, dlg = null, toastT = 0;
const S = { tab: ls.get('hw-tab') || 'today', day: L.today(), range: ls.get('hw-range') || '30', wtab: 'activity', wfilter: 'all', wmonth: L.monthStart(L.today()), wdays: 30, calMonth: null };

function model() {
  const t = L.today();
  const habits = Object.values(D.habits).map(h => ({ ...h, rules: h.rules.map(r => ({ ...r })), done: new Set() }));
  const by = Object.fromEntries(habits.map(h => [h.id, h]));
  for (const c of Object.values(D.checkins)) by[c.h]?.done.add(c.d);
  const data = { habits, spends: Object.values(D.spends), cats: Object.values(D.cats), sick: new Set(Object.keys(D.sick)), settings: D.settings };
  const led = L.ledger(data, t);
  const active = habits.filter(h => !h.archived).sort((a, b) => a.order - b.order || a.name.localeCompare(b.name));
  return { t, data, by, led, active, archived: habits.filter(h => h.archived), sum: L.summary(data, led, t, L.monthStart(t), t), cur: D.settings.currency, cat: Object.fromEntries(data.cats.map(c => [c.id, c])) };
}
const $m = (v, signed) => L.money(v, M.cur, signed);
const dayName = k => k === M.t ? 'Today' : k === L.add(M.t, -1) ? 'Yesterday' : k === L.add(M.t, 1) ? 'Tomorrow' : L.fmt(k, { weekday: 'long' });
function toast(msg, undo) {
  const el = $('toast'); clearTimeout(toastT);
  el.innerHTML = `<span>${esc(msg)}</span>${undo ? '<button data-act="undo">Undo</button>' : ''}`; el.hidden = false; el._undo = undo;
  toastT = setTimeout(() => el.hidden = true, undo ? 6000 : 3200);
}

/* ---------- gate and status strip ---------- */
function status(st) {
  const g = $('gate'), app = $('app'), stp = $('strip');
  const ready = st.phase === 'ready';
  app.classList.toggle('gated', !ready); g.hidden = ready;
  if (!ready) {
    const coin = spin => `<div class="coin">🪙${spin ? '<span class="spin" aria-hidden="true"></span>' : ''}</div>`;
    const bar = p => `<div class="prog" role="progressbar" aria-valuemin="0" aria-valuemax="100" aria-valuenow="${Math.round(p * 100)}"><s style="width:${Math.round(p * 100)}%"></s></div>`;
    const err = e => e ? `<div class="err" role="alert"><b>${esc(e.title)}</b><br>${esc(e.text)}${e.detail ? `<br><span class="mut sm">${esc(e.detail)}</span>` : ''}</div>` : '';
    let h = '';
    if (st.phase === 'unavailable') h = `${coin()}<h1>Habit Wallet</h1><p>This app keeps your habits and wallet in your own Google Sheet, through Claude’s Google Sheets and Google Drive connectors.</p><p class="mut">Open it in Claude while you’re signed in, and allow Google Sheets and Google Drive when asked.</p><a class="btn alt" href="${esc(Store.templateUrl)}" target="_blank" rel="noopener">See the sheet template</a>`;
    else if (st.phase === 'welcome') h = `${coin()}<h1>Habit Wallet</h1><p class="mut">Earn pretend cash for every habit you keep. Your data lives in a Google Sheet in your own Drive.</p>${err(st.error)}
      <div class="opts"><div class="opt"><h3>Start fresh</h3><p class="mut sm">Copies the Habit Wallet template into your Google Drive. Only you can see your copy.</p><button class="btn wide" data-act="create">Make my sheet</button></div>
      <div class="opt"><h3>Use a sheet I already have</h3><form id="useform"><input id="sheetlink" placeholder="Paste the Google Sheet link" aria-label="Google Sheet link" autocomplete="off"><button class="btn alt">Use this sheet</button></form></div></div>
      <a class="btn ghost" href="${esc(Store.templateUrl)}" target="_blank" rel="noopener">View the public template</a>`;
    else if (st.phase === 'setup') h = `${coin(true)}<h1>Setting up</h1><p>${esc(st.step)}…</p>${bar(st.progress)}<p class="mut sm">Keep this open. It takes about half a minute.</p>`;
    else if (st.phase === 'error') h = `${coin()}<h1>Habit Wallet</h1>${err(st.error)}<div class="row wrap" style="justify-content:center"><button class="btn" data-act="retry">Try again</button>${st.error?.act === 'choose' || st.error?.code === 'notours' ? '<button class="btn alt" data-act="choose">Use a different sheet</button>' : ''}${Store.url ? `<a class="btn ghost" href="${esc(Store.url)}" target="_blank" rel="noopener">Open the sheet</a>` : ''}</div>`;
    else h = `${coin(true)}<h1>Habit Wallet</h1><p class="mut">${esc(st.step || 'Opening your wallet')}…</p>${st.phase === 'loading' ? bar(st.progress || .1) : ''}`;
    g.innerHTML = `<div class="gin">${h}</div>`;
  }
  let s = '', bad = false;
  if (ready) {
    if (st.error) { bad = true; s = `<span>${esc(st.error.title)}. Showing your saved copy.</span><button data-act="retry">Try again</button>`; }
    else if (st.saveError) { bad = true; s = `<span>Couldn’t save: ${esc(st.saveError.title.toLowerCase())}. Your changes are kept on this device.</span><button data-act="retry">Retry</button>`; }
    else if (navigator.onLine === false) { bad = true; s = 'You’re offline. Changes will save when you’re back.'; }
    else if (st.saving) s = '<span class="spin" aria-hidden="true"></span> Saving to your sheet…';
    else if (!st.loadedAt) s = '<span class="spin" aria-hidden="true"></span> Showing your saved copy while your sheet loads…';
  }
  stp.innerHTML = s; stp.hidden = !s; stp.classList.toggle('bad', bad);
}

/* ---------- small pieces ---------- */
function ring(v, size, stroke, color, label) {
  const r = (size - stroke) / 2, c = 2 * Math.PI * r;
  return `<div class="ring" style="width:${size}px;height:${size}px"><svg width="${size}" height="${size}" aria-hidden="true"><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="var(--sf2)" stroke-width="${stroke}"/><circle cx="${size / 2}" cy="${size / 2}" r="${r}" fill="none" stroke="${color}" stroke-width="${stroke}" stroke-linecap="round" stroke-dasharray="${c * Math.min(v, 1)} ${c}"/></svg>${label ? `<b style="font-size:${size > 50 ? 15 : 12}px">${esc(label)}</b>` : ''}</div>`;
}
const av = (h, cls = '') => `<span class="av ${cls}" style="--hc:${esc(h.color)}">${esc(h.emoji)}</span>`;
const sw = (id, title, sub, on) => `<label class="sw" for="${id}"><span><b>${esc(title)}</b><small id="${id}-s">${esc(sub)}</small></span><input type="checkbox" id="${id}" ${on ? 'checked' : ''}></label>`;

/* ---------- today ---------- */
function renderToday() {
  const t = M.t, k = S.day, sick = M.data.sick, isSick = sick.has(k), ws = L.weekStart(k, D.settings.weekStart);
  const week = L.range(ws, L.add(ws, 6)).map(d => {
    const p = L.dayProgress(M.active, d, sick);
    return `<button data-act="day" data-v="${d}" aria-pressed="${d === k}" aria-label="${esc(L.fmt(d, { weekday: 'long', day: 'numeric', month: 'long' }))}">${L.WD[L.wd(d) - 1][0]}${ring(p.rate, 38, 3.5, d === k ? '#fff' : 'var(--acc)', L.toDate(d).getUTCDate())}${sick.has(d) ? '<span class="badge" aria-label="sick day">🤒</span>' : ''}</button>`;
  }).join('');
  const due = M.active.filter(h => L.scheduled(h, k)), offd = M.active.filter(h => !L.scheduled(h, k));
  let done = 0, earned = 0, lost = 0, stake = 0, exc = 0;
  for (const h of due) { const st = L.status(h, k, t, sick), r = L.ruleOn(h, k); if (st === 'done') { done++; earned += r.amount; } else if (st === 'excused') exc++; else if (st === 'missed') { if (r.deduct) lost += r.amount; } else stake += r.amount; }
  const total = due.length - exc, rate = isSick ? (due.length ? done / due.length : 0) : total ? done / total : 0, all = !isSick && total > 0 && done === total, fut = k > t;
  const title = !due.length ? 'Nothing planned' : isSick ? 'Sick day 🤒' : fut ? `${total} ${total === 1 ? 'habit' : 'habits'} planned` : all ? 'All done! 🎉' : `${done} of ${total} done`;
  const tile = h => {
    const st = L.status(h, k, t, sick), r = L.ruleOn(h, k), s = L.habitStats(h, t, sick), can = k <= t;
    const sub = st === 'done' ? `<span class="earn">${$m(r.amount, true)}</span>` : st === 'missed' ? (r.deduct && r.amount ? `<span class="miss">${$m(-r.amount)}</span>` : 'Missed') : st === 'excused' ? 'Excused · sick day' : r.amount ? (r.deduct ? `${$m(r.amount)} at stake` : `${$m(r.amount, true)} if done`) : '';
    return `<div class="tile ${st === 'done' ? 'done' : ''}" style="--hc:${esc(h.color)}" ><button class="tmain" data-act="detail" data-v="${esc(h.id)}">${av(h)}<span><b>${esc(h.name)}</b><small><span>🔥 ${s.streak}</span>${sub ? `<span>${sub}</span>` : ''}</small></span></button>
      <button class="chk ${st === 'done' ? 'on' : st === 'missed' ? 'x' : ''}" data-act="tick" data-v="${esc(h.id)}" aria-pressed="${st === 'done'}" aria-disabled="${!can}" aria-label="${st === 'done' ? 'Mark not done' : 'Mark done'}: ${esc(h.name)}">${st === 'missed' ? ICON.cross : ICON.check}</button></div>`;
  };
  const offTile = h => { const why = h.start > k ? `Starts ${L.fmt(h.start, { weekday: 'short', day: 'numeric', month: 'short' })}` : L.scheduleLabel(L.current(h).days);
    return `<div class="tile off" style="--hc:${esc(h.color)}" ><button class="tmain" data-act="detail" data-v="${esc(h.id)}">${av(h)}<span><b>${esc(h.name)}</b><small>${esc(why)}</small></span></button><button class="ib" data-act="edit" data-v="${esc(h.id)}" aria-label="Edit ${esc(h.name)}">${ICON.edit}</button></div>`; };
  $('v-today').innerHTML = `
    <div class="top"><div><h1>${esc(dayName(k))}</h1><p class="mut">${esc(L.fmt(k, { weekday: 'short', day: 'numeric', month: 'long' }))}</p></div><button class="chip" data-act="tab" data-v="wallet" aria-label="Wallet balance">👛 <span class="${M.sum.balance < 0 ? 'miss' : ''}">${$m(M.sum.balance)}</span></button></div>
    <div class="row sp"><b>${esc(L.fmt(ws, { month: 'long', year: 'numeric' }))}</b><div class="row" style="gap:2px">${k !== t ? '<button class="btn ghost" data-act="day" data-v="' + t + '">Today</button>' : ''}<button class="ib" data-act="week" data-v="-7" aria-label="Previous week">${ICON.left}</button><button class="ib" data-act="week" data-v="7" aria-label="Next week">${ICON.right}</button></div></div>
    <div class="week">${week}</div>
    ${M.active.length ? `<div class="card" style="margin-top:14px"><div class="sum">${ring(rate, 68, 7, all ? 'var(--earn)' : 'var(--acc)', Math.round(rate * 100) + '%')}<div><h2>${esc(title)}</h2><div class="pills">
      ${due.length && !fut && (earned || (!lost && !stake)) ? `<span class="earn">${$m(earned, true)} earned</span>` : ''}${stake ? `<span class="mut">${$m(stake)} to earn</span>` : ''}${lost ? `<span class="miss">${$m(-lost)} lost</span>` : ''}${isSick && exc ? `<span class="mut">${exc} excused</span>` : ''}</div></div></div>
      <div class="sick"><span aria-hidden="true">🤒</span><span class="grow">${isSick ? 'Misses won’t cost cash or break streaks' : due.length ? 'Not feeling well?' : 'A free day'}</span><button class="btn ghost" data-act="sick" style="min-height:40px">${isSick ? 'Undo' : 'Mark sick day'}</button></div></div>` : ''}
    <div id="tiles">${due.map(tile).join('')}</div>
    ${!M.active.length ? `<div class="empty"><span class="av">🌱</span><h2>Start your first habit</h2><p class="mut">Give it an emoji and a cash amount. Every day you do it, the cash goes in your wallet.</p><button class="btn" data-act="new">Add a habit</button></div>`
      : !due.length ? `<div class="empty"><p class="mut">No habits are planned for this day. Enjoy it!</p></div>` : ''}
    ${offd.length ? `<p class="label">NOT SCHEDULED ON THIS DAY</p>${offd.map(offTile).join('')}` : ''}`;
}

/* ---------- stats ---------- */
function renderStats() {
  const t = M.t, sick = M.data.sick, hs = M.active;
  const first = M.data.habits.reduce((m, h) => h.start < m ? h.start : m, t);
  const from = S.range === 'all' ? first : L.add(t, -(+S.range - 1));
  const rt = L.rates(hs, from, t, sick), prog = L.range(from, t).map(k => L.dayProgress(hs, k, sick));
  const perfect = prog.filter(p => p.sched && p.done === p.sched).length;
  const longest = Math.max(0, ...hs.map(h => L.habitStats(h, t, sick).streak));
  let net = 0; for (const e of M.led) if (e.kind !== 'spend' && e.day >= from) net += e.amount;
  const sd = Object.keys(D.sick).filter(k => k >= from && k <= t).length;
  const show = prog.slice(-Math.min(prog.length, 90));
  const lead = hs.map(h => ({ h, s: L.habitStats(h, t, sick, from) })).sort((a, b) => b.s.rate - a.s.rate);
  const order = D.settings.weekStart === 7 ? [6, 0, 1, 2, 3, 4, 5] : [0, 1, 2, 3, 4, 5, 6];
  const tiles = [['🎯', Math.round(rt.overall * 100) + '%', 'Completion rate'], ['✅', rt.checkins, 'Check-ins'], ['🔥', longest, 'Longest active streak'], ['⭐', perfect, 'Perfect days']];
  $('v-stats').innerHTML = `<h1 style="margin-bottom:14px">Statistics</h1>
    <div class="seg" role="group" aria-label="Period">${[['7', '7D'], ['30', '30D'], ['90', '90D'], ['all', 'All']].map(([v, l]) => `<button data-act="range" data-v="${v}" aria-pressed="${S.range === v}">${l}</button>`).join('')}</div>
    ${!hs.length ? '<div class="empty"><span class="av">📊</span><h2>No stats yet</h2><p class="mut">Add a habit and tick it off. Your streaks and charts show up here.</p></div>' : `
    <div class="grid2" style="margin-top:14px">${tiles.map(([e, n, l]) => `<div class="st"><span aria-hidden="true">${e}</span><span class="num">${esc(n)}</span><small>${l}</small></div>`).join('')}</div>
    <div class="card row sp" style="margin-top:10px"><span><b>💰 Net cash from habits</b><br><small class="mut">Earned minus missed in this period</small></span><b class="${net < 0 ? 'miss' : 'earn'}" style="font-size:18px">${$m(net, true)}</b></div>
    ${sd ? `<div class="card row sp" style="margin-top:10px"><span><b>🤒 Sick days</b><br><small class="mut">Excused: no cash lost, streaks kept</small></span><b style="font-size:18px">${sd}</b></div>` : ''}
    <div class="sec"><h2>Daily completion</h2><div class="card"><div class="bars" role="img" aria-label="Share of habits done each day">${show.map(p => `<i class="${p.sched ? '' : 'z'}" style="height:${Math.max(2, p.rate * 100)}%" title="${esc(L.fmt(p.day, { day: 'numeric', month: 'short' }))}: ${p.done} of ${p.sched}"></i>`).join('')}</div><div class="axis"><span>${esc(L.fmt(show[0].day, { day: 'numeric', month: 'short' }))}</span><span>Today</span></div></div></div>
    <div class="sec"><h2>Consistency</h2><div class="card">${heat(L.add(L.weekStart(t, D.settings.weekStart), -7 * 17), t, k => { const p = L.dayProgress(hs, k, sick); return p.sched ? p.rate : null; })}</div></div>
    <div class="sec"><h2>Best weekdays</h2><div class="card">${order.map(i => `<div class="hb"><span>${L.WD[i]}</span><u><s style="width:${Math.round(rt.weekday[i] * 100)}%"></s></u><em>${Math.round(rt.weekday[i] * 100)}%</em></div>`).join('')}</div></div>
    <div class="sec"><h2>Habit leaderboard</h2><div class="card" style="padding:6px 16px">${lead.map(({ h, s }) => `<button class="lead" style="width:100%;text-align:left" data-act="detail" data-v="${esc(h.id)}">${av(h)}<span><b>${esc(h.name)}</b><br><small class="mut">🔥 ${s.streak} · best ${s.best}</small></span><b>${Math.round(s.rate * 100)}%</b></button>`).join('')}</div></div>`}`;
}
function heat(from, to, val, color = 'var(--acc)') {
  const cells = L.range(from, to).map(k => { const v = val(k); return `<i title="${esc(L.fmt(k, { day: 'numeric', month: 'short' }))}" style="${v == null ? '' : v === 'miss' ? 'background:color-mix(in srgb,var(--miss) 35%,transparent)' : v === 'sick' ? 'background:var(--line)' : `background:color-mix(in srgb,${color} ${Math.round(15 + v * 85)}%,var(--sf2))`}"></i>`; });
  return `<div class="heat" role="img" aria-label="Consistency map, darker is more done">${cells.join('')}</div><div class="axis"><span>${esc(L.fmt(from, { month: 'short', day: 'numeric' }))}</span><span>Today</span></div>`;
}

/* ---------- wallet ---------- */
function renderWallet() {
  const t = M.t, s = M.sum;
  let body = '';
  if (S.wtab === 'activity') {
    const f = S.wfilter, ents = M.led.filter(e => f === 'all' || (f === 'spend' ? e.kind === 'spend' : e.kind === f));
    const days = [...new Set(ents.map(e => e.day))], shown = days.slice(0, S.wdays), groups = {};
    for (const e of ents) if (shown.includes(e.day)) (groups[e.day] ||= []).push(e);
    body = `<div class="chips" role="group" aria-label="Filter">${[['all', 'All'], ['earned', 'Earned'], ['missed', 'Missed'], ['spend', 'Spends']].map(([v, l]) => `<button data-act="wfilter" data-v="${v}" aria-pressed="${f === v}">${l}</button>`).join('')}</div>
      <div id="activity">${shown.map(d => { const g = groups[d], net = g.reduce((n, e) => n + e.amount, 0);
        return `<div class="dayh"><span>${esc(d === t ? 'Today' : d === L.add(t, -1) ? 'Yesterday' : L.fmt(d, { weekday: 'short', day: 'numeric', month: 'short' }))}</span><span class="${net < 0 ? 'miss' : 'earn'}">${$m(net, true)}</span></div>` + g.map(entry).join(''); }).join('')}</div>
      ${!ents.length ? `<div class="empty"><span class="av">🧾</span><h2>Nothing here yet</h2><p class="mut">${f === 'spend' ? 'Log a spend when you treat yourself in real life.' : 'Tick off a habit and the cash shows up here.'}</p></div>` : ''}
      ${days.length > shown.length ? `<button class="btn alt wide" style="margin-top:14px" data-act="more">Show older activity</button>` : ''}`;
  } else {
    const m = S.wmonth, me = L.monthEnd(m), end = me < t ? me : t, bc = L.byCategory(M.data, m, me), tot = Object.values(bc).reduce((a, b) => a + b, 0);
    const parts = Object.entries(bc).sort((a, b) => b[1] - a[1]).map(([id, v]) => ({ c: M.cat[id] || { name: 'Other', emoji: '💡', color: '#8A8F98' }, v }));
    let off = 0; const R = 52, C = 2 * Math.PI * R;
    const arcs = parts.map(p => { const len = C * p.v / tot, a = `<circle cx="70" cy="70" r="${R}" fill="none" stroke="${esc(p.c.color)}" stroke-width="20" stroke-dasharray="${Math.max(len - 2, .5)} ${C}" stroke-dashoffset="${-off}"/>`; off += len; return a; }).join('');
    const big = M.data.spends.filter(x => x.date >= m && x.date <= me).sort((a, b) => b.amount - a.amount).slice(0, 5);
    const ser = m <= t ? L.balanceSeries(M.data, M.led, m, end) : [];
    const months = Array.from({ length: 6 }, (_, i) => L.addMonths(m, i - 5)).map(a => { const z = L.summary(M.data, M.led, t, a, L.monthEnd(a)); return { a, e: z.earned, o: z.missed + z.spent }; });
    const mx = Math.max(1, ...months.map(x => Math.max(x.e, x.o)));
    body = `<div class="row sp" style="margin:6px 0 4px"><button class="ib" data-act="wmonth" data-v="-1" aria-label="Previous month">${ICON.left}</button><b>${esc(L.fmt(m, { month: 'long', year: 'numeric' }))}</b><button class="ib" data-act="wmonth" data-v="1" aria-label="Next month" ${m >= L.monthStart(t) ? 'disabled style="opacity:.3"' : ''}>${ICON.right}</button></div>
      <div class="sec" style="margin-top:8px"><h2>Where your cash went</h2><div class="card">${tot ? `<div class="donut"><svg viewBox="0 0 140 140" role="img" aria-label="Spending by category"><g transform="rotate(-90 70 70)">${arcs}</g><text x="70" y="64" text-anchor="middle" font-size="11" fill="var(--mut)">Spent</text><text x="70" y="84" text-anchor="middle" font-size="17" font-weight="800" fill="var(--ink)">${esc($m(tot))}</text></svg>
        <div class="leg">${parts.map(p => `<i style="background:${esc(p.c.color)}"></i><span>${esc(p.c.emoji)}</span><span>${esc(p.c.name)}</span><span class="p">${Math.round(p.v / tot * 100)}%</span><span class="v">${esc($m(p.v))}</span>`).join('')}</div></div>` : '<p class="mut">No spends this month.</p>'}</div></div>
      ${big.length ? `<div class="sec"><h2>Biggest spends</h2>${big.map(x => entry({ day: x.date, kind: 'spend', amount: -x.amount, spend: x })).join('')}</div>` : ''}
      ${ser.length > 1 ? `<div class="sec"><h2>Balance trend</h2><div class="card">${line(ser)}</div></div>` : ''}
      <div class="sec"><h2>Monthly cash flow</h2><div class="card"><div class="flow">${months.map(x => `<div class="m"><span class="mut">${esc(L.fmt(x.a, { month: 'short' }))}</span><div><u style="width:${x.e / mx * 100}%;background:var(--earn)" title="Earned ${esc($m(x.e))}"></u><u style="width:${x.o / mx * 100}%;background:var(--miss)" title="Missed and spent ${esc($m(x.o))}"></u></div></div>`).join('')}</div>
        <div class="row" style="gap:16px;margin-top:10px;font-size:13px"><span><i style="display:inline-block;width:10px;height:10px;border-radius:50%;background:var(--earn)"></i> Earned</span><span><i style="display:inline-block;width:10px;height:10px;border-radius:50%;background:var(--miss)"></i> Missed and spent</span></div></div></div>`;
  }
  $('v-wallet').innerHTML = `<h1 style="margin-bottom:14px">Wallet</h1>
    <div class="bal"><span style="opacity:.85;font-weight:600">Virtual balance</span><div class="big">${esc($m(s.balance))}</div><span style="opacity:.85;font-size:14px">${s.pending ? `${esc($m(s.pending))} still to earn today` : 'Nothing left to earn today'}</span>
      <div class="trio"><span>Earned<b>${esc($m(s.earned, true))}</b></span><span>Missed<b>${esc($m(-s.missed))}</b></span><span>Spent<b>${esc($m(-s.spent))}</b></span></div><p style="text-align:center;font-size:12px;opacity:.75;margin-top:8px">This month</p></div>
    <div class="seg" style="margin-top:16px" role="group" aria-label="Wallet view"><button data-act="wtab" data-v="activity" aria-pressed="${S.wtab === 'activity'}">Activity</button><button data-act="wtab" data-v="insights" aria-pressed="${S.wtab === 'insights'}">Insights</button></div>${body}`;
}
function entry(e) {
  if (e.kind === 'spend') { const c = M.cat[e.spend.cat] || { emoji: '💡', color: '#8A8F98', name: 'Other' };
    return `<button class="ent" data-act="spend" data-v="${esc(e.spend.id)}">${av(c)}<span><b>${esc(e.spend.note || c.name)}</b><small>${esc(c.name)}${e.spend.note ? '' : ' · spend'}</small></span><em class="miss">${esc($m(e.amount))}</em></button>`; }
  return `<button class="ent" data-act="detail" data-v="${esc(e.habit.id)}">${av(e.habit)}<span><b>${esc(e.habit.name)}</b><small>${e.kind === 'earned' ? 'Habit done' : 'Missed'}</small></span><em class="${e.amount < 0 ? 'miss' : 'earn'}">${esc($m(e.amount, true))}</em></button>`;
}
function line(ser) {
  const W = 320, H = 130, v = ser.map(x => x[1]), lo = Math.min(...v, 0), hi = Math.max(...v, 1), y = n => H - 8 - (n - lo) / (hi - lo || 1) * (H - 16);
  const pts = ser.map((x, i) => `${(i / (ser.length - 1) * W).toFixed(1)},${y(x[1]).toFixed(1)}`).join(' ');
  return `<svg class="line" viewBox="0 0 ${W} ${H}" preserveAspectRatio="none" role="img" aria-label="End-of-day balance"><line x1="0" x2="${W}" y1="${y(0)}" y2="${y(0)}" stroke="var(--line)" stroke-dasharray="4 4" vector-effect="non-scaling-stroke"/><polygon points="0,${H} ${pts} ${W},${H}" fill="color-mix(in srgb,var(--acc) 18%,transparent)"/><polyline points="${pts}" fill="none" stroke="var(--acc)" stroke-width="2.5" vector-effect="non-scaling-stroke" stroke-linejoin="round"/></svg>
    <div class="axis"><span>${esc(L.fmt(ser[0][0], { day: 'numeric', month: 'short' }))}</span><span>${esc($m(v[v.length - 1]))}</span><span>${esc(L.fmt(ser[ser.length - 1][0], { day: 'numeric', month: 'short' }))}</span></div>`;
}

/* ---------- settings ---------- */
function renderMore() {
  const s = D.settings, st = Store.st;
  const saved = st.saving ? 'Saving…' : st.saveError ? 'Not saved yet' : st.pending ? 'Waiting to save' : st.savedAt ? 'All changes saved' : st.loadedAt ? 'Up to date' : 'Loading…';
  $('v-more').innerHTML = `<h1 style="margin-bottom:14px">Settings</h1>
    <div class="card"><div class="row sp"><span><b>📗 Your Google Sheet</b><br><small class="mut">${esc(saved)}. Only you can see it.</small></span>${Store.url ? `<a class="btn alt" href="${esc(Store.url)}" target="_blank" rel="noopener">Open ${ICON.ext.replace('<svg', '<svg width="18" height="18" fill="none" stroke="currentColor" stroke-width="2"')}</a>` : ''}</div>
      <div class="row wrap" style="margin-top:12px;gap:6px"><button class="btn ghost" data-act="reload">Reload from sheet</button><button class="btn ghost" data-act="switch">Use a different sheet</button><a class="btn ghost" href="${esc(Store.templateUrl)}" target="_blank" rel="noopener">Public template</a></div></div>
    <div class="sec"><h2>Wallet</h2><div class="card" style="padding:4px 16px">
      <div class="set"><span><b>Currency</b><small>All cash is virtual</small></span><select id="s-cur">${Object.entries(L.CUR).map(([c, [sym, n]]) => `<option value="${c}" ${c === s.currency ? 'selected' : ''}>${esc(sym.trim())} ${esc(n)}</option>`).join('')}</select></div>
      <div class="set"><span><b>Starting balance</b><small>Cash before your first habit</small></span><input id="s-start" type="number" inputmode="decimal" step="any" value="${esc(s.startingBalance)}"></div></div></div>
    <div class="sec"><h2>App</h2><div class="card" style="padding:4px 16px">
      <div class="set"><span><b>Week starts on</b></span><select id="s-week"><option value="1" ${s.weekStart === 1 ? 'selected' : ''}>Monday</option><option value="7" ${s.weekStart === 7 ? 'selected' : ''}>Sunday</option></select></div>
      <div class="set"><span><b>Theme</b></span><select id="s-theme">${['system', 'light', 'dark'].map(v => `<option value="${v}" ${s.theme === v ? 'selected' : ''}>${v[0].toUpperCase() + v.slice(1)}</option>`).join('')}</select></div></div></div>
    <div class="sec"><div class="row sp" style="margin-bottom:10px"><h2>Habits</h2></div><div class="card" style="padding:4px 16px">${M.active.length ? M.active.map((h, i) => `<div class="li">${av(h)}<span><b>${esc(h.name)}</b><br><small class="mut">${esc(L.scheduleLabel(L.current(h).days))} · ${esc($m(L.current(h).amount))}</small></span><span class="row" style="gap:0"><button class="ib" data-act="move" data-v="${esc(h.id)}" data-d="-1" aria-label="Move ${esc(h.name)} up" ${i ? '' : 'disabled style="opacity:.25"'}>${ICON.up}</button><button class="ib" data-act="move" data-v="${esc(h.id)}" data-d="1" aria-label="Move ${esc(h.name)} down" ${i < M.active.length - 1 ? '' : 'disabled style="opacity:.25"'}>${ICON.down}</button><button class="ib" data-act="edit" data-v="${esc(h.id)}" aria-label="Edit ${esc(h.name)}">${ICON.edit}</button></span></div>`).join('') : '<p class="mut" style="padding:12px 0">No habits yet.</p>'}</div>
      ${M.archived.length ? `<p class="label">ARCHIVED</p><div class="card" style="padding:4px 16px">${M.archived.map(h => `<div class="li">${av(h)}<span><b>${esc(h.name)}</b><br><small class="mut">Archived ${esc(L.fmt(h.archived, { day: 'numeric', month: 'short', year: 'numeric' }))}</small></span><span class="row" style="gap:0"><button class="btn ghost" data-act="restore" data-v="${esc(h.id)}">Restore</button><button class="ib" data-act="edit" data-v="${esc(h.id)}" aria-label="Edit ${esc(h.name)}">${ICON.edit}</button></span></div>`).join('')}</div>` : ''}</div>
    <div class="sec"><div class="row sp" style="margin-bottom:10px"><h2>Spend categories</h2><button class="btn ghost" data-act="cat" data-v="">Add</button></div><div class="card" style="padding:4px 16px">${M.data.cats.map(c => `<div class="li">${av(c)}<span><b>${esc(c.name)}</b></span><button class="ib" data-act="cat" data-v="${esc(c.id)}" aria-label="Edit ${esc(c.name)}">${ICON.edit}</button></div>`).join('')}</div></div>
    <div class="sec"><h2>Bring over your Android data</h2><div class="card"><p class="mut sm" style="margin-bottom:12px">In the Android app, go to Settings, then Export backup file. Choose that file here to copy everything into your sheet.</p><label class="drop"><input type="file" id="imp" accept=".json,application/json"><b>Choose a backup file</b><span class="mut sm">It replaces what’s in your sheet now</span></label></div></div>
    <p class="mut sm" style="text-align:center;margin-top:28px">Habit Wallet · all cash and spends are virtual. Reminders are only in the Android app.</p>`;
}

/* ---------- habit detail ---------- */
function detailDlg(h) {
  const t = M.t, sick = M.data.sick, s = L.habitStats(h, t, sick), r = L.current(h);
  const m = S.calMonth || L.monthStart(S.day <= t ? S.day : t), me = L.monthEnd(m), ws = L.weekStart(m, D.settings.weekStart);
  const hdr = (D.settings.weekStart === 7 ? [6, 0, 1, 2, 3, 4, 5] : [0, 1, 2, 3, 4, 5, 6]).map(i => `<small>${L.WD[i][0]}</small>`).join('');
  const cells = L.range(ws, L.add(L.weekStart(me, D.settings.weekStart), 6)).map(k => {
    if (k < m || k > me) return '<span></span>';
    const st = L.status(h, k, t, sick), n = L.toDate(k).getUTCDate(), cls = `${st === 'done' ? 'done' : st === 'missed' ? 'missed' : st === 'excused' ? 'excused' : st === 'off' ? 'off' : ''} ${k === t ? 'today' : ''}`;
    const badge = sick.has(k) && st !== 'off' ? '<i aria-hidden="true">🤒</i>' : '';
    return st !== 'off' && k <= t ? `<button class="${cls}" data-act="caltick" data-v="${k}" aria-pressed="${st === 'done'}" aria-label="${esc(L.fmt(k, { day: 'numeric', month: 'long' }))}: ${st}">${n}${badge}</button>` : `<span class="${cls}">${n}${badge}</span>`;
  }).join('');
  const weeks = Array.from({ length: 12 }, (_, i) => { const a = L.add(L.weekStart(t, D.settings.weekStart), -7 * (11 - i)); let d = 0, sc = 0; for (const k of L.range(a, L.add(a, 6))) { if (k > t) break; const q = L.status(h, k, t, sick); if (q === 'done') { d++; sc++; } else if (q === 'missed') sc++; } return { a, d, sc }; });
  const tiles = [['🔥', s.streak, 'Current streak'], ['🏆', s.best, 'Best streak'], ['🎯', Math.round(s.rate * 100) + '%', 'Completion rate'], ['✅', s.done, 'Times done'], ['💰', $m(s.earned, true), 'Earned', 'earn'], ['💸', $m(-s.lost), 'Lost to misses', 'miss']];
  return `<div class="dh"><h2>Habit</h2><span class="row" style="gap:0"><button class="ib" data-act="edit" data-v="${esc(h.id)}" aria-label="Edit habit">${ICON.edit}</button><button class="ib" data-act="close" aria-label="Close">${ICON.x}</button></span></div>
  <div class="db" style="--hc:${esc(h.color)}"><div class="row">${av(h)}<span><h2>${esc(h.name)}</h2><small class="mut">${esc(L.scheduleLabel(r.days))} · ${esc($m(r.amount))} per day${r.deduct ? '' : ' · no deduction if missed'}${h.start > t ? ' · starts ' + esc(L.fmt(h.start, { day: 'numeric', month: 'short' })) : ''}${h.archived ? ' · archived' : ''}</small></span></div>
    ${h.note ? `<p class="mut">${esc(h.note)}</p>` : ''}
    <div class="grid2">${tiles.map(([e, n, l, c]) => `<div class="st" style="background:var(--sf2);border:0"><span aria-hidden="true">${e}</span><span class="num ${c || ''}">${esc(n)}</span><small>${l}</small></div>`).join('')}</div>
    <div><div class="row sp"><button class="ib" data-act="cal" data-v="-1" aria-label="Previous month">${ICON.left}</button><b>${esc(L.fmt(m, { month: 'long', year: 'numeric' }))}</b><button class="ib" data-act="cal" data-v="1" aria-label="Next month">${ICON.right}</button></div><div class="cal">${hdr}${cells}</div><p class="mut sm" style="margin-top:8px">Tap a past day to mark it done or not done.</p></div>
    <div><h3 style="margin-bottom:8px">Last 12 weeks</h3><div class="bars" style="height:110px">${weeks.map(w => `<i class="${w.sc ? '' : 'z'}" style="height:${w.sc ? Math.max(4, w.d / w.sc * 100) : 2}%;background:${w.sc ? 'var(--hc)' : ''}" title="Week of ${esc(L.fmt(w.a, { day: 'numeric', month: 'short' }))}: ${w.d} of ${w.sc}"></i>`).join('')}</div></div>
    <div><h3 style="margin-bottom:8px">Consistency</h3>${heat(L.add(L.weekStart(t, D.settings.weekStart), -7 * 17), t, k => { const q = L.status(h, k, t, sick); return q === 'done' ? 1 : q === 'missed' ? 'miss' : q === 'excused' ? 'sick' : null; }, 'var(--hc)')}</div></div>`;
}

/* ---------- habit editor ---------- */
function editorDlg(d) {
  const ex = d.id && M.by[d.id], cur = ex && L.current(ex);
  const changed = ex && ([...d.days].sort().join() !== [...cur.days].sort().join() || +d.amount !== cur.amount || d.deduct !== cur.deduct);
  return `<div class="dh"><button class="ib" data-act="close" aria-label="Close">${ICON.x}</button><h2 class="grow">${ex ? 'Edit habit' : 'New habit'}</h2><button class="btn ghost" data-act="savehabit">Save</button></div>
  <form class="db" id="hform" style="--hc:${esc(d.color)}" novalidate>
    <button type="button" class="emo" data-act="emoji" aria-label="Change icon">${esc(d.emoji)}<span>✎</span></button>
    <div id="emojis" hidden><div class="eg">${EMOJI.map(e => `<button type="button" data-act="pickemo" data-v="${esc(e)}" aria-pressed="${e === d.emoji}">${e}</button>`).join('')}</div><input id="h-emo" maxlength="8" placeholder="Or type any emoji" aria-label="Type an emoji" style="margin-top:8px"></div>
    <label class="f"><span>Name</span><input id="h-name" value="${esc(d.name)}" placeholder="e.g. Meditate for 10 minutes" maxlength="60" required></label><p class="inv" id="h-name-e" hidden>Give the habit a name.</p>
    ${ex ? '' : `<div class="chips">${SUGGEST.map(([e, n]) => `<button type="button" data-act="suggest" data-v="${esc(e + '|' + n)}">${e} ${esc(n)}</button>`).join('')}</div>`}
    <div class="f"><span class="sm mut" style="font-weight:600">Colour</span><div class="pal" style="margin-top:6px">${HABIT_COLORS.map(c => `<button type="button" style="--c:${c}" data-act="color" data-v="${c}" aria-pressed="${c.toLowerCase() === d.color.toLowerCase()}" aria-label="Colour ${c}"></button>`).join('')}</div></div>
    <div><span class="sm mut" style="font-weight:600">Repeat</span><div class="seg" style="margin:6px 0 10px" role="group"><button type="button" data-act="every" aria-pressed="${d.days.length === 7}">Every day</button><button type="button" data-act="specific" aria-pressed="${d.days.length !== 7}">Specific days</button></div>
      <div class="days" role="group" aria-label="Days">${L.WD.map((w, i) => `<button type="button" data-act="dayt" data-v="${i + 1}" aria-pressed="${d.days.includes(i + 1)}" aria-label="${w}">${w.slice(0, 2)}</button>`).join('')}</div>
      <div class="chips" style="margin-top:8px"><button type="button" data-act="preset" data-v="1,2,3,4,5">Weekdays</button><button type="button" data-act="preset" data-v="6,7">Weekends</button><button type="button" data-act="preset" data-v="1,3,5">Mon · Wed · Fri</button></div><p class="inv" id="h-days-e" hidden>Pick at least one day.</p></div>
    <label class="f"><span>Virtual cash per day (${esc(L.CUR[M.cur][0].trim())})</span><input id="h-amt" type="number" inputmode="decimal" min="0" step="any" value="${esc(d.amount)}"></label><p class="inv" id="h-amt-e" hidden>Enter an amount of 0 or more.</p>
    ${sw('h-deduct', 'Deduct cash if missed', d.deduct ? 'Do it: earn the amount. Miss a scheduled day: lose the same amount.' : 'Do it: earn the amount. Missing a day costs nothing.', d.deduct)}
    ${ex ? sw('h-past', 'Also apply to past days', changed ? (d.past ? 'Recalculates your history with the new days and amount.' : 'Off: the new days and amount apply from today.') : 'Changes to days or amount apply from today unless this is on.', d.past) : ''}
    <label class="f"><span>Start date</span><input id="h-start" type="date" value="${esc(d.start)}"></label><p class="mut sm" style="margin-top:-10px">Pick a past date to fill in earlier days, or a future one to start later.</p>
    <label class="f"><span>Note (optional)</span><textarea id="h-note" rows="2" maxlength="300">${esc(d.note)}</textarea></label>
    <button class="btn wide" data-act="savehabit">${ex ? 'Save changes' : 'Add habit'}</button>
    ${ex ? `<div class="row wrap" style="justify-content:center">${ex.archived ? `<button type="button" class="btn ghost" data-act="restore" data-v="${esc(ex.id)}">Restore habit</button>` : `<button type="button" class="btn ghost" data-act="archive" data-v="${esc(ex.id)}">Archive</button>`}<button type="button" class="btn bad" data-act="delhabit" data-v="${esc(ex.id)}">Delete</button></div><p class="mut sm" style="text-align:center">Archive keeps its history and stops it earning or costing cash. Delete removes it and its check-ins.</p>` : ''}
  </form>`;
}
function readEditor() {
  const d = dlg.draft;
  d.name = $('h-name')?.value ?? d.name; d.amount = $('h-amt')?.value ?? d.amount; d.start = $('h-start')?.value || d.start; d.note = $('h-note')?.value ?? d.note;
  if ($('h-deduct')) d.deduct = $('h-deduct').checked; if ($('h-past')) d.past = $('h-past').checked;
  return d;
}
function saveHabit() {
  const d = readEditor(), t = M.t; let ok = true;
  const show = (id, bad) => { $(id).hidden = !bad; if (bad) ok = false; };
  show('h-name-e', !d.name.trim()); show('h-days-e', !d.days.length); show('h-amt-e', !(d.amount === '' || +d.amount >= 0) || isNaN(+d.amount));
  if (!L.isDay(d.start)) d.start = t;
  if (!ok) { ($('h-name').value.trim() ? $('h-amt') : $('h-name')).focus(); return; }
  const amount = Math.round((+d.amount || 0) * 100) / 100, rule = { days: [...d.days].sort(), amount, deduct: d.deduct };
  const ex = d.id && D.habits[d.id];
  let h;
  if (!ex) h = { id: Store.uid('h'), name: d.name.trim(), emoji: d.emoji, color: d.color, note: d.note.trim(), start: d.start, archived: null, order: Math.max(0, ...Object.values(D.habits).map(x => x.order + 1)), rules: [{ from: d.start, ...rule }] };
  else {
    h = structuredClone(ex); Object.assign(h, { name: d.name.trim(), emoji: d.emoji, color: d.color, note: d.note.trim() });
    const c = h.rules[h.rules.length - 1], changed = c.days.join() !== rule.days.join() || c.amount !== amount || c.deduct !== d.deduct;
    if (d.past) h.rules = [{ from: d.start, ...rule }];
    else if (changed) { const from = d.start > t ? d.start : t; h.rules = [...h.rules.filter(r => r.from < from), { from, ...rule }]; }
    h.start = d.start;
  }
  h.done = new Set(); L.normalize(h); delete h.done;
  Store.put('habits', h.id, h);
  if (ex) { for (const [k, c] of Object.entries(D.checkins)) if (c.h === h.id && (c.d < h.start || c.nm !== h.name)) Store.put('checkins', k, c.d < h.start ? null : { ...c, nm: h.name }); }
  close(); toast(ex ? 'Habit saved' : `${h.emoji} ${h.name} added`);
}
function newDraft(h) {
  if (!h) return { id: null, name: '', emoji: '✅', color: HABIT_COLORS[Object.keys(D.habits).length % HABIT_COLORS.length], days: [1, 2, 3, 4, 5, 6, 7], amount: 50, deduct: true, past: false, start: M.t, note: '' };
  const r = L.current(h); return { id: h.id, name: h.name, emoji: h.emoji, color: h.color, days: [...r.days], amount: r.amount, deduct: r.deduct, past: false, start: h.start, note: h.note };
}

/* ---------- spend and category editors ---------- */
function spendDlg(d) {
  return `<div class="dh"><button class="ib" data-act="close" aria-label="Close">${ICON.x}</button><h2 class="grow">${d.id ? 'Edit spend' : 'New spend'}</h2><button class="btn ghost" data-act="savespend">Save</button></div>
  <form class="db" id="sform" novalidate><input id="p-amt" class="amt" type="number" inputmode="decimal" min="0" step="any" placeholder="${esc(L.CUR[M.cur][0].trim())}0" value="${esc(d.amount)}" aria-label="Amount"><p class="inv" id="p-amt-e" hidden>Enter an amount above 0.</p>
    <p class="mut sm" style="text-align:center;margin-top:-8px">Balance after: <b id="p-after"></b></p>
    <div><span class="sm mut" style="font-weight:600">Category</span><div class="cg" style="margin-top:6px">${M.data.cats.map(c => `<button type="button" style="--c:${esc(c.color)}" data-act="pickcat" data-v="${esc(c.id)}" aria-pressed="${c.id === d.cat}"><span>${esc(c.emoji)}</span>${esc(c.name)}</button>`).join('')}</div></div>
    <label class="f"><span>What was it for? (optional)</span><input id="p-note" value="${esc(d.note)}" maxlength="120" placeholder="e.g. Movie with friends"></label>
    <label class="f"><span>Date</span><input id="p-date" type="date" value="${esc(d.date)}" max="${M.t}"></label>
    <button class="btn wide" data-act="savespend">${d.id ? 'Save changes' : 'Take out cash'}</button>${d.id ? `<button type="button" class="btn bad" data-act="delspend" data-v="${esc(d.id)}">Delete spend</button>` : ''}</form>`;
}
function spendAfter() { const el = $('p-after'); if (!el) return; const was = dlg.draft.id ? D.spends[dlg.draft.id].amount : 0, v = M.sum.balance + was - (+$('p-amt').value || 0); el.textContent = $m(v); el.className = v < 0 ? 'miss' : ''; }
function saveSpend() {
  const d = dlg.draft, amt = +$('p-amt').value; d.note = $('p-note').value; d.date = L.isDay($('p-date').value) ? $('p-date').value : M.t;
  if (!(amt > 0)) { $('p-amt-e').hidden = false; $('p-amt').focus(); return; }
  const c = M.cat[d.cat] || M.data.cats[0], ex = d.id && D.spends[d.id];
  const s = { id: d.id || Store.uid('s'), date: d.date > M.t ? M.t : d.date, amount: Math.round(amt * 100) / 100, cat: c.id, catName: c.name, note: d.note.trim(), created: ex?.created || new Date().toISOString() };
  Store.put('spends', s.id, s); close(); toast(ex ? 'Spend saved' : `${$m(-s.amount)} taken out for ${c.name}`);
}
function catDlg(d) {
  return `<div class="dh"><button class="ib" data-act="close" aria-label="Close">${ICON.x}</button><h2 class="grow">${d.id ? 'Edit category' : 'New category'}</h2><button class="btn ghost" data-act="savecat">Save</button></div>
  <form class="db" id="cform" novalidate><div class="row"><input id="c-emo" value="${esc(d.emoji)}" maxlength="8" aria-label="Emoji" style="width:72px;text-align:center;font-size:24px"><input id="c-name" value="${esc(d.name)}" placeholder="Category name" maxlength="40" aria-label="Category name"></div><p class="inv" id="c-name-e" hidden>Give the category a name.</p>
    <div class="pal">${CAT_COLORS.map(c => `<button type="button" style="--c:${c}" data-act="catcolor" data-v="${c}" aria-pressed="${c.toLowerCase() === d.color.toLowerCase()}" aria-label="Colour ${c}"></button>`).join('')}</div>
    <button class="btn wide" data-act="savecat">Save</button>${d.id && d.id !== 'other' ? `<button type="button" class="btn bad" data-act="delcat" data-v="${esc(d.id)}">Delete category</button><p class="mut sm" style="text-align:center">Its spends move to Other.</p>` : ''}</form>`;
}
function saveCat() {
  const d = dlg.draft, name = $('c-name').value.trim(); if (!name) { $('c-name-e').hidden = false; $('c-name').focus(); return; }
  const c = { id: d.id || Store.uid('c'), name, emoji: $('c-emo').value.trim() || '💡', color: d.color };
  Store.put('cats', c.id, c);
  if (d.id) for (const s of Object.values(D.spends)) if (s.cat === c.id && s.catName !== name) Store.put('spends', s.id, { ...s, catName: name });
  close(); toast('Category saved');
}
function confirmDlg(title, text, yes, act, bad = true) {
  return `<div class="db" style="padding-top:22px"><h2>${esc(title)}</h2><p class="mut">${esc(text)}</p><div class="row" style="justify-content:flex-end"><button class="btn alt" data-act="close">Cancel</button><button class="btn" style="${bad ? 'background:var(--miss)' : ''}" data-act="${act}">${esc(yes)}</button></div></div>`;
}

/* ---------- dialogs ---------- */
function open(kind, arg) {
  dlg = { kind, arg };
  if (kind === 'edit') dlg.draft = newDraft(arg && M.by[arg]);
  if (kind === 'spend') { const s = arg && D.spends[arg]; dlg.draft = s ? { id: s.id, amount: s.amount, cat: s.cat, note: s.note, date: s.date } : { id: null, amount: '', cat: M.data.cats[0]?.id, note: '', date: S.day <= M.t ? S.day : M.t }; }
  if (kind === 'cat') { const c = arg && D.cats[arg]; dlg.draft = c ? { ...c } : { id: null, name: '', emoji: '🏷️', color: CAT_COLORS[M.data.cats.length % CAT_COLORS.length] }; }
  if (kind === 'detail') S.calMonth = null;
  drawDlg(true);
}
function drawDlg(first) {
  const el = $('dlg'); if (!dlg) return;
  const h = dlg.kind === 'detail' ? M.by[dlg.arg] : null;
  if (dlg.kind === 'detail' && !h) return close();
  el.innerHTML = dlg.kind === 'detail' ? detailDlg(h) : dlg.kind === 'edit' ? editorDlg(dlg.draft) : dlg.kind === 'spend' ? spendDlg(dlg.draft) : dlg.kind === 'cat' ? catDlg(dlg.draft) : dlg.html;
  if (!el.open) el.showModal();
  if (first && dlg.kind === 'edit' && !dlg.draft.id) setTimeout(() => $('h-name')?.focus(), 50);
  if (dlg.kind === 'spend') { spendAfter(); if (first && !dlg.draft.id) setTimeout(() => $('p-amt')?.focus(), 50); }
}
function close() { dlg = null; const el = $('dlg'); if (el.open) el.close(); }
$('dlg').addEventListener('close', () => { dlg = null; });
$('dlg').addEventListener('click', e => { if (e.target === $('dlg')) close(); });

/* ---------- render ---------- */
function render() {
  if (!D) return; M = model();
  document.documentElement.dataset.appTheme = D.settings.theme === 'system' ? '' : D.settings.theme;
  for (const v of ['today', 'stats', 'wallet', 'more']) $('v-' + v).hidden = v !== S.tab;
  document.querySelectorAll('nav button').forEach(b => b.dataset.tab === S.tab ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'));
  ({ today: renderToday, stats: renderStats, wallet: renderWallet, more: renderMore })[S.tab]();
  const fab = $('fab'); fab.hidden = !(S.tab === 'today' && M.active.length || S.tab === 'wallet');
  fab.innerHTML = S.tab === 'wallet' ? '🛍️ Spend' : '<span style="font-size:22px;line-height:1">+</span> New habit'; fab.dataset.act = S.tab === 'wallet' ? 'spend' : 'new'; fab.dataset.v = '';
  if (dlg?.kind === 'detail') drawDlg();
}
function go(tab) { S.tab = tab; ls.set('hw-tab', tab); $('main').scrollTop = 0; render(); }

/* ---------- actions ---------- */
function tick(id, k) {
  const h = M.by[id]; if (!h) return;
  if (k > M.t) return toast('You can tick this off on the day. Future days are view-only.');
  if (!L.scheduled(h, k)) return toast('This habit isn’t scheduled on that day.');
  const key = id + '@' + k, on = h.done.has(k);
  Store.put('checkins', key, on ? null : { d: k, h: id, nm: h.name });
  if (!on && k === M.t) { const r = L.ruleOn(h, k); if (r.amount) toast(`${h.emoji} ${$m(r.amount, true)} added to your wallet`); }
}
function act(a, v, el) {
  const t = M?.t;
  switch (a) {
    case 'tab': return go(v);
    case 'retry': return Store.retry();
    case 'create': return Store.create();
    case 'choose': return Store.choose();
    case 'reload': toast('Reloading from your sheet…'); return Store.reload();
    case 'switch': dlg = { kind: 'confirm', html: confirmDlg('Use a different sheet?', 'Habit Wallet will stop using this sheet. Nothing in it is deleted, and you can come back to it by pasting its link.', 'Choose another sheet', 'doswitch', false) }; return drawDlg();
    case 'doswitch': close(); return Store.choose();
    case 'day': S.day = v; return render();
    case 'week': S.day = L.add(S.day, +v); return render();
    case 'tick': return tick(v, S.day);
    case 'caltick': return tick(dlg.arg, v);
    case 'sick': { const k = S.day, on = !!D.sick[k]; Store.put('sick', k, on ? null : { d: k, note: '' }); return toast(on ? 'Sick day removed' : 'Marked as sick day. Get well soon!'); }
    case 'detail': return open('detail', v);
    case 'new': return open('edit', null);
    case 'edit': return open('edit', v);
    case 'spend': return open('spend', v || null);
    case 'cat': return open('cat', v || null);
    case 'close': return close();
    case 'range': S.range = v; ls.set('hw-range', v); return render();
    case 'wtab': S.wtab = v; return render();
    case 'wfilter': S.wfilter = v; S.wdays = 30; return render();
    case 'wmonth': S.wmonth = L.addMonths(S.wmonth, +v); if (S.wmonth > L.monthStart(t)) S.wmonth = L.monthStart(t); return render();
    case 'more': S.wdays += 30; return render();
    case 'cal': S.calMonth = L.addMonths(S.calMonth || L.monthStart(S.day <= t ? S.day : t), +v); return drawDlg();
    case 'move': { const i = M.active.findIndex(h => h.id === v), j = i + +el.dataset.d; if (j < 0 || j >= M.active.length) return;
      const list = M.active.map(h => h.id); [list[i], list[j]] = [list[j], list[i]]; list.forEach((id, n) => { if (D.habits[id].order !== n) Store.put('habits', id, { ...D.habits[id], order: n }); }); return; }
    // editor
    case 'emoji': $('emojis').hidden = !$('emojis').hidden; return;
    case 'pickemo': readEditor(); dlg.draft.emoji = v; return drawDlg();
    case 'suggest': { readEditor(); const [e, n] = v.split('|'); dlg.draft.emoji = e; dlg.draft.name = n; return drawDlg(); }
    case 'color': readEditor(); dlg.draft.color = v; return drawDlg();
    case 'every': readEditor(); dlg.draft.days = [1, 2, 3, 4, 5, 6, 7]; return drawDlg();
    case 'specific': readEditor(); if (dlg.draft.days.length === 7) dlg.draft.days = [1, 2, 3, 4, 5]; return drawDlg();
    case 'dayt': { readEditor(); const n = +v, ds = dlg.draft.days; dlg.draft.days = ds.includes(n) ? ds.filter(x => x !== n) : [...ds, n].sort(); return drawDlg(); }
    case 'preset': readEditor(); dlg.draft.days = v.split(',').map(Number); return drawDlg();
    case 'savehabit': return saveHabit();
    case 'archive': { const h = D.habits[v]; Store.put('habits', v, { ...h, archived: M.by[v].done.has(t) ? L.add(t, 1) : t }); close(); return toast(`${h.name} archived`, () => Store.put('habits', v, h)); }
    case 'restore': { const h = structuredClone(D.habits[v]), from = h.archived; h.archived = null;
      if (from < t) { const r = h.rules[h.rules.length - 1]; h.rules.push({ from, days: [], amount: r.amount, deduct: r.deduct }, { ...r, from: t }); h.rules.sort((a, b) => a.from < b.from ? -1 : 1); }
      h.order = Math.max(0, ...Object.values(D.habits).map(x => x.order + 1)); Store.put('habits', v, h); close(); return toast(`${h.name} restored`); }
    case 'delhabit': dlg = { kind: 'confirm', arg: v, html: confirmDlg(`Delete ${D.habits[v].name}?`, 'This removes the habit and all its check-ins from your sheet, and recalculates your wallet. Archive it instead to keep its history.', 'Delete', 'dodelhabit') }; return drawDlg();
    case 'dodelhabit': { const id = dlg.arg, h = D.habits[id], cs = Object.entries(D.checkins).filter(([, c]) => c.h === id);
      Store.put('habits', id, null); cs.forEach(([k]) => Store.put('checkins', k, null)); close();
      return toast(`${h.name} deleted`, () => { Store.put('habits', id, h); cs.forEach(([k, c]) => Store.put('checkins', k, c)); }); }
    // spends and categories
    case 'pickcat': dlg.draft.amount = $('p-amt').value; dlg.draft.note = $('p-note').value; dlg.draft.date = $('p-date').value; dlg.draft.cat = v; return drawDlg();
    case 'savespend': return saveSpend();
    case 'delspend': { const s = D.spends[v]; Store.put('spends', v, null); close(); return toast('Spend deleted', () => Store.put('spends', v, s)); }
    case 'catcolor': dlg.draft.name = $('c-name').value; dlg.draft.emoji = $('c-emo').value; dlg.draft.color = v; return drawDlg();
    case 'savecat': return saveCat();
    case 'delcat': { const other = D.cats.other || Object.values(D.cats).find(c => c.id !== v); if (!other) return toast('Keep at least one category.');
      for (const s of Object.values(D.spends)) if (s.cat === v) Store.put('spends', s.id, { ...s, cat: other.id, catName: other.name });
      Store.put('cats', v, null); close(); return toast('Category deleted'); }
    case 'doimport': { const d = dlg.data; close(); return Store.replaceAll(d); }
    case 'undo': { const el2 = $('toast'); el2._undo?.(); el2.hidden = true; return toast('Undone'); }
  }
}
document.addEventListener('click', e => {
  const el = e.target.closest('[data-act]'); if (!el || el.disabled) return;
  if (el.dataset.act === 'tick' || el.dataset.act === 'edit') e.stopPropagation();
  if (el.tagName === 'BUTTON' && el.form) e.preventDefault();
  act(el.dataset.act, el.dataset.v, el);
});
document.querySelectorAll('nav button').forEach(b => b.addEventListener('click', () => go(b.dataset.tab)));
document.addEventListener('submit', e => { e.preventDefault(); if (e.target.id === 'useform') Store.useSheet($('sheetlink').value); if (e.target.id === 'hform') saveHabit(); if (e.target.id === 'sform') saveSpend(); if (e.target.id === 'cform') saveCat(); });
document.addEventListener('input', e => {
  const id = e.target.id;
  if (id === 'p-amt') { spendAfter(); $('p-amt-e').hidden = true; }
  if (id === 'h-name') $('h-name-e').hidden = true;
  if (id === 'h-emo' && e.target.value.trim()) { dlg.draft.emoji = (window.Intl?.Segmenter ? [...new Intl.Segmenter().segment(e.target.value.trim())][0]?.segment : [...e.target.value.trim()][0]) || dlg.draft.emoji; document.querySelector('.emo').firstChild.textContent = dlg.draft.emoji; }
  if (id === 'h-amt' || id === 'h-deduct' || id === 'h-past') { readEditor(); const s = $('h-deduct-s'); if (s) s.textContent = dlg.draft.deduct ? 'Do it: earn the amount. Miss a scheduled day: lose the same amount.' : 'Do it: earn the amount. Missing a day costs nothing.'; }
});
document.addEventListener('change', e => {
  const id = e.target.id, v = e.target.value;
  if (id === 's-cur') Store.setSettings({ currency: v });
  if (id === 's-start') { const n = parseFloat(v); if (isFinite(n)) Store.setSettings({ startingBalance: n }); else toast('Enter a number for the starting balance.'); }
  if (id === 's-week') Store.setSettings({ weekStart: +v });
  if (id === 's-theme') Store.setSettings({ theme: v });
  if (id === 'imp' && e.target.files[0]) importFile(e.target.files[0]);
});

/* ---------- Android backup import ---------- */
async function importFile(f) {
  let j; try { j = JSON.parse(await f.text()); } catch { return toast('That file isn’t a Habit Wallet backup.'); }
  if (j?.app !== 'habit_wallet' || !Array.isArray(j.habits)) return toast('That file isn’t a Habit Wallet backup.');
  const hex = n => '#' + ((+n >>> 0) & 0xFFFFFF).toString(16).padStart(6, '0').toUpperCase();
  const d = { habits: {}, checkins: {}, spends: {}, cats: {}, sick: {}, settings: { currency: L.CUR[j.settings?.currencyCode] ? j.settings.currencyCode : 'INR', startingBalance: +j.settings?.startingBalance || 0, weekStart: j.settings?.weekStart === 7 ? 7 : 1, theme: ['light', 'dark'].includes(j.settings?.theme) ? j.settings.theme : 'system' } };
  for (const c of j.categories || []) d.cats[c.id] = { id: c.id, name: c.name, emoji: c.emoji, color: hex(c.color) };
  for (const h of j.habits) {
    d.habits[h.id] = { id: h.id, name: h.name, emoji: h.emoji, color: hex(h.color), note: h.note || '', start: h.startDate, archived: h.archivedFrom || null, order: h.order || 0, rules: (h.rules || []).map(r => ({ from: r.from, days: r.weekdays, amount: +r.amount || 0, deduct: r.deductOnMiss !== false })) };
    for (const k of h.done || []) d.checkins[h.id + '@' + k] = { d: k, h: h.id, nm: h.name };
  }
  for (const s of j.spends || []) d.spends[s.id] = { id: s.id, date: s.date, amount: +s.amount, cat: s.categoryId, catName: d.cats[s.categoryId]?.name || 'Other', note: s.note || '', created: s.createdAt };
  for (const k of j.sickDays || []) d.sick[k] = { d: k, note: '' };
  dlg = { kind: 'confirm', data: d, html: confirmDlg('Replace your sheet with this backup?', `It has ${Object.keys(d.habits).length} habits, ${Object.keys(d.checkins).length} check-ins and ${Object.keys(d.spends).length} spends. Everything in your sheet now is replaced.`, 'Replace', 'doimport') };
  $('imp').value = ''; drawDlg();
}

/* ---------- start ---------- */
addEventListener('claude:export', e => { if (!M) return; e.detail.setRows('#activity', M.led.slice(0, 500).map(x => ({ Date: x.day, Item: x.spend ? (x.spend.note || M.cat[x.spend.cat]?.name || 'Spend') : x.habit.name, Type: x.kind, Amount: $m(x.amount, true) }))); });
addEventListener('online', () => status(Store.st)); addEventListener('offline', () => status(Store.st));
setInterval(() => { if (M && L.today() !== M.t) { if (S.day === M.t) S.day = L.today(); render(); } }, 60000);
let sheetId = null;
Store.start({ data: d => { D = d; if (sheetId && sheetId !== Store.st.id) { S.tab = 'today'; S.day = L.today(); close(); } sheetId = Store.st.id; render(); }, status: st => { status(st); if (S.tab === 'more' && D && !$('v-more').contains(document.activeElement)) renderMore(); }, balance: () => D && { value: (M || model()).sum.balance } });
}
