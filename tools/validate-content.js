// Prüft die Inhaltspakete (Format 2, siehe docs/inhaltsformat.md), bevor sie veröffentlicht werden.
// Aufruf: node tools/validate-content.js [ordner] [--release] [--deps=datei.json …] [--exports=datei.json]
//   ordner: eine Paketquelle. Ohne Angabe: $CONTENT_DIR, sonst content/, sonst das Beispielpaket der App.
//   --release: Entwürfe (status "draft") sind Fehler statt Warnungen (außer in Beispielpaketen).
//   --deps: IDs einer anderen Quelle, auf die diese verweist (ein Add-on etwa auf „core“).
//   --exports: schreibt die IDs dieser Quelle in eine Datei, die Add-ons als --deps benutzen.
const fs = require('fs'), path = require('path');
const args = process.argv.slice(2);
let release = args.includes('--release');
const root = path.join(__dirname, '..');
const opts = n => args.filter(a => a.startsWith(`--${n}=`)).map(a => a.slice(n.length + 3));
const unknownArg = args.find(a => a.startsWith('--') && a !== '--release' && !/^--(deps|exports)=./.test(a));
if (unknownArg) { console.error(`Unbekannte Option: ${unknownArg}`); process.exit(1); }
const dir = path.resolve(args.find(a => !a.startsWith('--')) || require('./content-dir.js')(root));
const deps = opts('deps').map(f => JSON.parse(fs.readFileSync(f, 'utf8')));
const errors = [], warn = [];
const err = (where, msg) => errors.push(`${where}: ${msg}`);

const STEP_TYPES = new Set(['check', 'explore.cardSearch', 'explore.doubling', 'predict', 'name', 'quiz', 'topology',
  'sort', 'match', 'subnet', 'trace', 'fill', 'bugline', 'stepper', 'gitgraph', 'sequence', 'estimate',
  'buckets', 'terminal', 'packet', 'sim']);
// Diese Typen kennt die App erst ab 0.5.0; ältere überspringen sie, dann fehlen Erklärungen
const STEPS_050 = new Set(['sort', 'match', 'subnet', 'trace']);
// … und diese erst ab 0.7.0
const STEPS_070 = new Set(['fill', 'bugline', 'stepper', 'gitgraph', 'sequence', 'estimate']);
// … und diese erst ab 0.8.0
const STEPS_080 = new Set(['buckets', 'terminal', 'packet', 'sim']);
const LANGS_080 = new Set(['ps', 'cmd']);
const LANGS = new Set(['pseudo', 'py', 'js', 'java', 'ts', 'go', 'cs', 'sql', 'bash', 'ps', 'cmd', 'text', 'yaml', 'http', 'hl7']);
const semver = v => (v || '0.0.0').split('.').map(Number);
const atLeast = (v, min) => { const a = semver(v), b = semver(min); for (let i = 0; i < 3; i++) if (a[i] !== b[i]) return a[i] > b[i]; return true; };
const IPV4 = /^(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(\.(25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/;
// Muss zu DeviceGlyph.known in Kernel/UI/Devices.swift passen
const IMAGES = new Set(['internet', 'router', 'switch', 'patchpanel', 'ap', 'modem', 'firewall', 'pc', 'laptop', 'printer',
  'server', 'nas', 'phone', 'konnektor', 'terminal', 'rj45', 'fiber', 'usv', 'rack', 'cable',
  'ct', 'mrt', 'xray', 'card', 'workstation', 'node']);
const LINK_STYLES = new Set(['wifi', 'vpn']);
const manifest = JSON.parse(fs.readFileSync(path.join(dir, 'manifest.json'), 'utf8'));
manifest.paths = manifest.paths || [];
if (manifest.sample === true) release = false;   // Beispielpakete dürfen Entwürfe enthalten, werden aber nie veröffentlicht
const dep = k => new Set(deps.flatMap(d => d[k] || []));
const depSections = dep('sections'), depAtoms = dep('atoms'), depAddons = dep('addons');
const depPaths = new Map(deps.flatMap(d => Object.entries(d.paths || {})));
const sections = Object.fromEntries(manifest.sections.map(s => [s.id, s]));
const codeRefs = new Set(Object.keys(manifest.code || {}));

if (manifest.format !== 2) err('manifest', `Format ${manifest.format}, erwartet 2`);
if (manifest.minApp !== undefined && !/^\d+\.\d+\.\d+$/.test(manifest.minApp)) err('manifest', `minApp ${manifest.minApp} ist keine Version x.y.z`);
const ID = /^[a-z0-9]+(-[a-z0-9]+)*$/;
const MIN_CONCEPT = 15;   // Zeichen; darunter ist es kein ganzer Satz
const MIN_VARIANTS = 2;   // nach einem Fehler muss anders gefragt werden können
if (!manifest.id || !ID.test(manifest.id)) err('manifest', 'id der Quelle fehlt oder ist ungültig');
for (const d of deps) if (d.id === manifest.id) err('manifest', `id ${d.id} ist schon vergeben`);
const depCode = new Set(deps.flatMap(d => d.code || []));
for (const c of codeRefs) if (depCode.has(c)) err('manifest', `Code-Beispiel ${c} gibt es schon in einer anderen Quelle`);
for (const c of depCode) codeRefs.add(c);
for (const p of manifest.paths) if (depPaths.has(p.id)) err('manifest', `Pfad ${p.id} gibt es schon in einer anderen Quelle`);
const seenSec = new Set();
for (const s of manifest.sections) {
  if (seenSec.has(s.id)) err('manifest', `Abschnitt doppelt: ${s.id}`);
  seenSec.add(s.id);
  if (depSections.has(s.id)) err('manifest', `Abschnitt ${s.id} gibt es schon in einer anderen Quelle`);
  for (const p of s.prereq || []) if (!sections[p] && !depSections.has(p)) err(`section ${s.id}`, `Voraussetzung fehlt: ${p}`);
}
const seenPaths = new Set();
for (const p of manifest.paths) {
  if (seenPaths.has(p.id)) err('manifest', `Pfad doppelt: ${p.id}`);
  seenPaths.add(p.id);
}
for (const p of manifest.paths) for (const s of p.sections) if (!sections[s]) err(`path ${p.id}`, `Abschnitt fehlt: ${s}`);

function checkQuestion(where, q, needsExplain = true) {
  if (!q || !q.prompt) return err(where, 'Frage ohne prompt');
  if (!['choice', 'fill'].includes(q.type)) return err(where, `unbekannter Fragetyp ${q.type}`);
  const opts = q.options || [];
  if (opts.length < 2) err(where, 'mindestens 2 Optionen');
  if (opts.some(o => typeof o.text !== 'string' || !o.text.trim())) err(where, 'jede Option braucht text');
  const ids = opts.map(o => o.id);
  if (ids.some(id => !id || !/^[a-z0-9]+$/.test(id))) err(where, 'jede Option braucht eine id aus a–z, 0–9');
  if (new Set(ids).size !== ids.length) err(where, 'Options-IDs doppelt');
  if (new Set(opts.map(o => o.text)).size !== opts.length) err(where, 'Optionstexte doppelt');
  const correct = opts.filter(o => o.correct === true);
  if (correct.length !== 1) err(where, `genau eine richtige Option nötig, gefunden ${correct.length}`);
  // Richtige Option deutlich länger als die falschen: dann lässt sie sich ohne Wissen erraten
  if (correct.length === 1 && opts.length >= 2) {
    const len = o => (o.text || '').length, right = len(correct[0]);
    const wrong = opts.filter(o => !o.correct).map(len), maxW = Math.max(...wrong), mean = wrong.reduce((a, b) => a + b, 0) / wrong.length;
    if (right > maxW && (right > 1.25 * mean || right - maxW >= 15))
      warn.push(`${where}: richtige Option deutlich länger als die falschen (${right} gegen Ø ${Math.round(mean)} Zeichen)`);
  }
  for (const o of opts) if (o.correct && o.why) err(where, `„why“ nur an falschen Optionen (${o.id})`);
  if (q.type === 'fill' && (!q.sentence || q.sentence.split('___').length !== 2)) err(where, 'fill braucht genau eine Lücke ___');
  if (q.format && !['code', 'text'].includes(q.format)) err(where, `format ${q.format} unbekannt`);
  if (q.code && !codeRefs.has(q.code)) err(where, `Code-Referenz fehlt: ${q.code}`);
  if (q.image !== undefined && !IMAGES.has(q.image)) err(where, `Bild ${q.image} unbekannt`);
  for (const k of ['prompt', 'explain', 'sentence']) if ((q[k] || '').includes('`')) err(where, `${k}: Backticks werden hier wörtlich angezeigt`);
  if (needsExplain && !q.explain) warn.push(`${where}: keine Erklärung`);
}

// Geräte und Verbindungen eines Netzplans (topology und trace); liefert die Geräte-IDs
function checkNetwork(w, st) {
  const nodes = st.nodes || [], ids = new Set(nodes.map(n => n.id));
  if (nodes.length < 2) err(w, `${st.type} braucht mindestens 2 Geräte`);
  if (ids.size !== nodes.length) err(w, 'Geräte-IDs doppelt');
  for (const n of nodes) {
    if (!n.id || !n.label) err(w, 'jedes Gerät braucht id und label');
    if (!IMAGES.has(n.kind)) err(w, `Gerät ${n.id}: Bild ${n.kind} unbekannt`);
    if (!(n.x >= 0 && n.x <= 1 && n.y >= 0 && n.y <= 1)) err(w, `Gerät ${n.id}: x und y müssen zwischen 0 und 1 liegen`);
  }
  for (const l of st.links || []) {
    if (!ids.has(l.a) || !ids.has(l.b)) err(w, `Verbindung ${l.a}–${l.b}: Gerät fehlt`);
    if (l.style !== undefined && !LINK_STYLES.has(l.style)) err(w, `Verbindungsstil ${l.style} unbekannt`);
  }
  return ids;
}

const str = v => typeof v === 'string' && v.trim() !== '';
const noTicks = (w, label, v) => { if (typeof v === 'string' && v.includes('`')) err(w, `${label}: Backticks werden hier wörtlich angezeigt`); };

// sort, match, subnet, trace (ab App 0.5.0, siehe docs/inhaltsformat.md)
function checkStep050(w, st) {
  if (!str(st.title)) err(w, 'title fehlt');
  if (!str(st.lead)) err(w, 'lead fehlt');
  noTicks(w, 'lead', st.lead);
  noTicks(w, 'explain', st.explain);
  if (st.explain !== undefined && !str(st.explain)) err(w, 'explain ist leer');
  if (st.type === 'sort') {
    const items = Array.isArray(st.items) ? st.items : [];
    if (items.length < 3 || items.length > 7) err(w, `sort braucht 3 bis 7 Einträge, gefunden ${items.length}`);
    for (const it of items) {
      if (!it || !str(it.id) || !str(it.text)) { err(w, 'jeder Eintrag braucht id und text'); continue; }
      noTicks(w, `Eintrag ${it.id}`, it.text);
    }
    if (new Set(items.map(it => it && it.id)).size !== items.length) err(w, 'Eintrags-IDs doppelt');
    if (new Set(items.map(it => it && it.text)).size !== items.length) err(w, 'Eintragstexte doppelt');
  }
  if (st.type === 'match') {
    const pairs = Array.isArray(st.pairs) ? st.pairs : [];
    if (pairs.length < 2 || pairs.length > 6) err(w, `match braucht 2 bis 6 Paare, gefunden ${pairs.length}`);
    for (const p of pairs) {
      if (!p || !str(p.id) || !str(p.left) || !str(p.right)) { err(w, 'jedes Paar braucht id, left und right'); continue; }
      noTicks(w, `Paar ${p.id} left`, p.left);
      noTicks(w, `Paar ${p.id} right`, p.right);
    }
    if (new Set(pairs.map(p => p && p.id)).size !== pairs.length) err(w, 'Paar-IDs doppelt');
    if (new Set(pairs.map(p => p && p.left)).size !== pairs.length) err(w, 'left-Texte doppelt');
    if (new Set(pairs.map(p => p && p.right)).size !== pairs.length) err(w, 'right-Texte doppelt');
  }
  if (st.type === 'subnet') {
    if (typeof st.address !== 'string' || !IPV4.test(st.address)) err(w, `address ${st.address} ist keine IPv4-Adresse`);
    const min = st.min ?? 8, max = st.max ?? 30;
    for (const [k, v] of [['prefix', st.prefix], ['min', min], ['max', max]]) if (!Number.isInteger(v)) err(w, `${k} muss eine ganze Zahl sein`);
    if (!(8 <= min && min <= st.prefix && st.prefix <= max && max <= 30)) err(w, `es muss gelten 8 ≤ min (${min}) ≤ prefix (${st.prefix}) ≤ max (${max}) ≤ 30`);
    if (st.ask !== undefined) {
      if (!st.ask || !str(st.ask.prompt)) err(w, 'ask.prompt fehlt');
      else noTicks(w, 'ask.prompt', st.ask.prompt);
      if (!Number.isInteger(st.ask?.prefix) || st.ask.prefix < min || st.ask.prefix > max) err(w, `ask.prefix ${st.ask?.prefix} liegt nicht zwischen min und max`);
      noTicks(w, 'ask.explain', st.ask?.explain);
    }
  }
  if (st.type === 'trace') {
    const ids = checkNetwork(w, st);
    const links = new Set((st.links || []).flatMap(l => [`${l.a}|${l.b}`, `${l.b}|${l.a}`]));
    const hops = Array.isArray(st.hops) ? st.hops : [];
    if (hops.length < 2 || hops.length > 10) err(w, `trace braucht 2 bis 10 hops, gefunden ${hops.length}`);
    hops.forEach((h, j) => {
      const hw = `${w} hop ${j + 1}`;
      if (!h || !ids.has(h.at)) return err(hw, `at ${h && h.at} ist kein Gerät`);
      if (!str(h.text)) err(hw, 'text fehlt');
      if (j > 0 && hops[j - 1] && !links.has(`${hops[j - 1].at}|${h.at}`)) err(hw, `keine Verbindung ${hops[j - 1].at}–${h.at}`);
      if (h.ask !== undefined) {
        if (!h.ask || !str(h.ask.prompt)) err(hw, 'ask.prompt fehlt');
        else noTicks(hw, 'ask.prompt', h.ask.prompt);
        if (!ids.has(h.ask?.answer)) err(hw, `ask.answer ${h.ask?.answer} ist kein Gerät`);
      }
    });
  }
}

// fill, bugline, stepper, gitgraph, sequence, estimate (ab App 0.7.0, siehe docs/inhaltsformat.md)
const isObj = v => v !== null && typeof v === 'object' && !Array.isArray(v);
const list = v => Array.isArray(v) ? v : [];
const dupes = xs => xs.length !== new Set(xs).size;
const between = (w, label, n, lo, hi) => { if (n < lo || n > hi) err(w, `${label}: ${lo} bis ${hi} nötig, gefunden ${n}`); };
// Zeilenzahl des Codes, 0 wenn er fehlt oder leer ist
function codeLines(w, code, lo, hi) {
  if (!str(code)) { err(w, 'code fehlt'); return 0; }
  const n = code.split('\n').length;
  between(w, 'code-Zeilen', n, lo, hi);
  return n;
}
const lineIn = (n, max) => Number.isInteger(n) && n >= 1 && n <= max;

// Ein Git-Graph: Commits in zeitlicher Reihenfolge, Etiketten, HEAD
function checkGraph(w, g) {
  if (!isObj(g)) return err(w, 'Graph fehlt');
  const commits = list(g.commits), seen = new Set();
  between(w, 'commits', commits.length, 1, 10);
  for (const c of commits) {
    if (!isObj(c) || !str(c.id)) { err(w, 'jeder Commit braucht eine id'); continue; }
    const cw = `${w} commit ${c.id}`;
    if (c.id.length > 4) err(cw, 'id höchstens 4 Zeichen');
    if (seen.has(c.id)) err(cw, 'id doppelt');
    if (!str(c.lane)) err(cw, 'lane fehlt');
    noTicks(cw, 'lane', c.lane);
    if (c.parents !== undefined && !Array.isArray(c.parents)) err(cw, 'parents muss eine Liste sein');
    const ps = list(c.parents);
    if (ps.length > 2) err(cw, `höchstens 2 parents, gefunden ${ps.length}`);
    if (dupes(ps)) err(cw, 'parents doppelt');
    for (const p of ps) if (!seen.has(p)) err(cw, `Elter ${p} fehlt oder steht nicht vorher`);
    if (c.msg !== undefined && !str(c.msg)) err(cw, 'msg ist leer');
    if (typeof c.msg === 'string' && c.msg.length > 20) err(cw, `msg höchstens 20 Zeichen, hat ${c.msg.length}`);
    noTicks(cw, 'msg', c.msg);
    seen.add(c.id);
  }
  if (g.refs !== undefined && !isObj(g.refs)) err(w, 'refs muss ein Objekt Branch → Commit sein');
  const refs = isObj(g.refs) ? g.refs : {};
  for (const [b, c] of Object.entries(refs)) {
    noTicks(w, `Branch ${b}`, b);
    if (!seen.has(c)) err(w, `refs: ${b} zeigt auf ${c}, den Commit gibt es nicht`);
  }
  if (!str(g.head)) err(w, 'head fehlt');
  else if (!(g.head in refs) && !seen.has(g.head)) err(w, `head ${g.head} ist weder ein Branch aus refs noch ein Commit`);
}

// Gemeinsame Felder der Schritte ab 0.7.0
function stepBasics(w, st) {
  if (!str(st.title)) err(w, 'title fehlt');
  if (!str(st.lead)) err(w, 'lead fehlt');
  if (st.note !== undefined && !str(st.note)) err(w, 'note ist leer');
  if (!str(st.explain)) err(w, 'explain fehlt');
  for (const k of ['title', 'lead', 'note', 'explain']) noTicks(w, k, st[k]);
  if (st.lang !== undefined && !LANGS.has(st.lang)) err(w, `lang ${st.lang} unbekannt (erlaubt: ${[...LANGS].join(', ')})`);
}

function checkStep070(w, st) {
  stepBasics(w, st);

  if (st.type === 'fill') {
    const n = codeLines(w, st.code, 1, 15);
    const holes = n ? [...st.code.matchAll(/\{\{(.*?)\}\}/g)].map(m => m[1]) : [];
    for (const h of holes) if (!/^[a-z0-9]+$/.test(h)) err(w, `Lücke {{${h}}}: id nur aus a–z, 0–9`);
    for (const h of new Set(holes)) if (holes.filter(x => x === h).length > 1) err(w, `Lücke {{${h}}} steht mehrfach im Code`);
    const ids = new Set(holes);
    if (n) between(w, 'Lücken', ids.size, 1, 5);
    const blanks = list(st.blanks);
    for (const b of blanks) {
      if (!isObj(b) || !str(b.id) || !str(b.answer)) { err(w, 'jede Lücke in blanks braucht id und answer'); continue; }
      if (n && !ids.has(b.id)) err(w, `blanks: {{${b.id}}} steht nicht im Code`);
      if (b.hint !== undefined && !str(b.hint)) err(w, `blanks ${b.id}: hint ist leer`);
      noTicks(w, `blanks ${b.id} hint`, b.hint);
    }
    const bids = blanks.filter(isObj).map(b => b.id);
    if (dupes(bids)) err(w, 'blanks-IDs doppelt');
    for (const h of ids) if (!bids.includes(h)) err(w, `Lücke {{${h}}} fehlt in blanks`);
    const tiles = list(st.tiles);
    between(w, 'tiles', tiles.length, 3, 8);
    if (tiles.some(t => !str(t))) err(w, 'jede Kachel braucht Text');
    if (dupes(tiles)) err(w, 'Kacheln doppelt');
    const answers = new Set(blanks.filter(isObj).map(b => b.answer));
    for (const a of answers) if (str(a) && !tiles.includes(a)) err(w, `Antwort ${a} fehlt unter tiles`);
    if (tiles.length && tiles.every(t => answers.has(t))) err(w, 'mindestens eine Kachel darf keine Antwort sein');
  }

  if (st.type === 'bugline') {
    const n = codeLines(w, st.code, 2, 15);
    if (n && !lineIn(st.answer, n)) err(w, `answer ${st.answer} ist keine Zeile 1 bis ${n}`);
    if (st.notes === undefined) warn.push(`${w}: bugline ohne notes, falsche Zeilen zeigen nur „Diese Zeile ist in Ordnung.“`);
    else if (!isObj(st.notes)) err(w, 'notes muss ein Objekt Zeilennummer → Text sein');
    else for (const [k, v] of Object.entries(st.notes)) {
      if (!/^[1-9]\d*$/.test(k) || (n && +k > n)) err(w, `notes: ${k} ist keine Zeile 1 bis ${n}`);
      if (!str(v)) err(w, `notes ${k} ist leer`);
      noTicks(w, `notes ${k}`, v);
    }
    if (st.fix !== undefined && !str(st.fix)) err(w, 'fix ist leer');
  }

  if (st.type === 'stepper') {
    const n = st.code === undefined ? 0 : codeLines(w, st.code, 1, 15);
    const vars = list(st.vars);
    between(w, 'vars', vars.length, 1, 5);
    if (vars.some(v => !str(v))) err(w, 'jede Variable in vars braucht einen Namen');
    if (dupes(vars)) err(w, 'vars doppelt');
    for (const v of vars) noTicks(w, `vars ${v}`, v);
    const frames = list(st.frames);
    between(w, 'frames', frames.length, 2, 12);
    let asks = 0;
    frames.forEach((f, j) => {
      const fw = `${w} frame ${j + 1}`;
      if (!isObj(f)) return err(fw, 'Frame ist kein Objekt');
      if (st.code !== undefined) { if (n && !lineIn(f.line, n)) err(fw, `line ${f.line} ist keine Zeile 1 bis ${n}`); }
      else if (f.line !== undefined) err(fw, 'line ohne code');
      const vals = isObj(f.values) ? f.values : null;
      if (!vals) err(fw, 'values fehlt');
      else {
        for (const v of vars) if (typeof vals[v] !== 'string') err(fw, `values.${v} fehlt (Text, „–“ für noch nicht belegt)`);
        for (const k of Object.keys(vals)) if (!vars.includes(k)) err(fw, `values.${k} steht nicht in vars`);
      }
      if (f.text !== undefined && !str(f.text)) err(fw, 'text ist leer');
      noTicks(fw, 'text', f.text);
      if (f.stack !== undefined) {
        if (!Array.isArray(f.stack) || f.stack.some(x => !str(x))) err(fw, 'stack muss eine Liste von Texten sein');
        else for (const x of f.stack) noTicks(fw, 'stack', x);
      }
      if (f.ask === undefined) return;
      asks++;
      const a = f.ask;
      if (!isObj(a)) return err(fw, 'ask ist kein Objekt');
      if (!vars.includes(a.var)) err(fw, `ask.var ${a.var} steht nicht in vars`);
      const o = list(a.options);
      between(fw, 'ask.options', o.length, 2, 4);
      if (o.some(x => !str(x))) err(fw, 'jede Option in ask.options braucht Text');
      if (dupes(o)) err(fw, 'ask.options doppelt');
      if (!o.includes(a.answer)) err(fw, `ask.answer ${a.answer} steht nicht unter ask.options`);
      if (vals && vars.includes(a.var) && a.answer !== vals[a.var]) err(fw, `ask.answer ${a.answer} ist nicht der Wert von ${a.var} (${vals[a.var]})`);
      if (a.why !== undefined && !str(a.why)) err(fw, 'ask.why ist leer');
      noTicks(fw, 'ask.why', a.why);
    });
    if (!asks) err(w, 'stepper braucht mindestens einen Frame mit ask');
  }

  if (st.type === 'gitgraph') {
    checkGraph(`${w} before`, st.before);
    const cmds = list(st.commands);
    between(w, 'commands', cmds.length, 1, 4);
    if (cmds.some(c => !str(c))) err(w, 'jede Zeile in commands braucht Text');
    if (st.options === undefined) {
      if (st.after === undefined) err(w, 'ohne options ist after Pflicht');
      else checkGraph(`${w} after`, st.after);
      if (st.answer !== undefined) err(w, 'answer ohne options');
    } else {
      if (st.after !== undefined) err(w, 'after und options schließen sich aus');
      const o = list(st.options);
      between(w, 'options', o.length, 2, 4);
      for (const x of o) {
        if (!isObj(x) || !str(x.id)) { err(w, 'jede Option braucht eine id'); continue; }
        checkGraph(`${w} option ${x.id}`, x.graph);
        if (x.why !== undefined && !str(x.why)) err(w, `option ${x.id}: why ist leer`);
        noTicks(w, `option ${x.id} why`, x.why);
        if (x.id === st.answer && x.why !== undefined) err(w, `„why“ nur an falschen Optionen (${x.id})`);
        if (x.id !== st.answer && x.why === undefined) warn.push(`${w}: falsche Option ${x.id} ohne why`);
      }
      const ids = o.filter(isObj).map(x => x.id);
      if (dupes(ids)) err(w, 'Options-IDs doppelt');
      if (!ids.includes(st.answer)) err(w, `answer ${st.answer} ist keine Option`);
    }
  }

  if (st.type === 'sequence') {
    const actors = list(st.actors);
    between(w, 'actors', actors.length, 2, 4);
    for (const a of actors) {
      if (!isObj(a) || !str(a.id) || !str(a.label)) { err(w, 'jeder Akteur braucht id und label'); continue; }
      if (a.label.length > 14) err(w, `Akteur ${a.id}: label höchstens 14 Zeichen, hat ${a.label.length}`);
      noTicks(w, `Akteur ${a.id} label`, a.label);
    }
    const aids = new Set(actors.filter(isObj).map(a => a.id));
    if (aids.size !== actors.length) err(w, 'Akteur-IDs doppelt');
    const msgs = list(st.messages);
    between(w, 'messages', msgs.length, 3, 8);
    for (const m of msgs) {
      if (!isObj(m) || !str(m.id) || !str(m.text)) { err(w, 'jede Nachricht braucht id und text'); continue; }
      if (!aids.has(m.from) || !aids.has(m.to)) err(w, `Nachricht ${m.id}: Akteur ${aids.has(m.from) ? m.to : m.from} fehlt`);
      else if (m.from === m.to) err(w, `Nachricht ${m.id}: from und to sind gleich`);
      if (m.text.length > 40) err(w, `Nachricht ${m.id}: text höchstens 40 Zeichen, hat ${m.text.length}`);
      noTicks(w, `Nachricht ${m.id}`, m.text);
    }
    const mids = msgs.filter(isObj).map(m => m.id);
    if (dupes(mids)) err(w, 'Nachrichten-IDs doppelt');
    if (st.fixed !== undefined) {
      const fx = list(st.fixed);
      if (!Array.isArray(st.fixed)) err(w, 'fixed muss eine Liste sein');
      for (const f of fx) if (!mids.includes(f)) err(w, `fixed: Nachricht ${f} fehlt`);
      if (dupes(fx)) err(w, 'fixed doppelt');
      if (msgs.length && new Set(fx).size >= msgs.length) err(w, 'fixed darf nicht alle Nachrichten enthalten');
    }
  }

  if (st.type === 'estimate') {
    const num = v => typeof v === 'number' && Number.isFinite(v);
    for (const k of ['prompt', 'unit']) {
      if (st[k] !== undefined && !str(st[k])) err(w, `${k} ist leer`);
      noTicks(w, k, st[k]);
    }
    const scale = st.scale ?? 'lin';
    if (!['lin', 'log'].includes(scale)) err(w, `scale ${st.scale} unbekannt (lin oder log)`);
    const { min, max, answer } = st;
    for (const [k, v] of [['min', min], ['max', max], ['answer', answer]]) if (!num(v)) err(w, `${k} muss eine Zahl sein`);
    const okNums = num(min) && num(max) && num(answer);
    if (okNums && !(min < answer && answer < max)) err(w, `es muss gelten min (${min}) < answer (${answer}) < max (${max})`);
    if (scale === 'log' && num(min) && min <= 0) err(w, 'bei scale log muss min größer als 0 sein');
    const t = st.tolerance;
    let lo, hi;
    if (!isObj(t) || ('abs' in t) === ('factor' in t)) err(w, 'tolerance braucht genau eins von abs und factor');
    else if ('abs' in t) {
      if (!num(t.abs) || t.abs < 0) err(w, 'tolerance.abs muss eine Zahl ≥ 0 sein');
      else if (num(answer)) [lo, hi] = [answer - t.abs, answer + t.abs];
    } else {
      if (!num(t.factor) || t.factor <= 1) err(w, 'tolerance.factor muss größer als 1 sein');
      else if (num(answer)) [lo, hi] = [answer / t.factor, answer * t.factor];
    }
    // Fenster auf den Reglerweg beschnitten, bei log in Logarithmen gemessen
    const logOk = scale !== 'log' || (num(min) && min > 0);
    if (lo !== undefined && okNums && min < max && logOk) {
      const f = scale === 'log' ? Math.log : x => x;
      lo = Math.max(lo, min); hi = Math.min(hi, max);
      const share = (f(hi) - f(lo)) / (f(max) - f(min));
      if (share > 1 / 3 + 1e-9) err(w, `Toleranzfenster deckt ${Math.round(share * 100)} % des Reglerwegs ab, höchstens ein Drittel`);
    }
    if (st.start !== undefined && !(num(st.start) && num(min) && num(max) && st.start >= min && st.start <= max)) err(w, `start ${st.start} liegt nicht zwischen min und max`);
    if (st.step !== undefined) {
      if (scale === 'log') err(w, 'step gibt es nur bei scale lin');
      else if (!num(st.step) || st.step <= 0) err(w, 'step muss größer als 0 sein');
    }
    if (st.decimals !== undefined && !(Number.isInteger(st.decimals) && st.decimals >= 0 && st.decimals <= 2)) err(w, 'decimals muss 0, 1 oder 2 sein');
  }
}

// buckets, terminal, packet, sim (ab App 0.8.0, siehe docs/inhaltsformat.md)
// Optionaler Text: wenn vorhanden, nicht leer, höchstens max Zeichen, ohne Backticks
function optText(w, label, v, max) {
  if (v === undefined) return;
  if (!str(v)) return err(w, `${label} ist leer`);
  if (max && v.length > max) err(w, `${label} höchstens ${max} Zeichen, hat ${v.length}`);
  noTicks(w, label, v);
}
// Pflichttext: wie optText, fehlt er, ist das ein Fehler
function reqText(w, label, v, max) {
  if (v === undefined) return err(w, `${label} fehlt`);
  optText(w, label, v, max);
}
const num = v => typeof v === 'number' && Number.isFinite(v);

function checkStep080(w, st) {
  stepBasics(w, st);

  if (st.type === 'buckets') {
    const bs = list(st.buckets);
    between(w, 'buckets', bs.length, 2, 4);
    for (const b of bs) {
      if (!isObj(b) || !str(b.id)) { err(w, 'jeder Eimer braucht eine id'); continue; }
      reqText(w, `Eimer ${b.id} label`, b.label, 24);
    }
    const bids = bs.filter(isObj).map(b => b.id);
    if (dupes(bids)) err(w, 'Eimer-IDs doppelt');
    const items = list(st.items);
    between(w, 'items', items.length, 4, 10);
    const count = new Map(bids.map(b => [b, 0]));
    for (const it of items) {
      if (!isObj(it) || !str(it.id)) { err(w, 'jedes Element braucht eine id'); continue; }
      reqText(w, `Element ${it.id} text`, it.text, 60);
      if (!count.has(it.bucket)) err(w, `Element ${it.id}: Eimer ${it.bucket} fehlt`);
      else count.set(it.bucket, count.get(it.bucket) + 1);
      optText(w, `Element ${it.id} why`, it.why);
    }
    if (dupes(items.filter(isObj).map(it => it.id))) err(w, 'Element-IDs doppelt');
    for (const [b, n] of count) if (!n) err(w, `Eimer ${b} bekommt kein Element`);
    const most = Math.max(0, ...count.values());
    if (items.length && most / items.length > 0.7)
      warn.push(`${w}: ein Eimer hat ${most} von ${items.length} Elementen (über 70 %), das lässt sich raten`);
  }

  if (st.type === 'terminal') {
    optText(w, 'prompt', st.prompt);
    optText(w, 'intro', st.intro);
    const turns = list(st.turns);
    between(w, 'turns', turns.length, 1, 5);
    turns.forEach((t, j) => {
      const tw = `${w} turn ${j + 1}`;
      if (!isObj(t)) return err(tw, 'Turn ist kein Objekt');
      reqText(tw, 'task', t.task);
      optText(tw, 'after', t.after);
      const o = list(t.options);
      between(tw, 'options', o.length, 2, 4);
      let oks = 0;
      for (const x of o) {
        if (!isObj(x) || !str(x.cmd)) { err(tw, 'jede Option braucht cmd'); continue; }
        if (x.cmd.includes('\n')) err(tw, `cmd ${x.cmd.split('\n')[0]}…: nur eine Zeile`);
        if (x.cmd.length > 70) err(tw, `cmd höchstens 70 Zeichen, hat ${x.cmd.length}: ${x.cmd.slice(0, 30)}…`);
        if (typeof x.out !== 'string') err(tw, `${x.cmd}: out fehlt (Text, darf leer sein)`);
        else if (x.out.split('\n').length > 15) err(tw, `${x.cmd}: out höchstens 15 Zeilen, hat ${x.out.split('\n').length}`);
        if (x.ok !== undefined && typeof x.ok !== 'boolean') err(tw, `${x.cmd}: ok muss true oder false sein`);
        optText(tw, `${x.cmd} why`, x.why);
        if (x.ok === true) oks++;
        else if (x.why === undefined) warn.push(`${tw}: falsche Option ${x.cmd} ohne why`);
      }
      if (dupes(o.filter(isObj).map(x => x.cmd))) err(tw, 'cmd doppelt');
      if (oks !== 1) err(tw, `genau eine Option mit ok: true nötig, gefunden ${oks}`);
    });
  }

  if (st.type === 'packet') {
    optText(w, 'name', st.name);
    optText(w, 'unit', st.unit, 10);
    const width = st.width;
    const wOk = Number.isInteger(width) && width >= 1 && width <= 32;
    if (!wOk) err(w, `width ${width} muss eine ganze Zahl von 1 bis 32 sein`);
    if (st.hide !== undefined && typeof st.hide !== 'boolean') err(w, 'hide muss true oder false sein');
    const fields = list(st.fields);
    between(w, 'fields', fields.length, 2, 24);
    let col = 0;   // Spalte, in der das nächste Feld beginnt
    for (const f of fields) {
      if (!isObj(f) || !str(f.id)) { err(w, 'jedes Feld braucht eine id'); continue; }
      const fw = `${w} feld ${f.id}`;
      reqText(fw, 'label', f.label, 24);
      if (f.value !== undefined) {
        if (!str(f.value)) err(fw, 'value ist leer');
        else if (f.value.length > 40) err(fw, `value höchstens 40 Zeichen, hat ${f.value.length}`);
      }
      optText(fw, 'note', f.note);
      if (!Number.isInteger(f.span) || f.span < 1) { err(fw, `span ${f.span} muss eine ganze Zahl ≥ 1 sein`); continue; }
      if (!wOk) continue;
      // Ein Feld passt in den Rest der Zeile oder beginnt am Zeilenanfang und belegt ganze Zeilen
      if (f.span <= width - col) col = (col + f.span) % width;
      else if (col === 0 && f.span % width === 0) col = 0;
      else err(fw, `span ${f.span} passt nicht ins Raster: beginnt in Spalte ${col}, Zeile hat ${width}` +
        (col === 0 ? ', mehrzeilige Felder brauchen ein Vielfaches von width' : ''));
    }
    const fids = fields.filter(isObj).map(f => f.id);
    if (dupes(fids)) err(w, 'Feld-IDs doppelt');
    const asks = list(st.asks);
    between(w, 'asks', asks.length, 1, 6);
    asks.forEach((a, j) => {
      const aw = `${w} ask ${j + 1}`;
      if (!isObj(a)) return err(aw, 'ask ist kein Objekt');
      reqText(aw, 'q', a.q);
      if (!fids.includes(a.answer)) err(aw, `answer ${a.answer} ist kein Feld`);
      optText(aw, 'why', a.why);
    });
  }

  if (st.type === 'sim') {
    const c = st.control;
    let values = [];
    if (!isObj(c)) err(w, 'control fehlt');
    else {
      reqText(w, 'control.label', c.label, 24);
      optText(w, 'control.unit', c.unit);
      values = list(c.values);
      between(w, 'control.values', values.length, 2, 12);
      if (values.some(v => !str(v))) err(w, 'jeder Wert in control.values braucht Text');
      if (dupes(values)) err(w, 'control.values doppelt');
      for (const v of values) noTicks(w, `control.values ${v}`, v);
      if (c.start !== undefined && !(Number.isInteger(c.start) && c.start >= 0 && c.start < values.length))
        err(w, `control.start ${c.start} ist kein Index 0 bis ${values.length - 1}`);
    }
    const metrics = list(st.metrics);
    between(w, 'metrics', metrics.length, 1, 4);
    for (const m of metrics) {
      if (!isObj(m) || !str(m.id)) { err(w, 'jede Metrik braucht eine id'); continue; }
      reqText(w, `Metrik ${m.id} label`, m.label, 24);
      optText(w, `Metrik ${m.id} unit`, m.unit);
      if (m.max !== undefined && !(num(m.max) && m.max > 0)) err(w, `Metrik ${m.id}: max muss eine Zahl > 0 sein`);
    }
    const ms = metrics.filter(m => isObj(m) && str(m.id));
    if (dupes(ms.map(m => m.id))) err(w, 'Metrik-IDs doppelt');
    const states = list(st.states);
    if (!Array.isArray(st.states)) err(w, 'states fehlt');
    else if (isObj(c) && states.length !== values.length) err(w, `states: ${values.length} nötig (eins je control.values), gefunden ${states.length}`);
    const hasNumber = new Set();
    states.forEach((s, j) => {
      const sw = `${w} state ${j + 1}`;
      if (!isObj(s) || !isObj(s.values)) return err(sw, 'values fehlt');
      for (const m of ms) {
        const v = s.values[m.id];
        if (num(v)) hasNumber.add(m.id);
        else if (m.max !== undefined) err(sw, `values.${m.id} muss eine Zahl sein (Metrik mit max)`);
        else if (!str(v)) err(sw, `values.${m.id} fehlt (Zahl oder Text)`);
        else noTicks(sw, `values.${m.id}`, v);
      }
      for (const k of Object.keys(s.values)) if (!ms.some(m => m.id === k)) err(sw, `values.${k} ist keine Metrik`);
      optText(sw, 'text', s.text);
    });
    for (const m of ms) if (m.max === undefined && states.length && !hasNumber.has(m.id))
      warn.push(`${w}: Metrik ${m.id} hat weder max noch eine Zahl, sie zeigt nur Text`);
    const a = st.ask;
    if (!isObj(a)) err(w, 'ask fehlt');
    else {
      reqText(w, 'ask.q', a.q);
      optText(w, 'ask.why', a.why);
      if ((a.options === undefined) === (a.pick === undefined)) err(w, 'ask braucht genau eins von options und pick');
      else if (a.options !== undefined) {
        const o = list(a.options);
        between(w, 'ask.options', o.length, 2, 4);
        if (o.some(x => !str(x))) err(w, 'jede Option in ask.options braucht Text');
        if (dupes(o)) err(w, 'ask.options doppelt');
        for (const x of o) noTicks(w, 'ask.options', x);
        if (!o.includes(a.answer)) err(w, `ask.answer ${a.answer} steht nicht unter ask.options`);
      } else {
        const p = list(a.pick);
        if (!p.length) err(w, 'ask.pick muss eine nicht leere Liste sein');
        if (dupes(p)) err(w, 'ask.pick doppelt');
        for (const x of p) if (!values.includes(x)) err(w, `ask.pick: ${x} steht nicht unter control.values`);
        if (values.length && values.every(v => p.includes(v))) err(w, 'ask.pick darf nicht alle Werte enthalten');
        if (a.answer !== undefined) err(w, 'ask.answer gibt es nur mit options');
      }
    }
  }
}

let uses050 = null, uses070 = null, uses080 = null;
const allAtoms = new Map();
for (const ref of manifest.packs) {
  const file = path.join(dir, ref.file);
  if (path.basename(ref.file) !== ref.file || ref.file.startsWith('.')) { err(`pack ${ref.section}`, `Dateiname ungültig: ${ref.file}`); continue; }
  if (!fs.existsSync(file)) { err(`pack ${ref.section}`, `Datei fehlt: ${ref.file}`); continue; }
  const pack = JSON.parse(fs.readFileSync(file, 'utf8'));
  const sec = sections[pack.section];
  if (!sec) err(ref.file, `Abschnitt unbekannt: ${pack.section}`);
  if (pack.section !== ref.section) err(ref.file, `Abschnitt ${pack.section} passt nicht zum Manifest (${ref.section})`);
  if (pack.version !== ref.version) err(ref.file, `Version ${pack.version} passt nicht zum Manifest (${ref.version})`);
  const local = new Set();
  for (const a of pack.atoms) {
    if (!ID.test(a.id)) err(ref.file, `Atom-ID ungültig: ${a.id}`);
    if (allAtoms.has(a.id)) err(ref.file, `Atom-ID doppelt: ${a.id}`);
    if (depAtoms.has(a.id)) err(ref.file, `Atom ${a.id} gibt es schon in einer anderen Quelle`);
    allAtoms.set(a.id, a); local.add(a.id);
    if (!Number.isInteger(a.rev) || a.rev < 1) err(a.id, 'rev muss eine Zahl ≥ 1 sein');
    if (!['draft', 'reviewed'].includes(a.status)) err(a.id, `status ${a.status} unbekannt`);
    if (a.status === 'draft') (release ? err : (w, m) => warn.push(`${w}: ${m}`))(a.id, 'Entwurf, noch nicht geprüft');
    if (!['ai', 'human'].includes(a.source)) err(a.id, `source ${a.source} unbekannt`);
    if (!a.concept) err(a.id, 'concept fehlt (ein Satz: was lehrt das Atom?)');
    else if (a.concept.length < MIN_CONCEPT) err(a.id, `concept zu kurz für einen Satz (mindestens ${MIN_CONCEPT} Zeichen)`);
    if (!a.title) err(a.id, 'title fehlt');
    if (!Array.isArray(a.requires)) err(a.id, 'requires muss eine Liste sein');
    const vs = a.variants || [];
    if (vs.length < MIN_VARIANTS) err(a.id, `mindestens ${MIN_VARIANTS} Varianten nötig, gefunden ${vs.length}`);
    const vids = vs.map(v => v.id);
    if (vids.some(id => !id || !/^[a-z0-9]+$/.test(id))) err(a.id, 'jede Variante braucht eine id aus a–z, 0–9');
    if (new Set(vids).size !== vids.length) err(a.id, 'Varianten-IDs doppelt');
    vs.forEach(v => {
      if (!['recall', 'transfer'].includes(v.kind)) err(`${a.id}/${v.id}`, `kind ${v.kind} unbekannt`);
      checkQuestion(`${a.id}/${v.id}`, v);
    });
  }
  for (const L of pack.lessons || []) {
    const where = `${pack.section} lektion ${L.index + 1}`;
    if (!sec || !sec.lessons[L.index]) err(where, 'Lektion nicht im Manifest');
    const taught = new Set();
    L.steps.forEach((st, i) => {
      const w = `${where} schritt ${i + 1}`;
      if (!STEP_TYPES.has(st.type)) err(w, `unbekannter Schritttyp ${st.type}`);
      if (st.type === 'check' && i !== 0) err(w, 'check muss der erste Schritt sein');
      if (['check', 'predict'].includes(st.type)) checkQuestion(w, st.question);
      if (st.type === 'explore.cardSearch') {
        if (!(st.count >= 2 && st.count <= 30)) err(w, 'count muss 2 bis 30 sein');
        if (!st.sorted && !(st.target >= 10 && st.target <= 99)) err(w, 'target muss 10 bis 99 sein');
      }
      if (st.type === 'name') for (const it of st.items || [])
        for (const k of ['symbol', 'name', 'desc']) if (typeof it[k] !== 'string' || !it[k].trim()) err(w, `Namenskarte ohne ${k}`);
      if (st.type === 'name') for (const it of st.items || []) if (it.image !== undefined && !IMAGES.has(it.image)) err(w, `Bild ${it.image} unbekannt`);
      if (st.type === 'topology') {
        const ids = checkNetwork(w, st);
        if (!(st.nodes || []).some(n => n.info)) err(w, 'mindestens ein Gerät braucht info');
        if (st.minTaps !== undefined && !(Number.isInteger(st.minTaps) && st.minTaps >= 0)) err(w, 'minTaps muss eine ganze Zahl ≥ 0 sein');
        if (st.ask && (typeof st.ask.prompt !== 'string' || !st.ask.prompt.trim())) err(w, 'ask.prompt fehlt');
        if (st.ask && !ids.has(st.ask.answer)) err(w, `ask.answer ${st.ask.answer} ist kein Gerät`);
      }
      if (STEPS_050.has(st.type)) {
        uses050 = uses050 || w;
        checkStep050(w, st);
      }
      if (STEPS_070.has(st.type)) {
        uses070 = uses070 || w;
        checkStep070(w, st);
      }
      // ps und cmd kennt die App erst ab 0.8.0, auch als Etikett eines älteren Schritttyps
      if (STEPS_080.has(st.type) || LANGS_080.has(st.lang)) uses080 = uses080 || w;
      if (STEPS_080.has(st.type)) {
        checkStep080(w, st);
      }
      if (st.type === 'quiz') for (const a of st.atoms || []) {
        // Regel: nur abfragen, was die Lektion selbst vermittelt, also nur Atome aus diesem Paket
        if (!local.has(a)) err(w, `Atom ${a} gehört nicht zu diesem Abschnitt`);
        taught.add(a);
      }
    });
    if (!taught.size) err(where, 'Lektion ohne Abfrage');
  }
  // Das Ergebnis der Einstufung wird in Schema 2 nur einmal gespeichert, nicht je Abschnitt
  if (pack.placement && pack.section !== 'bigo') err(pack.section, 'placement ist vorerst nur für bigo erlaubt');
  for (const [i, q] of (pack.placement || []).entries()) {
    checkQuestion(`${pack.section} einstufung ${i + 1}`, q, false);
    if (!sec || !Number.isInteger(q.lesson) || !sec.lessons[q.lesson]) err(`${pack.section} einstufung ${i + 1}`, `lesson ${q.lesson} ungültig`);
  }
}

if (uses050 && !atLeast(manifest.minApp, '0.5.0'))
  err('manifest', `minApp muss mindestens 0.5.0 sein, ${uses050} nutzt einen Schritttyp ab App 0.5.0`);
if (uses070 && !atLeast(manifest.minApp, '0.7.0'))
  err('manifest', `minApp muss mindestens 0.7.0 sein, ${uses070} nutzt einen Schritttyp ab App 0.7.0`);
if (uses080 && !atLeast(manifest.minApp, '0.8.0'))
  err('manifest', `minApp muss mindestens 0.8.0 sein, ${uses080} nutzt einen Schritttyp oder eine Sprache (lang) ab App 0.8.0`);

// Add-ons: Pfad und Abschnitte müssen existieren, Add-on-Abschnitte gehören zu keinem Pfad direkt
const corePaths = new Map([...[...depPaths].map(([id, sections]) => [id, { id, sections }]), ...manifest.paths.map(p => [p.id, p])]);
const addonSections = new Set(), addonIds = new Set();
for (const a of manifest.addons || []) {
  const w = `addon ${a.id}`;
  if (!a.id || !ID.test(a.id)) err(w, 'id ungültig');
  if (addonIds.has(a.id)) err(w, 'id doppelt');
  if (depAddons.has(a.id)) err(w, 'id gibt es schon in einer anderen Quelle');
  addonIds.add(a.id);
  if (!Array.isArray(a.sections) || !a.sections.length) err(w, 'sections fehlt oder ist leer');
  if (!a.name || !a.publisher || !a.desc) err(w, 'name, publisher und desc sind Pflicht');
  if (a.brand) for (const k of ['color', 'colorDark'])
    if (!/^[0-9A-Fa-f]{6}$/.test(a.brand[k] || '')) err(w, `brand.${k} muss ein Hexwert ohne Raute sein`);
  const P = corePaths.get(a.path);
  if (!P) { err(w, `Pfad ${a.path} fehlt`); continue; }
  // Die App lädt erst Quellen mit Lernpfaden, dann reine Add-ons, jeweils nach id
  const owner = manifest.paths.some(p => p.id === a.path) ? null : deps.find(d => d.paths && d.paths[a.path]);
  if (owner && manifest.paths.length && owner.id > manifest.id) err(w, `Pfad ${a.path} kommt aus ${owner.id}, das die App erst nach ${manifest.id} lädt`);
  for (const pl of a.sections || []) {
    if (!sections[pl.id]) err(w, `Abschnitt ${pl.id} fehlt in manifest.sections`);
    if (addonSections.has(pl.id)) err(w, `Abschnitt ${pl.id} gehört zu mehreren Add-ons`);
    addonSections.add(pl.id);
    if (manifest.paths.some(p => p.sections.includes(pl.id))) err(w, `Abschnitt ${pl.id} steht schon direkt in einem Pfad`);
    if (pl.after !== undefined && !P.sections.includes(pl.after)) err(w, `after: ${pl.after} ist kein Abschnitt von ${a.path}`);
  }
}
for (const s of manifest.sections)
  if (!addonSections.has(s.id) && !manifest.paths.some(p => p.sections.includes(s.id))) err(`section ${s.id}`, `gehört zu keinem Pfad und keinem Add-on, die App lädt die Quelle so nicht`);

// Abhängigkeiten zwischen Atomen: müssen existieren, keine Kreise
for (const [id, a] of allAtoms) for (const r of a.requires || []) if (!allAtoms.has(r) && !depAtoms.has(r)) err(id, `requires: Atom ${r} fehlt`);
const state = new Map();
const visit = (id, trail) => {
  if (state.get(id) === 'done') return;
  if (state.get(id) === 'open') return err(id, `requires bildet einen Kreis: ${[...trail, id].join(' → ')}`);
  state.set(id, 'open');
  for (const r of allAtoms.get(id)?.requires || []) if (allAtoms.has(r)) visit(r, [...trail, id]);
  state.set(id, 'done');
};
for (const id of allAtoms.keys()) visit(id, []);

for (const f of opts('exports')) {
  if (errors.length) break;
  fs.writeFileSync(f, JSON.stringify({ id: manifest.id, version: manifest.version,
    paths: Object.fromEntries(manifest.paths.map(p => [p.id, p.sections])), sections: Object.keys(sections),
    atoms: [...allAtoms.keys()], code: Object.keys(manifest.code || {}), addons: (manifest.addons || []).map(a => a.id) }, null, 1) + '\n');
}

warn.forEach(w => console.log('warnung ', w));
errors.forEach(e => console.log('fehler  ', e));
console.log(`${manifest.id}: ${manifest.packs.length} pakete, ${allAtoms.size} atome, ${errors.length} fehler, ${warn.length} warnungen`);
process.exit(errors.length ? 1 : 0);
