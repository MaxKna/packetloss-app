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

const STEP_TYPES = new Set(['check', 'explore.cardSearch', 'explore.doubling', 'predict', 'name', 'quiz', 'topology']);
// Muss zu DeviceGlyph.known in Kernel/UI/Devices.swift passen
const IMAGES = new Set(['internet', 'router', 'switch', 'patchpanel', 'ap', 'modem', 'firewall', 'pc', 'laptop', 'printer',
  'server', 'nas', 'phone', 'konnektor', 'terminal', 'rj45', 'fiber', 'usv', 'rack', 'cable',
  'ct', 'mrt', 'xray', 'card', 'workstation']);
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
  for (const o of opts) if (o.correct && o.why) err(where, `„why“ nur an falschen Optionen (${o.id})`);
  if (q.type === 'fill' && (!q.sentence || q.sentence.split('___').length !== 2)) err(where, 'fill braucht genau eine Lücke ___');
  if (q.format && !['code', 'text'].includes(q.format)) err(where, `format ${q.format} unbekannt`);
  if (q.code && !codeRefs.has(q.code)) err(where, `Code-Referenz fehlt: ${q.code}`);
  if (q.image !== undefined && !IMAGES.has(q.image)) err(where, `Bild ${q.image} unbekannt`);
  for (const k of ['prompt', 'explain', 'sentence']) if ((q[k] || '').includes('`')) err(where, `${k}: Backticks werden hier wörtlich angezeigt`);
  if (needsExplain && !q.explain) warn.push(`${where}: keine Erklärung`);
}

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
        const nodes = st.nodes || [], ids = new Set(nodes.map(n => n.id));
        if (nodes.length < 2) err(w, 'topology braucht mindestens 2 Geräte');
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
        if (!nodes.some(n => n.info)) err(w, 'mindestens ein Gerät braucht info');
        if (st.minTaps !== undefined && !(Number.isInteger(st.minTaps) && st.minTaps >= 0)) err(w, 'minTaps muss eine ganze Zahl ≥ 0 sein');
        if (st.ask && (typeof st.ask.prompt !== 'string' || !st.ask.prompt.trim())) err(w, 'ask.prompt fehlt');
        if (st.ask && !ids.has(st.ask.answer)) err(w, `ask.answer ${st.ask.answer} ist kein Gerät`);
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
