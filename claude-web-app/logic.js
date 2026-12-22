/* Habit Wallet rules, ported from the Android app (lib/logic). No DOM and no sheet access here.
   Days are 'YYYY-MM-DD' strings, so they sort and compare as text. */
const Logic = (() => {
  /* ---------- dates ---------- */
  const pad = n => String(n).padStart(2, '0');
  const keyOf = dt => `${dt.getUTCFullYear()}-${pad(dt.getUTCMonth() + 1)}-${pad(dt.getUTCDate())}`;
  const toDate = k => { const [y, m, d] = k.split('-').map(Number); return new Date(Date.UTC(y, m - 1, d)); };
  const today = () => { const n = new Date(); return `${n.getFullYear()}-${pad(n.getMonth() + 1)}-${pad(n.getDate())}`; };
  const add = (k, n) => { const d = toDate(k); d.setUTCDate(d.getUTCDate() + n); return keyOf(d); };
  const wd = k => ((toDate(k).getUTCDay() + 6) % 7) + 1;            // 1 = Mon … 7 = Sun
  const range = (a, b) => { const out = []; for (let k = a; k <= b; k = add(k, 1)) out.push(k); return out; };
  const diff = (a, b) => Math.round((toDate(b) - toDate(a)) / 864e5);
  const weekStart = (k, first = 1) => add(k, -((wd(k) - first + 7) % 7));
  const monthStart = k => k.slice(0, 8) + '01';
  const monthEnd = k => { const d = toDate(monthStart(k)); d.setUTCMonth(d.getUTCMonth() + 1); d.setUTCDate(0); return keyOf(d); };
  const addMonths = (k, n) => { const d = toDate(monthStart(k)); d.setUTCMonth(d.getUTCMonth() + n); return keyOf(d); };
  const isDay = s => /^\d{4}-\d\d-\d\d$/.test(String(s || '')) && !isNaN(toDate(s));
  const fmt = (k, o) => toDate(k).toLocaleDateString('en-GB', { timeZone: 'UTC', ...o });
  const WD = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /* ---------- habits ---------- */
  // rule: {from, days:[1..7], amount, deduct}
  const ruleOn = (h, k) => { let r = h.rules[0]; for (const x of h.rules) { if (x.from <= k) r = x; else break; } return r; };
  const current = h => h.rules[h.rules.length - 1];
  const scheduled = (h, k) => k >= h.start && !(h.archived && k >= h.archived) && ruleOn(h, k).days.includes(wd(k));
  const isDone = (h, k) => h.done.has(k);
  // notScheduled, done, excused (sick day), future, pending (today), missed
  function status(h, k, t, sick) {
    if (!scheduled(h, k)) return 'off';
    if (isDone(h, k)) return 'done';
    if (sick && sick.has(k)) return 'excused';
    if (k > t) return 'future';
    return k === t ? 'pending' : 'missed';
  }
  const lastDay = (h, t) => { const l = h.archived ? add(h.archived, -1) : t; return l > t ? t : l; };
  function scheduleLabel(days) {
    const s = [...days].sort();
    if (s.length === 7) return 'Every day';
    if (!s.length) return 'No days';
    if (s.join() === '1,2,3,4,5') return 'Weekdays';
    if (s.join() === '6,7') return 'Weekends';
    return s.map(d => WD[d - 1]).join(', ');
  }
  function parseDays(text) {
    const t = String(text || '').toLowerCase();
    if (!t.trim() || /every|daily|all/.test(t)) return [1, 2, 3, 4, 5, 6, 7];
    if (/weekday/.test(t)) return [1, 2, 3, 4, 5];
    if (/weekend/.test(t)) return [6, 7];
    const out = WD.map((w, i) => t.includes(w.toLowerCase()) ? i + 1 : 0).filter(Boolean);
    return out.length ? out : [1, 2, 3, 4, 5, 6, 7];
  }
  // Keeps rules sorted and makes the first one start on the start date (Android _normalizeRules)
  function normalize(h) {
    h.rules.sort((a, b) => a.from < b.from ? -1 : 1);
    const before = h.rules.filter(r => r.from <= h.start), after = h.rules.filter(r => r.from > h.start);
    const base = before.length ? before[before.length - 1] : after.shift();
    h.rules = [{ ...base, from: h.start }, ...after];
    for (const k of [...h.done]) if (k < h.start) h.done.delete(k);
    return h;
  }

  /* ---------- wallet ---------- */
  function ledger(data, t) {
    const out = [];
    for (const h of data.habits) {
      const end = lastDay(h, t);
      for (let k = h.start; k <= end; k = add(k, 1)) {
        const r = ruleOn(h, k);
        if (!r.days.includes(wd(k)) || !r.amount) continue;
        if (h.done.has(k)) out.push({ day: k, kind: 'earned', amount: r.amount, habit: h });
        else if (k < t && r.deduct && !data.sick.has(k)) out.push({ day: k, kind: 'missed', amount: -r.amount, habit: h });
      }
    }
    for (const s of data.spends) if (s.date <= t) out.push({ day: s.date, kind: 'spend', amount: -s.amount, spend: s });
    const order = { earned: 0, missed: 1, spend: 2 };
    return out.sort((a, b) => a.day !== b.day ? (a.day < b.day ? 1 : -1)
      : a.spend && b.spend ? String(b.spend.created).localeCompare(String(a.spend.created)) : order[a.kind] - order[b.kind]);
  }
  function summary(data, led, t, from, to) {
    let earned = 0, missed = 0, spent = 0, total = 0, pending = 0;
    for (const e of led) {
      total += e.amount;
      if ((from && e.day < from) || (to && e.day > to)) continue;
      if (e.kind === 'earned') earned += e.amount; else if (e.kind === 'missed') missed -= e.amount; else spent -= e.amount;
    }
    for (const h of data.habits) if (status(h, t, t) === 'pending') pending += ruleOn(h, t).amount;
    return { balance: data.settings.startingBalance + total, earned, missed, spent, pending };
  }
  function balanceSeries(data, led, from, to) {
    const per = {}; let run = data.settings.startingBalance;
    for (const e of led) { if (e.day < from) run += e.amount; else if (e.day <= to) per[e.day] = (per[e.day] || 0) + e.amount; }
    return range(from, to).map(k => [k, run += per[k] || 0]);
  }
  function byCategory(data, from, to) {
    const out = {};
    for (const s of data.spends) if ((!from || s.date >= from) && (!to || s.date <= to)) out[s.cat] = (out[s.cat] || 0) + s.amount;
    return out;
  }

  /* ---------- stats ---------- */
  // Streaks count consecutive scheduled days that were done. A pending today or a sick day leaves the run alone.
  function habitStats(h, t, sick, from) {
    const start = from && from > h.start ? from : h.start, end = lastDay(h, t);
    let run = 0, best = 0, done = 0, sched = 0, earned = 0, lost = 0;
    for (let k = start; k <= end; k = add(k, 1)) {
      if (!scheduled(h, k)) continue;
      const r = ruleOn(h, k);
      if (h.done.has(k)) { run++; done++; sched++; earned += r.amount; if (run > best) best = run; }
      else if (k === t || sick.has(k)) { /* leave the run */ }
      else { run = 0; sched++; if (r.deduct) lost += r.amount; }
    }
    return { streak: run, best, done, sched, earned, lost, rate: sched ? done / sched : 0 };
  }
  function dayProgress(habits, k, sick) {
    const isSick = sick.has(k); let done = 0, sched = 0;
    for (const h of habits) { if (!scheduled(h, k)) continue; if (h.done.has(k)) { done++; sched++; } else if (!isSick) sched++; }
    return { day: k, done, sched, rate: sched ? done / sched : 0 };
  }
  function rates(habits, from, t, sick) {
    const d = Array(7).fill(0), s = Array(7).fill(0); let done = 0, all = 0;
    for (const h of habits) for (let k = from > h.start ? from : h.start; k <= t; k = add(k, 1)) {
      const st = status(h, k, t, sick), i = wd(k) - 1;
      if (st === 'done') { d[i]++; s[i]++; done++; all++; } else if (st === 'missed') { s[i]++; all++; }
    }
    return { overall: all ? done / all : 0, checkins: done, weekday: s.map((n, i) => n ? d[i] / n : 0) };
  }

  /* ---------- money ---------- */
  const CUR = {
    INR: ['₹', 'Indian Rupee', 'en-IN'], USD: ['$', 'US Dollar', 'en-US'], EUR: ['€', 'Euro', 'en-IE'], GBP: ['£', 'British Pound', 'en-GB'],
    JPY: ['¥', 'Japanese Yen', 'en-US'], AUD: ['A$', 'Australian Dollar', 'en-AU'], CAD: ['C$', 'Canadian Dollar', 'en-CA'],
    SGD: ['S$', 'Singapore Dollar', 'en-SG'], AED: ['AED ', 'UAE Dirham', 'en-US'], CHF: ['CHF ', 'Swiss Franc', 'en-US'],
    COIN: ['🪙 ', 'Coins', 'en-US'], PTS: ['⭐ ', 'Points', 'en-US']
  };
  function money(v, code, signed) {
    const [sym, , loc] = CUR[code] || CUR.INR, whole = Math.round(v) === v;
    const body = sym + Math.abs(v).toLocaleString(loc, { minimumFractionDigits: whole ? 0 : 2, maximumFractionDigits: whole ? 0 : 2 });
    return v < 0 ? '−' + body : signed && v > 0 ? '+' + body : body;
  }

  return { today, add, wd, range, diff, weekStart, monthStart, monthEnd, addMonths, isDay, fmt, WD, toDate,
    ruleOn, current, scheduled, isDone, status, scheduleLabel, parseDays, normalize,
    ledger, summary, balanceSeries, byCategory, habitStats, dayProgress, rates, CUR, money };
})();
if (typeof module !== 'undefined') module.exports = Logic;
