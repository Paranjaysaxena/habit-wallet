/* Habit Wallet's database is the person's own Google Sheet, reached through their Google Sheets and Google Drive
   connectors in Claude. This file is the only one that talks to it (the same pattern as Bhook).

   - Which sheet to use is remembered in the artifact's private db (app/sheet), so it follows the person across devices.
   - A new sheet is a copy of the public template (TEMPLATE_ID). If that copy fails, an empty sheet is built from
     sheet-template.json instead.
   - Changes show at once, wait in an outbox kept in this browser, and are written by row id, so a retry never duplicates.
   - Rows typed straight into the sheet (habits, check-ins, spends) are picked up and given ids on the next load. */
const Store = (() => {
  const TEMPLATE_ID = '1-1DeArORkQzYQUcJhndkh7xb5N4ryLC11qksrXDWEMQ';
  const L = Logic, TEXT = s => "'" + String(s ?? ''), NUM = s => { const n = parseFloat(String(s ?? '').replace(/[^0-9.\-]/g, '')); return isFinite(n) ? n : 0; };
  const json = s => { try { return JSON.parse(s) || {}; } catch { return {}; } };
  const uid = p => p + Date.now().toString(36) + Math.random().toString(36).slice(2, 6);
  const sameDays = (a, b) => [...a].sort().join() === [...b].sort().join();
  const parseDays = t => /no days/i.test(t || '') ? [] : L.parseDays(t);

  /* Each table: tab, sheet id, last column, column holding the row id, and how a row is written */
  const T = {
    habits: { tab: 'Habits', gid: 1, end: 'L', id: 'K', row: h => { const r = h.rules[h.rules.length - 1];
      return [TEXT(h.name), TEXT(h.emoji), TEXT(L.scheduleLabel(r.days)), r.amount, r.deduct ? 'Yes' : 'No', h.start, h.archived || '', TEXT(h.note), TEXT(h.color), h.order, TEXT(h.id), TEXT(JSON.stringify({ rules: h.rules }))]; } },
    checkins: { tab: 'Check-ins', gid: 2, end: 'D', id: 'D', row: c => [c.d, TEXT(c.nm), TEXT(c.h), TEXT(c.h + '@' + c.d)] },
    spends: { tab: 'Spends', gid: 3, end: 'F', id: 'E', row: s => [s.date, s.amount, TEXT(s.catName), TEXT(s.note), TEXT(s.id), TEXT(s.created)] },
    cats: { tab: 'Categories', gid: 4, end: 'D', id: 'D', row: c => [TEXT(c.name), TEXT(c.emoji), TEXT(c.color), TEXT(c.id)] },
    sick: { tab: 'Sick days', gid: 5, end: 'B', id: 'A', row: s => [s.d, TEXT(s.note || '')] }
  };
  const TABLES = Object.keys(T);

  /* ---------- connection ---------- */
  const fail = (code, message) => Object.assign(Error(message || code), { code });
  function viaClaude(mcp) {
    const call = async (server, tool, args) => { const r = await mcp.callTool(server, tool, args); let p = r.payload; if (typeof p === 'string') p = json(p); return p?.content && !p.values && !p.id ? p.content : p; };
    const S = (tool, args) => call('Google Sheets', tool, args);
    return {
      get: async (id, range) => (await S('get_values', { spreadsheetId: id, range }))?.values || [],
      set: (id, range, values) => S('update_values', { spreadsheetId: id, range, values }),
      batch: (id, requests) => S('update_spreadsheet', { spreadsheetId: id, requests }),
      tabs: async id => ((await S('get_spreadsheet', { spreadsheetId: id, fields: ['sheets.properties'] }))?.sheets || []).map(s => s.properties),
      copy: async (fileId, title) => (await call('Google Drive', 'copy_file', { fileId, title }))?.id,
      create: async title => (await call('Google Drive', 'create_file', { title, contentMimeType: 'application/vnd.google-apps.spreadsheet' }))?.id
    };
  }

  /* ---------- state ---------- */
  // phase: boot, unavailable, welcome, setup, loading, ready, error
  const st = { phase: 'boot', error: null, progress: 0, step: '', cached: false, saving: false, pending: 0, saveError: null, loadedAt: 0, savedAt: 0, id: null };
  let io = null, ptr = null, hooks = {}, out = null, timer = 0, tries = 0, flushing = false, loading = false, base = null;
  const emptyOut = () => ({ habits: {}, checkins: {}, spends: {}, cats: {}, sick: {}, meta: {} });
  const ls = { get: k => { try { return JSON.parse(localStorage.getItem(k)); } catch { return null; } }, set: (k, v) => { try { localStorage.setItem(k, JSON.stringify(v)); return true; } catch { return false; } }, del: k => { try { localStorage.removeItem(k); } catch {} } };
  const keepOut = () => st.id && ls.set('hw-out-' + st.id, out);
  const tell = p => { Object.assign(st, p); st.pending = out ? Object.entries(out).reduce((n, [k, t]) => n + (k === 'meta' ? (t.settings ? 1 : 0) : Object.keys(t).length), 0) : 0; hooks.status?.(st); };
  out = emptyOut();

  function explain(e) {
    const c = e?.code, m = String(e?.message || '');
    if (navigator.onLine === false || c === 'offline') return { code: 'offline', title: 'You’re offline', text: 'Your changes are kept on this device and saved when you’re back online.', act: 'retry' };
    if (c === 'needs_reauth') return { code: c, title: 'Google needs you to sign in again', text: 'Reconnect Google Sheets and Google Drive in Claude’s connector settings, then try again.', act: 'retry' };
    if (['server_not_connected', 'selection_required', 'server_not_found'].includes(c)) return { code: c, title: 'Google Sheets isn’t connected', text: 'Connect Google Sheets and Google Drive in Claude’s connector settings, then try again.', act: 'retry' };
    if (['consent_required', 'not_in_manifest', 'approval_required', 'cancelled', 'not_granted'].includes(c)) return { code: c, title: 'Habit Wallet needs your permission', text: 'Allow access to Google Sheets and Google Drive when asked. It is used only for your Habit Wallet sheet.', act: 'retry' };
    if (c === 'blocked_by_policy') return { code: c, title: 'Google Sheets isn’t available here', text: 'Your connector or its settings don’t allow Habit Wallet to use it.', act: 'retry' };
    if (c === 'notours') return { code: c, title: 'That isn’t a Habit Wallet sheet', text: 'Pick a sheet made from the Habit Wallet template, or make a new one.', act: 'choose' };
    if (c === 'badlink') return { code: c, title: 'That link doesn’t look like a Google Sheet', text: 'Copy the address of the sheet from your browser and paste it here.', act: 'choose' };
    if (c === 'gone' || /not found|404|deleted|trash|permission|403|does not exist/i.test(m) && !/quota|rate/i.test(m)) return { code: 'gone', title: 'Your sheet can’t be opened', text: 'It may be in the bin, or owned by another Google account. Restore it in Google Drive and try again, or use a different sheet.', act: 'choose' };
    if (['server_unavailable', 'rate_limited', 'upstream_error', 'timeout'].includes(c) || /quota|rate|unavailable|timeout/i.test(m)) return { code: 'busy', title: 'Google Sheets isn’t answering', text: 'This is usually short. Try again in a moment.', act: 'retry', soon: true };
    return { code: 'other', title: 'Something went wrong with your sheet', text: 'Nothing is lost. Try again in a moment.', act: 'retry', detail: m.slice(0, 160) };
  }
  const crash = e => { console.warn('Habit Wallet store', e?.code, e?.message); tell({ phase: st.cached ? 'ready' : 'error', error: explain(e) }); };
  const withTimeout = (p, ms, code = 'timeout') => Promise.race([p, new Promise((_, no) => setTimeout(() => no(fail(code)), ms))]);

  /* ---------- start, connect, set up ---------- */
  async function start(h) {
    hooks = h; tell({});
    if (!window.claude?.use) return tell({ phase: 'unavailable' });
    const [mcp, db] = await withTimeout(Promise.all([window.claude.use('mcp').catch(() => null), window.claude.use('db').catch(() => null)]), 70000).catch(() => [null, null]);
    if (!mcp || !db) return tell({ phase: 'unavailable' });
    io = viaClaude(mcp); const doc = db.doc('app/sheet');
    ptr = { get: async () => { for (let t = 0; ; t++) try { const s = await withTimeout(doc.get(), 10000); if (!s.exists && s.metadata?.fromCache && t < 2) throw fail('unavailable'); return s.data()?.id || null; } catch (e) { if (t > 1) throw e; await new Promise(r => setTimeout(r, 900)); } }, set: id => doc.set({ id }) };
    const last = ls.get('hw-last'); if (last) useCache(last);
    open();
  }
  function useCache(id) {
    if (st.id !== id) { st.id = id; out = { ...emptyOut(), ...(ls.get('hw-out-' + id) || {}) }; st.cached = false; base = null; }
    const c = ls.get('hw-cache-' + id); if (c && !st.cached) { base = c; hooks.data(overlay(c)); tell({ cached: true, phase: 'ready' }); }
  }
  async function open() {
    tell({ error: null, phase: st.cached ? 'ready' : 'loading', step: 'Finding your sheet', progress: .1 });
    let id; try { id = await ptr.get(); } catch (e) { return crash(e); }
    if (!id) { st.cached = false; return tell({ phase: 'welcome' }); }
    ls.set('hw-last', id); useCache(id); await load();
  }
  const template = () => fetch('sheet-template.json').then(r => { if (!r.ok) throw fail('offline'); return r.json(); });
  async function create() {
    tell({ phase: 'setup', error: null, progress: .1, step: 'Copying the Habit Wallet template to your Google Drive' });
    try {
      let id = null;
      try { id = await io.copy(TEMPLATE_ID, 'Habit Wallet'); } catch (e) { if (['server_not_connected', 'consent_required', 'not_granted', 'cancelled', 'needs_reauth'].includes(e?.code)) throw e; console.warn('template copy failed, building instead', e?.message); }
      if (!id) {
        tell({ progress: .25, step: 'Making a new sheet in your Google Drive' });
        id = await io.create('Habit Wallet'); if (!id) throw fail('tool_error', 'No sheet id came back');
        const tpl = await template(); tell({ progress: .45, step: 'Setting up the tabs' });
        if (!(await io.tabs(id)).some(t => t.title === 'Settings')) await io.batch(id, tpl.requests);
        let i = 0; for (const v of tpl.values) { tell({ progress: .5 + .4 * i++ / tpl.values.length, step: 'Adding headings and categories' }); await io.set(id, v.range, v.values); }
      }
      tell({ progress: .95, step: 'Opening your new sheet' });
      await ptr.set(id); ls.set('hw-last', id); st.cached = false; useCache(id); await load();
    } catch (e) { crash(e); }
  }
  async function useSheet(link) {
    const id = String(link).match(/\/d\/([\w-]{20,})/)?.[1] || String(link).trim().match(/^[\w-]{20,}$/)?.[0];
    if (!id) return tell({ phase: 'welcome', error: explain(fail('badlink')) });
    tell({ phase: 'loading', error: null, step: 'Checking that sheet', progress: .2 });
    try {
      const v = await io.get(id, 'Settings!A2:B2').catch(e => { throw /parse range|unable to parse/i.test(e?.message) ? fail('notours') : e; });
      if (v[0]?.[0] !== 'Sheet version') throw fail('notours');
      await ptr.set(id); ls.set('hw-last', id); st.cached = false; useCache(id); await load();
    } catch (e) { tell({ phase: 'welcome', error: explain(e) }); }
  }
  const choose = () => tell({ phase: 'welcome', error: null });

  /* ---------- read ---------- */
  async function chunk(id, tab, end, a, b) {
    try { return await io.get(id, `'${tab}'!A${a}:${end}${b}`); }
    catch (e) { if (e?.code !== 'response_too_large' || b - a < 20) throw e; const m = (a + b) >> 1, x = await chunk(id, tab, end, a, m); while (x.length < m - a + 1) x.push([]); return x.concat(await chunk(id, tab, end, m + 1, b)); }
  }
  async function readTable(id, name) {
    const t = T[name], n = (await io.get(id, `'${t.tab}'!A2:A`)).length, idn = (await io.get(id, `'${t.tab}'!${t.id}2:${t.id}`)).length, rows = Math.max(n, idn);
    const jobs = []; for (let a = 2; a < rows + 2; a += 1500) jobs.push(chunk(id, t.tab, t.end, a, Math.min(rows + 1, a + 1499)));
    return (await Promise.all(jobs)).flat().map((r, i) => [i + 2, r]);
  }
  async function load() {
    if (loading || !st.id) return; loading = true; const id = st.id;
    tell({ error: null, phase: st.cached ? 'ready' : 'loading', step: 'Reading your sheet', progress: .3 });
    try {
      const set = await withTimeout(io.get(id, 'Settings!A1:B6'), 45000).catch(e => { if (/parse range|unable to parse/i.test(e?.message)) throw fail('notours'); throw e; });
      if (set[1]?.[0] !== 'Sheet version') throw fail('notours');
      tell({ step: 'Reading habits, check-ins and spends', progress: .55 });
      const [H, C, S, K, Q] = await withTimeout(Promise.all(TABLES.map(n => readTable(id, n))), 90000);
      if (id !== st.id) return;
      tell({ step: 'Working out your wallet', progress: .85 });
      const d = { habits: {}, checkins: {}, spends: {}, cats: {}, sick: {}, settings: {
        currency: L.CUR[String(set[2]?.[1] || '').trim().toUpperCase()] ? String(set[2][1]).trim().toUpperCase() : 'INR',
        startingBalance: NUM(set[3]?.[1]), weekStart: /sun/i.test(set[4]?.[1] || '') ? 7 : 1,
        theme: /light/i.test(set[5]?.[1] || '') ? 'light' : /dark/i.test(set[5]?.[1] || '') ? 'dark' : 'system' } };
      const fixes = [];
      for (const [n, r] of K) { if (!r[0]) continue; const cid = r[3] || 'c-' + r[0].toLowerCase().replace(/\W+/g, '-'); d.cats[cid] = { id: cid, name: r[0], emoji: r[1] || '💡', color: /^#[0-9a-f]{6}$/i.test(r[2] || '') ? r[2] : '#8A8F98' }; if (!r[3]) fixes.push(['cats', d.cats[cid], n]); }
      const t = L.today();
      for (const [n, r] of H) {
        if (!r[0]) continue;
        const x = json(r[11]), id0 = r[10] || uid('h'), start = L.isDay(r[5]) ? r[5] : t;
        const vis = { days: parseDays(r[2]), amount: NUM(r[3]), deduct: !/^no$/i.test(String(r[4] || '').trim()) };
        let rules = Array.isArray(x.rules) && x.rules.length ? x.rules.filter(q => L.isDay(q.from)).map(q => ({ from: q.from, days: (q.days || []).map(Number), amount: +q.amount || 0, deduct: q.deduct !== false })) : [{ from: start, ...vis }];
        if (!rules.length) rules = [{ from: start, ...vis }];
        const cur = rules[rules.length - 1], typed = !r[10];
        if (!typed && (!sameDays(cur.days, vis.days) || cur.amount !== vis.amount || cur.deduct !== vis.deduct)) rules.push({ from: start > t ? start : t, ...vis }); // edited by hand in the sheet: applies from today
        const h = L.normalize({ id: id0, name: r[0], emoji: r[1] || '⭐', color: /^#[0-9a-f]{6}$/i.test(r[8] || '') ? r[8] : '#7C5CFF', note: r[7] || '', start, archived: L.isDay(r[6]) ? r[6] : null, order: NUM(r[9]), rules: rules.filter((q, i) => !rules.slice(i + 1).some(z => z.from === q.from)), done: new Set() });
        delete h.done; d.habits[h.id] = h; if (typed || rules.length !== (x.rules || []).length) fixes.push(['habits', h, typed ? n : 0]);
      }
      const byName = Object.fromEntries(Object.values(d.habits).map(h => [h.name.trim().toLowerCase(), h]));
      for (const [n, r] of C) {
        if (!L.isDay(r[0])) continue;
        const h = d.habits[r[2]] || byName[String(r[1] || '').trim().toLowerCase()]; if (!h) continue;
        const c = { d: r[0], h: h.id, nm: h.name }, key = h.id + '@' + r[0];
        if (d.checkins[key]) continue; d.checkins[key] = c; if (r[3] !== key) fixes.push(['checkins', c, n]);
      }
      const catByName = Object.fromEntries(Object.values(d.cats).map(c => [c.name.toLowerCase(), c]));
      for (const [n, r] of S) {
        if (!L.isDay(r[0]) || !NUM(r[1])) continue;
        const cat = catByName[String(r[2] || '').trim().toLowerCase()] || d.cats.other || Object.values(d.cats)[0];
        const s = { id: r[4] || uid('s'), date: r[0], amount: Math.abs(NUM(r[1])), cat: cat?.id || 'other', catName: cat?.name || 'Other', note: r[3] || '', created: r[5] || new Date().toISOString() };
        d.spends[s.id] = s; if (!r[4]) fixes.push(['spends', s, n]);
      }
      for (const [, r] of Q) if (L.isDay(r[0])) d.sick[r[0]] = { d: r[0], note: r[1] || '' };
      base = d; ls.set('hw-cache-' + id, d) || ls.del('hw-cache-' + id);
      for (const [tb, v, n] of fixes) { const k = tb === 'checkins' ? v.h + '@' + v.d : v.id; if (!(k in out[tb])) { out[tb][k] = v; if (n) (out.meta.rows ||= {})[tb + '|' + k] = n; } }
      if (fixes.length) keepOut();
      hooks.data(overlay(d)); tell({ phase: 'ready', cached: true, loadedAt: Date.now(), error: null }); loading = false; schedule(300);
    } catch (e) { crash(e); } finally { loading = false; }
  }
  function overlay(d) {
    const o = structuredClone(d);
    for (const t of TABLES) for (const k in out[t]) out[t][k] ? o[t][k] = out[t][k] : delete o[t][k];
    if (out.meta.settings) o.settings = { ...o.settings, ...out.meta.settings };
    return o;
  }

  /* ---------- write ---------- */
  function put(table, id, value) { out[table][id] = value == null ? null : structuredClone(value); keepOut(); tell({}); if (base) hooks.data(overlay(base)); schedule(900); }
  function setSettings(s) { out.meta.settings = { ...(out.meta.settings || {}), ...s }; keepOut(); tell({}); if (base) hooks.data(overlay(base)); schedule(900); }
  function schedule(ms) { clearTimeout(timer); if (st.pending && st.id && st.loadedAt) timer = setTimeout(flush, ms); }
  async function flush() {
    clearTimeout(timer); if (flushing || !st.id || !st.pending) return; if (!st.loadedAt) return load();
    flushing = true; tell({ saving: true, saveError: null }); const id = st.id;
    try {
      for (const name of TABLES) {
        const ops = Object.entries(out[name]); if (!ops.length) continue;
        const t = T[name], wide = s => `'${t.tab}'!A${s}:${t.end}`;
        const col = c => io.get(id, `'${t.tab}'!${c}2:${c}`), [ids, first] = await Promise.all([col(t.id), t.id === 'A' ? Promise.resolve([]) : col('A')]);
        const at = {}; ids.forEach((r, i) => { if (r[0]) at[r[0]] = i + 2; });
        const done = [], add = [], del = [];
        const typed = out.meta.rows || {};
        for (const [k, v] of ops) { const tr = typed[name + '|' + k]; if (v && !at[k] && tr && !ids[tr - 2]?.[0] && first[tr - 2]?.[0] !== undefined) at[k] = tr;
          if (v && at[k]) { await io.set(id, wide(at[k]) + at[k], [t.row(v)]); done.push([k, v]); } else if (v) add.push([k, v]); else if (at[k]) del.push(at[k] - 1); else done.push([k, v]); }
        let next = Math.max(ids.length, first.length) + 2;
        for (let i = 0; i < add.length; i += 200) { const p = add.slice(i, i + 200); await io.set(id, wide(next) + (next + p.length - 1), p.map(x => t.row(x[1]))); next += p.length; done.push(...p); }
        if (del.length) { await io.batch(id, [...new Set(del)].sort((a, b) => b - a).map(i => ({ deleteDimension: { range: { sheetId: t.gid, dimension: 'ROWS', startIndex: i, endIndex: i + 1 } } }))); done.push(...ops.filter(x => !x[1])); }
        for (const [k, v] of done) { delete typed[name + '|' + k]; if (out[name][k] === v) { delete out[name][k]; v ? base[name][k] = v : delete base[name][k]; } }
        keepOut();
      }
      if (out.meta.rows && !Object.keys(out.meta.rows).length) delete out.meta.rows;
      const m = out.meta.settings;
      if (m) {
        const s = { ...base.settings, ...m };
        await io.set(id, 'Settings!B3:B6', [[s.currency], [s.startingBalance], [s.weekStart === 7 ? 'Sunday' : 'Monday'], [s.theme[0].toUpperCase() + s.theme.slice(1)]]);
        base.settings = s; if (out.meta.settings === m) delete out.meta.settings;
      }
      const bal = hooks.balance?.(); if (bal) await io.set(id, 'Summary!B4:C4', [[bal.value, TEXT('Written by the app on ' + new Date().toLocaleString('en-GB', { dateStyle: 'medium', timeStyle: 'short' }))]]);
      keepOut(); tries = 0; ls.set('hw-cache-' + id, base); tell({ saving: false, savedAt: Date.now() });
      if (st.pending) schedule(600);
    } catch (e) { console.warn('Habit Wallet save', e?.code, e?.message); const x = explain(e); tell({ saving: false, saveError: x }); if (x.soon && tries++ < 3) schedule(8000 * tries); }
    finally { flushing = false; }
  }

  /* Replaces everything in the sheet with an Android backup file */
  async function replaceAll(d) {
    if (!st.id || !io) throw fail('tool_error', 'No sheet'); const id = st.id;
    tell({ phase: 'setup', progress: .05, step: 'Clearing the sheet', error: null });
    try {
      const req = [];
      for (const name of TABLES) { const t = T[name], n = Math.max((await io.get(id, `'${t.tab}'!A2:A`)).length, (await io.get(id, `'${t.tab}'!${t.id}2:${t.id}`)).length); if (n) req.push({ deleteDimension: { range: { sheetId: t.gid, dimension: 'ROWS', startIndex: 1, endIndex: n + 1 } } }); }
      if (req.length) await io.batch(id, req);
      let i = 0;
      for (const name of TABLES) {
        const rows = Object.values(d[name]).map(T[name].row);
        for (let a = 0; a < rows.length; a += 400) { tell({ progress: .1 + .8 * (i + a / Math.max(rows.length, 1)) / TABLES.length, step: `Writing ${T[name].tab.toLowerCase()}` }); const p = rows.slice(a, a + 400); await io.set(id, `'${T[name].tab}'!A${a + 2}:${T[name].end}${a + 1 + p.length}`, p); }
        i++;
      }
      const s = d.settings; await io.set(id, 'Settings!B3:B6', [[s.currency], [s.startingBalance], [s.weekStart === 7 ? 'Sunday' : 'Monday'], [s.theme[0].toUpperCase() + s.theme.slice(1)]]);
      out = emptyOut(); keepOut(); st.cached = false; st.loadedAt = 0; ls.del('hw-cache-' + id);
      tell({ progress: .95, step: 'Reading it back' }); await load();
    } catch (e) { crash(e); }
  }

  addEventListener('online', () => { if (st.error || !st.loadedAt) { if (io && st.id) load(); } else flush(); });
  addEventListener('offline', () => tell({}));
  document.addEventListener('visibilitychange', () => { if (document.hidden) { if (st.pending) flush(); } else if (st.loadedAt && !st.pending && Date.now() - st.loadedAt > 12e4) load(); });
  return { start, open, create, choose, useSheet, put, setSettings, flush, replaceAll, reload: () => load(), uid,
    retry: () => st.phase === 'setup' || st.phase === 'boot' || !st.id ? open() : st.error || !st.loadedAt ? load() : flush(), st,
    get url() { return st.id && /^[\w-]+$/.test(st.id) ? `https://docs.google.com/spreadsheets/d/${st.id}/edit` : ''; },
    templateUrl: `https://docs.google.com/spreadsheets/d/${TEMPLATE_ID}/edit?usp=sharing` };
})();
