// Musicalia — editor di scrittura musicale
'use strict';

const $ = (id) => document.getElementById(id);
const P = window.Partitura;
const parametri = new URLSearchParams(location.search);

const GM = {
  acoustic_grand_piano: 0, electric_piano_1: 4, harpsichord: 6, celesta: 8, glockenspiel: 9, music_box: 10,
  vibraphone: 11, marimba: 12, xylophone: 13, tubular_bells: 14, dulcimer: 15, drawbar_organ: 16,
  church_organ: 19, accordion: 21, harmonica: 22, acoustic_guitar_nylon: 24, acoustic_guitar_steel: 25,
  electric_guitar_clean: 27, electric_bass_finger: 33, violin: 40, viola: 41, cello: 42, contrabass: 43,
  orchestral_harp: 46, timpani: 47, trumpet: 56, trombone: 57, tuba: 58, french_horn: 60, soprano_sax: 64,
  alto_sax: 65, tenor_sax: 66, baritone_sax: 67, oboe: 68, english_horn: 69, bassoon: 70, clarinet: 71,
  piccolo: 72, flute: 73, recorder: 74, pan_flute: 75, ocarina: 79, pad_2_warm: 89, sitar: 104, banjo: 105,
  shamisen: 106, koto: 107, kalimba: 108, bagpipe: 109, shanai: 111, steel_drums: 114, taiko_drum: 116,
  reed_organ: 20, tango_accordion: 23, distortion_guitar: 30, fretless_bass: 35, choir_aahs: 52, voice_oohs: 53,
  shakuhachi: 77, fiddle: 110, melodic_tom: 117,
};
const TONALITA = {
  7: 'Do♯ maggiore / La♯ minore', 6: 'Fa♯ maggiore / Re♯ minore', 5: 'Si maggiore / Sol♯ minore',
  4: 'Mi maggiore / Do♯ minore', 3: 'La maggiore / Fa♯ minore', 2: 'Re maggiore / Si minore',
  1: 'Sol maggiore / Mi minore', 0: 'Do maggiore / La minore', '-1': 'Fa maggiore / Re minore',
  '-2': 'Si♭ maggiore / Sol minore', '-3': 'Mi♭ maggiore / Do minore', '-4': 'La♭ maggiore / Fa minore',
  '-5': 'Re♭ maggiore / Si♭ minore', '-6': 'Sol♭ maggiore / Mi♭ minore', '-7': 'Do♭ maggiore / La♭ minore',
};
const METRI = ['2/4', '3/4', '4/4', 'C', 'C|', '2/2', '3/2', '5/4', '6/4', '3/8', '6/8', '9/8', '12/8', '5/8', '7/8'];
const daMetro = (s) => s === 'C' ? { n: 4, d: 4, simbolo: 'C' } : s === 'C|' ? { n: 2, d: 2, simbolo: 'C|' } : { n: +s.split('/')[0], d: +s.split('/')[1], simbolo: null };
const aMetro = (m) => m.simbolo || `${m.n}/${m.d}`;

const S = {
  tk: null, comp: null, id: parametri.get('id') || 'bozza',
  scala: 40,
  cursore: { b: 0, r: 0, i: 0 },
  sel: [],            // id degli eventi selezionati
  selNota: null,      // indice della nota scelta in un accordo
  modo: 'inserisci',  // 'inserisci' | 'seleziona'
  durata: 4, punti: 0,
  accordo: false, terzina: 0, toccoInserisce: true, estendi: false,
  ultima: [],         // ultima altezza per rigo
  storia: [], futuro: [],
  strumenti: [], scheda: 'note',
  esec: null,
};

// ---------------------------------------------------------------- utilità
function avviso(testo) {
  let a = document.querySelector('.avviso');
  if (!a) { a = document.createElement('div'); a.className = 'avviso'; document.body.appendChild(a); }
  a.textContent = testo; a.style.opacity = 1;
  clearTimeout(a._t); a._t = setTimeout(() => (a.style.opacity = 0), 2200);
}
const flutter = () => window.flutter_inappwebview;
function salvaOra() {
  clearTimeout(S._salva);
  S._salva = null;
  if (!S.comp) return;
  const json = JSON.stringify(S.comp);
  if (flutter()) {
    flutter().callHandler('salva', S.id, json);
    // correzione di uno spartito della biblioteca: lo spartito stesso viene aggiornato
    if (parametri.get('brano')) {
      try {
        const st = strumento();
        flutter().callHandler('salvaBrano', P.aMusicXml(S.comp, { programma: GM[st && st.suono] ?? 0, nomeStrumento: st ? st.nome : '' }));
      } catch (e) { console.warn('salvataggio dello spartito', e); }
    }
  } else try { localStorage.setItem(`musicalia-${S.id}`, json); } catch (e) { /* niente */ }
}
window.salvaOra = salvaOra;
function salvaPresto() {
  clearTimeout(S._salva);
  S._salva = setTimeout(salvaOra, 600);
}
document.addEventListener('visibilitychange', () => { if (document.hidden && S._salva) salvaOra(); });
window.addEventListener('pagehide', () => { if (S._salva) salvaOra(); });
function strumento() { return S.strumenti.find((s) => s.id === S.comp.strumento) || S.strumenti[0]; }
function memorizza() {
  S.storia.push(JSON.stringify({ c: S.comp, k: S.cursore }));
  if (S.storia.length > 150) S.storia.shift();
  S.futuro = [];
}
function annulla() {
  if (!S.storia.length) return;
  S.futuro.push(JSON.stringify({ c: S.comp, k: S.cursore }));
  const x = JSON.parse(S.storia.pop());
  S.comp = x.c; S.cursore = x.k; S.sel = [];
  aggiorna();
}
function ripeti() {
  if (!S.futuro.length) return;
  S.storia.push(JSON.stringify({ c: S.comp, k: S.cursore }));
  const x = JSON.parse(S.futuro.pop());
  S.comp = x.c; S.cursore = x.k; S.sel = [];
  aggiorna();
}
function modifica(fn) {
  fermaEsecuzione();
  memorizza();
  fn();
  aggiorna();
}

// ---------------------------------------------------------------- glifi
const NS = 'http://www.w3.org/2000/svg';
function glifo(parti, opz = {}) {
  // parti: [{g:'E0A4', x, y}] o [{linea:[x1,y1,x2,y2], w}] o [{cerchio:[x,y,r]}] o [{rett:[x,y,w,h]}]
  let corpo = '';
  for (const p of parti) {
    if (p.g && window.GLIFI[p.g]) corpo += `<path transform="translate(${p.x || 0},${p.y || 0}) scale(1,-1)" d="${window.GLIFI[p.g]}"/>`;
    if (p.linea) corpo += `<line x1="${p.linea[0]}" y1="${p.linea[1]}" x2="${p.linea[2]}" y2="${p.linea[3]}" stroke="currentColor" stroke-width="${p.w || 30}"/>`;
    if (p.cerchio) corpo += `<circle cx="${p.cerchio[0]}" cy="${p.cerchio[1]}" r="${p.cerchio[2]}"/>`;
    if (p.rett) corpo += `<rect x="${p.rett[0]}" y="${p.rett[1]}" width="${p.rett[2]}" height="${p.rett[3]}"/>`;
  }
  return `<svg class="glifo" data-auto="1" fill="currentColor" xmlns="${NS}" style="height:${opz.h || 30}px">${corpo}</svg>`;
}
function adattaGlifi(radice) {
  radice.querySelectorAll('svg.glifo[data-auto]').forEach((s) => {
    try {
      const b = s.getBBox();
      // i segni piccoli (punto, accento) restano piccoli: dimensione minima di 1,6 spazi
      const w = Math.max(b.width, 400), h = Math.max(b.height, 400);
      const m = Math.max(w, h) * 0.1;
      s.setAttribute('viewBox', `${b.x + b.width / 2 - w / 2 - m} ${b.y + b.height / 2 - h / 2 - m} ${w + 2 * m} ${h + 2 * m}`);
      s.removeAttribute('data-auto');
    } catch (e) { /* non ancora visibile */ }
  });
}
const BANDIERE = { 8: 'E240', 16: 'E242', 32: 'E244', 64: 'E246' };
function iconaNota(d) {
  if (d === 1) return glifo([{ g: 'E0A2' }], { h: 16 });
  const testa = d === 2 ? 'E0A3' : 'E0A4';
  const parti = [{ g: testa }, { linea: [282, -10, 282, -870], w: 32 }];
  if (BANDIERE[d]) parti.push({ g: BANDIERE[d], x: 268, y: -870 });
  return glifo(parti, { h: 34 });
}
const PAUSE = { 1: 'E4E3', 2: 'E4E4', 4: 'E4E5', 8: 'E4E6', 16: 'E4E7', 32: 'E4E8', 64: 'E4E9' };
const iconaPausa = (d) => glifo([{ g: PAUSE[d] }], { h: d <= 2 ? 12 : 28 });
const ALT_GLIFI = { 1: 'E262', '-1': 'E260', 0: 'E261', 2: 'E263', '-2': 'E264' };
const ARTIC_GLIFI = { acc: 'E4A1', stacc: 'E4A3', ten: 'E4A5', stacciss: 'E4A7', marc: 'E4AC', spicc: 'E4A9' };
const ORN_GLIFI = { corona: 'E4C0', trillo: 'E566', mordente: 'E56D', gruppetto: 'E567' };

// ---------------------------------------------------------------- disegno
function opzioniSchermo() {
  const area = document.body.classList.contains('con-originale') && window.innerWidth > 760 ? window.innerWidth * 0.55 : window.innerWidth;
  const larghezza = Math.min(area - 40, 1150);
  return {
    scale: S.scala, pageWidth: Math.round(larghezza * 100 / S.scala), pageHeight: 60000, adjustPageHeight: true,
    breaks: 'auto', footer: 'none', header: 'auto', pageMarginTop: 30, pageMarginBottom: 30,
    pageMarginLeft: 30, pageMarginRight: 30, spacingSystem: 16, font: 'Leipzig',
  };
}
function meiCorrente() {
  const st = strumento();
  return P.aMei(S.comp, { programma: GM[st && st.suono] ?? 0, nomeStrumento: st ? st.nome : '' });
}
function disegna() {
  const tk = S.tk;
  tk.setOptions(opzioniSchermo());
  tk.loadData(meiCorrente());
  const cont = $('spartito');
  const scorri = window.scrollY;
  cont.innerHTML = '';
  for (let i = 1; i <= tk.getPageCount(); i++) {
    const div = document.createElement('div');
    div.className = 'pagina';
    div.innerHTML = tk.renderToSVG(i);
    cont.appendChild(div);
  }
  window.scrollTo(0, scorri);
  evidenzia();
  segnaSospette();
}
function livello(b, r, v = 0) { return P.voce(S.comp.battute[b], r, v || 0); }
function cambiaVoce(v) {
  const { b, r } = S.cursore;
  S.cursore = { b, r, v, i: livello(b, r, v).length };
  S.sel = []; S.selNota = null; S.modo = 'inserisci';
  evidenzia(); costruisciScheda();
}
function elementoEvento(ev) {
  return document.getElementById(ev.pausa || ev.note.length > 1 ? ev.id : `${ev.id}-0`);
}
function rigoSvg(b, r) {
  const m = document.getElementById(S.comp.battute[b].id);
  if (!m) return null;
  return m.querySelectorAll(':scope > g.staff')[r] || null;
}
function lineeRigo(staff) {
  const linee = [...staff.querySelectorAll(':scope > path')].slice(0, 5).map((p) => {
    const r = p.getBoundingClientRect();
    return r.top + r.height / 2;
  });
  if (linee.length < 5) { const r = staff.getBoundingClientRect(); return { y0: r.top, y4: r.bottom, s: r.height / 4 }; }
  return { y0: linee[0], y4: linee[4], s: (linee[4] - linee[0]) / 4 };
}
function evidenzia() {
  document.querySelectorAll('.selezionata').forEach((e) => e.classList.remove('selezionata'));
  for (const id of S.sel) {
    const t = P.trova(S.comp, id);
    if (!t) continue;
    let el = elementoEvento(t.ev);
    if (S.selNota != null && !t.ev.pausa && t.ev.note.length > 1 && S.sel.length === 1) el = document.getElementById(`${id}-${S.selNota}`) || el;
    if (el) el.classList.add('selezionata');
  }
  disegnaCursore();
  aggiornaStato();
  barraNota();
}
function disegnaCursore() {
  document.querySelectorAll('.cursore-scrittura, .battuta-cursore').forEach((e) => e.remove());
  const { b, r, i } = S.cursore;
  const staff = rigoSvg(b, r);
  const voce2 = !!S.cursore.v;
  if (!staff) return;
  const pagina = staff.closest('.pagina');
  const pr = pagina.getBoundingClientRect();
  const { y0, y4, s } = lineeRigo(staff);
  const misura = document.getElementById(S.comp.battute[b].id).getBoundingClientRect();
  const eventi = livello(b, r, S.cursore.v);
  let x;
  if (i < eventi.length) {
    const el = elementoEvento(eventi[i]);
    x = el ? el.getBoundingClientRect().left - s * 0.7 : misura.left + 10;
  } else if (eventi.length) {
    const el = elementoEvento(eventi[eventi.length - 1]);
    x = el ? el.getBoundingClientRect().right + s * 0.7 : misura.right - 10;
  } else {
    x = misura.left + Math.min(misura.width * 0.25, s * 3);
  }
  const c = document.createElement('div');
  c.className = voce2 ? 'cursore-scrittura voce2' : 'cursore-scrittura';
  Object.assign(c.style, { left: `${x - pr.left}px`, top: `${y0 - pr.top - s * 1.5}px`, height: `${y4 - y0 + s * 3}px` });
  pagina.appendChild(c);
  const bc = document.createElement('div');
  bc.className = 'battuta-cursore';
  Object.assign(bc.style, { left: `${misura.left - pr.left}px`, top: `${y0 - pr.top - s * 2}px`, width: `${misura.width}px`, height: `${y4 - y0 + s * 4}px` });
  pagina.appendChild(bc);
}
function aggiorna() {
  disegna();
  $('titolo').textContent = S.comp.titolo || 'Senza titolo';
  const st = strumento();
  $('riassunto').textContent = `${st ? st.nome : ''} · ${TONALITA[S.comp.armatura].split(' / ')[0]} · ${aMetro(S.comp.metro)} · ${S.comp.tempo.dicitura || ''} ♩ = ${S.comp.tempo.bpm}`;
  costruisciScheda();
  salvaPresto();
}
function aggiornaStato() {
  const { b, r } = S.cursore;
  const parti = [`Battuta ${b + 1}`];
  if (S.comp.righi.length > 1) parti.push(r === 0 ? 'rigo superiore' : 'rigo inferiore');
  if (S.cursore.v) parti.push('voce 2');
  parti.push(`${P.NOMI_DURATE[S.durata]}${S.punti ? ' puntata' : ''}`);
  if (S.accordo) parti.push('accordo');
  if (S.terzina) parti.push(`terzina (${S.terzina} da scrivere)`);
  if (S.sel.length === 1) {
    const t = P.trova(S.comp, S.sel[0]);
    if (t) parti.push(t.ev.pausa ? `selezionata: pausa di ${P.NOMI_DURATE[t.ev.d].toLowerCase()}` : `selezionata: ${t.ev.note.map(P.nomeNota).join(' – ')}`);
  } else if (S.sel.length > 1) parti.push(`${S.sel.length} elementi selezionati`);
  else if (S.correzione && !S.toccoInserisce) parti.push('toccare una nota per correggerla');
  $('stato').textContent = parti.join(' · ');
  aggiornaControllo();
}

// ---------------------------------------------------------------- inserimento
function suonaNote(note) {
  const st = strumento();
  if (!st || !motore.ctx) return;
  motore.avvia();
  note.forEach((n) => motore.nota(st.suono, P.midiDi(n), motore.ctx.currentTime, 0.5, 0.7));
}
function inserisciAltezza(nota) {
  fermaEsecuzione();
  memorizza();
  const { b, r, i } = S.cursore;
  if (S.accordo && i > 0) {
    const prec = livello(b, r, S.cursore.v)[i - 1];
    if (prec && !prec.pausa) {
      if (!prec.note.some((n) => P.midiDi(n) === P.midiDi(nota))) prec.note.push(nota);
      S.sel = [prec.id];
      S.ultima[r] = nota;
      suonaNote(prec.note);
      aggiorna();
      return;
    }
  }
  const ev = { id: P.nuovoId(), d: S.durata, p: S.punti, note: [nota] };
  aggiungiEvento(ev);
  S.ultima[r] = nota;
  suonaNote([nota]);
  aggiorna();
}
function inserisciPausa() {
  modifica(() => aggiungiEvento({ id: P.nuovoId(), d: S.durata, p: S.punti, pausa: true }));
}
function aggiungiEvento(ev) {
  if (S.terzina > 0) {
    ev.terzina = true;
    S.terzina -= 1;
    if (S.terzina === 0) ev.fineTerzina = true;
  }
  S.cursore = P.inserisci(S.comp, S.cursore, ev);
  S.sel = [ev.id];
  S.selNota = null;
  S.modo = 'inserisci';
}
function altezzaVicina(passo) {
  const r = S.cursore.r;
  const chiave = S.comp.righi[r].chiave;
  const rif = S.ultima[r] ? P.indiceDiatonico(S.ultima[r]) : P.CHIAVI[chiave].alta - 7;
  const base = P.PASSI.indexOf(passo);
  let migliore = null;
  for (let o = 0; o < 9; o++) {
    const idx = o * 7 + base;
    if (migliore === null || Math.abs(idx - rif) < Math.abs(migliore - rif)) migliore = idx;
  }
  return P.daIndiceDiatonico(migliore, P.armaturaDi(S.comp, S.cursore.b));
}

// ---------------------------------------------------------------- selezione
function selezionati() { return S.sel.map((id) => P.trova(S.comp, id)).filter(Boolean); }
function seleziona(id, estendi) {
  const t = P.trova(S.comp, id);
  if (!t) return;
  if (estendi && S.sel.length) {
    const primo = P.trova(S.comp, S.sel[0]);
    if (primo && primo.r === t.r && (primo.v || 0) === (t.v || 0)) {
      const seq = P.sequenza(S.comp, t.r, t.v || 0);
      const a = seq.findIndex((x) => x.ev.id === primo.ev.id), z = seq.findIndex((x) => x.ev.id === id);
      S.sel = seq.slice(Math.min(a, z), Math.max(a, z) + 1).map((x) => x.ev.id);
    }
  } else S.sel = [id];
  S.cursore = { b: t.b, r: t.r, v: t.v || 0, i: t.i + 1 };
  S.modo = 'seleziona';
  if (!t.ev.pausa) S.ultima[t.r] = t.ev.note[S.selNota ?? 0] || t.ev.note[0];
}
function suSelezione(fn, cosa) {
  const sel = selezionati();
  if (!sel.length) { avviso(cosa ? `Selezionare prima ${cosa}` : 'Selezionare prima una nota'); return; }
  modifica(() => sel.forEach((t) => fn(t.ev, t)));
}
function noteDi(ev) {
  if (ev.pausa) return [];
  if (S.selNota != null && S.sel.length === 1 && ev.note[S.selNota]) return [ev.note[S.selNota]];
  return ev.note;
}
function sposta(semitoni) {
  suSelezione((ev) => noteDi(ev).forEach((n) => {
    const m = P.midiDi(n) + semitoni;
    const nuova = Math.abs(semitoni) === 12 ? { ...n, ott: n.ott + Math.sign(semitoni) } : P.daMidi(m, P.armaturaDi(S.comp, S.cursore.b));
    Object.assign(n, nuova);
  }));
  const t = selezionati()[0];
  if (t && !t.ev.pausa) suonaNote(noteDi(t.ev));
}
function eliminaSelezione() {
  const sel = selezionati();
  if (sel.length) {
    modifica(() => {
      let c = null;
      sel.forEach((t) => { const x = P.elimina(S.comp, t.ev.id); if (!c) c = x; });
      S.sel = [];
      if (c) S.cursore = c;
    });
  } else {
    const { b, r, v = 0, i } = S.cursore;
    if (i > 0) modifica(() => { livello(b, r, v).splice(i - 1, 1); S.cursore.i -= 1; });
    else if (b > 0) {
      S.cursore = { b: b - 1, r, v, i: livello(b - 1, r, v).length };
      evidenzia();
    }
  }
}
function muovi(d) {
  const r = S.cursore.r, v = S.cursore.v || 0;
  const seq = P.sequenza(S.comp, r, v);
  if (S.sel.length) {
    const k = seq.findIndex((x) => x.ev.id === S.sel[S.sel.length - 1]);
    const n = seq[k + d];
    if (n) { S.selNota = null; seleziona(n.ev.id); if (!n.ev.pausa) suonaNote(n.ev.note); }
  } else {
    let { b, i } = S.cursore;
    i += d;
    if (i < 0 && b > 0) { b -= 1; i = livello(b, r, v).length; }
    else if (i > livello(b, r, v).length && b < S.comp.battute.length - 1) { b += 1; i = 0; }
    S.cursore = { b, r, v, i: Math.max(0, Math.min(i, livello(b, r, v).length)) };
  }
  evidenzia();
}

// ---------------------------------------------------------------- copia e incolla
function copia() {
  const sel = selezionati();
  if (!sel.length) return false;
  const seq = P.sequenza(S.comp, sel[0].r, sel[0].v || 0).map((x) => x.ev.id);
  sel.sort((a, b) => (a.r - b.r) || (seq.indexOf(a.ev.id) - seq.indexOf(b.ev.id)));
  S.appunti = sel.map((t) => JSON.parse(JSON.stringify(t.ev)));
  avviso(S.appunti.length === 1 ? (S.appunti[0].pausa ? 'Pausa copiata' : 'Nota copiata') : `${S.appunti.length} elementi copiati`);
  aggiornaIncolla();
  return true;
}
function incolla() {
  if (!S.appunti || !S.appunti.length) return;
  const nuovi = [];
  modifica(() => {
    let c = { ...S.cursore };
    for (const ev of S.appunti) {
      const copia = JSON.parse(JSON.stringify(ev));
      copia.id = P.nuovoId();
      c = P.inserisci(S.comp, c, copia);
      nuovi.push(copia.id);
    }
    S.cursore = c;
  });
  S.sel = nuovi;
  S.modo = 'seleziona';
  evidenzia();
}
function duplica() {
  if (!copia()) return;
  const sel = selezionati();
  const ultimo = sel[sel.length - 1];
  if (ultimo) S.cursore = { b: ultimo.b, r: ultimo.r, v: ultimo.v || 0, i: ultimo.i + 1 };
  incolla();
}
function aggiornaIncolla() {
  const b = $('incolla');
  if (b) b.disabled = !(S.appunti && S.appunti.length);
}

// ---------------------------------------------------------------- barra sopra la nota selezionata
function passoDiatonico(dir) {
  suSelezione((ev, t) => noteDi(ev).forEach((n) => {
    Object.assign(n, P.daIndiceDiatonico(P.indiceDiatonico(n) + dir, P.armaturaDi(S.comp, t.b)));
    delete n.cortesia;
  }));
  const t = selezionati()[0];
  if (t && !t.ev.pausa) suonaNote(noteDi(t.ev));
}
function alterazione(a) {
  suSelezione((ev, t) => noteDi(ev).forEach((n) => {
    n.alt = a === 'arm' ? P.altDaArmatura(n.passo, P.armaturaDi(S.comp, t.b)) : a;
  }));
  const t = selezionati()[0];
  if (t && !t.ev.pausa) suonaNote(noteDi(t.ev));
}
function barraNota() {
  document.querySelectorAll('.barra-nota').forEach((e) => e.remove());
  const sel = selezionati();
  if (!sel.length || S.esec) return;
  const t = sel[sel.length - 1];
  let el = elementoEvento(t.ev);
  if (S.selNota != null && !t.ev.pausa && t.ev.note.length > 1) el = document.getElementById(`${t.ev.id}-${S.selNota}`) || el;
  if (!el) return;
  const pagina = el.closest('.pagina');
  if (!pagina) return;
  const pr = pagina.getBoundingClientRect(), r = el.getBoundingClientRect();
  const barra = document.createElement('div');
  barra.className = 'barra-nota';
  barra.addEventListener('click', (e) => e.stopPropagation());
  barra.addEventListener('pointerdown', (e) => e.stopPropagation());
  const bt = (html, azione, titolo, classe) => {
    const b = document.createElement('button');
    b.innerHTML = html; b.title = titolo || '';
    if (classe) b.className = classe;
    b.addEventListener('click', (e) => { e.stopPropagation(); azione(); });
    barra.appendChild(b);
    return b;
  };
  const div = () => { const d = document.createElement('span'); d.className = 'div'; barra.appendChild(d); };
  const pausa = sel.every((x) => x.ev.pausa);
  if (!pausa) {
    const nome = sel.length === 1 && !t.ev.pausa ? noteDi(t.ev).map((n) => P.nomeNota(n)).join(' · ') : `${sel.length} note`;
    const et = document.createElement('span'); et.className = 'nome'; et.textContent = nome; barra.appendChild(et);
    if (sel.length === 1 && !t.ev.pausa && t.ev.note.length > 1) {
      bt(S.selNota == null ? 'Una nota sola' : 'Tutto l\'accordo', () => {
        S.selNota = S.selNota == null ? 0 : null; evidenzia(); costruisciScheda();
      }, S.selNota == null ? 'Correggere una nota sola dell\'accordo (poi toccarla)' : 'Correggere tutte le note dell\'accordo insieme', 'testo');
    }
    div();
    bt('▲', () => passoDiatonico(1), 'Un grado sopra');
    bt('▼', () => passoDiatonico(-1), 'Un grado sotto');
    div();
    [[1, 'Diesis'], [0, 'Bequadro'], [-1, 'Bemolle']].forEach(([a, nome]) => bt(glifo([{ g: ALT_GLIFI[a] }], { h: 22 }), () => alterazione(a), nome));
    bt('arm.', () => alterazione('arm'), 'Come indica l\'armatura', 'testo');
    div();
  }
  [2, 4, 8, 16, 32].forEach((d) => bt(iconaNota(d), () => { suSelezione((e) => { e.d = d; }); S.durata = d; }, P.NOMI_DURATE[d], sel.every((x) => x.ev.d === d) ? 'on' : ''));
  bt(glifo([{ cerchio: [0, 0, 60] }], { h: 8 }), () => suSelezione((e) => { e.p = e.p ? 0 : 1; }), 'Punto di valore', sel.every((x) => x.ev.p) ? 'on' : '');
  div();
  bt('Copia', copia, 'Copiare (Ctrl+C), poi incollare dove si trova il cursore (Ctrl+V)', 'testo');
  bt('Duplica', duplica, 'Ripetere subito dopo (Ctrl+D)', 'testo');
  if (!pausa) bt('Pausa', () => suSelezione((e) => { e.pausa = true; delete e.note; delete e.art; delete e.orn; }), 'Trasformare in pausa', 'testo');
  bt('Elimina', eliminaSelezione, 'Eliminare (Canc)', 'testo rosso');
  const bat = S.comp.battute[t.b];
  if (bat && bat.cambio && bat.cambio.armatura != null) {
    div();
    bt('Togli cambio di tonalità', () => modifica(() => {
      delete bat.cambio.armatura;
      if (!bat.cambio.metro) delete bat.cambio;
    }), `Battuta ${t.b + 1}: la tonalità resta quella precedente`, 'testo');
  }
  bt('✕', () => { S.sel = []; S.selNota = null; S.modo = 'inserisci'; evidenzia(); costruisciScheda(); }, 'Chiudere', 'chiudi');
  pagina.appendChild(barra);
  requestAnimationFrame(() => {
    adattaGlifi(barra);
    const w = barra.offsetWidth, h = barra.offsetHeight;
    let x = r.left + r.width / 2 - pr.left - w / 2;
    x = Math.max(4, Math.min(x, pr.width - w - 4));
    const staff = rigoSvg(t.b, t.r);
    const alto = staff ? lineeRigo(staff).y0 - pr.top - (lineeRigo(staff).s * 3) : r.top - pr.top - 20;
    let y = alto - h;
    if (y + pr.top < 70) y = (staff ? lineeRigo(staff).y4 - pr.top + lineeRigo(staff).s * 3 : r.bottom - pr.top + 20);
    Object.assign(barra.style, { left: `${x}px`, top: `${y}px` });
  });
}

// ---------------------------------------------------------------- tocchi sul foglio
function rigoSottoIlPunto(x, y) {
  let migliore = null, dist = 1e9;
  document.querySelectorAll('#spartito g.measure').forEach((m) => {
    const rm = m.getBoundingClientRect();
    if (x < rm.left - 4 || x > rm.right + 4) return;
    const b = S.comp.battute.findIndex((bt) => bt.id === m.id);
    if (b < 0) return;
    m.querySelectorAll(':scope > g.staff').forEach((st, r) => {
      const { y0, y4, s } = lineeRigo(st);
      if (y < y0 - s * 4.5 || y > y4 + s * 4.5) return;
      const d = Math.abs(y - (y0 + y4) / 2);
      if (d < dist) { dist = d; migliore = { b, r, st, y0, y4, s }; }
    });
  });
  return migliore;
}
function notaVicina(x, y, info, spazi) {
  const s = info ? info.s : 12;
  let migliore = null, dist = s * spazi;
  document.querySelectorAll('#spartito g.note, #spartito g.rest').forEach((el) => {
    const r = el.getBoundingClientRect();
    if (!r.width) return;
    const dx = Math.max(r.left - x, 0, x - r.right), dy = Math.max(r.top - y, 0, y - r.bottom);
    const d = Math.hypot(dx, dy * 1.4);
    if (d < dist) { dist = d; migliore = el.matches('g.rest') ? el : (el.querySelector('use, path') || el); }
  });
  return migliore;
}
function altezzaDaY(info, y) {
  const k = Math.round((info.y0 - y) / (info.s / 2));
  const chiave = S.comp.righi[info.r].chiave;
  return P.daIndiceDiatonico(P.CHIAVI[chiave].alta + k, P.armaturaDi(S.comp, info.b));
}
function suTocco(e) {
  if (e.target.closest('.pannello, .testata')) return;
  const nota = e.target.closest('g.note');
  const ev = nota ? null : e.target.closest('g.rest, g.chord');
  if (nota || ev) {
    let id, j = null;
    if (nota) {
      const m = nota.id.match(/^(.*)-(\d+)$/);
      if (!m) return;
      id = m[1]; j = +m[2];
    } else id = ev.id;
    const t = P.trova(S.comp, id);
    if (!t) return;
    S.selNota = t.ev.pausa || t.ev.note.length < 2 ? null : j;
    seleziona(id, e.shiftKey || S.estendi);
    if (!t.ev.pausa) suonaNote(S.selNota != null ? [t.ev.note[S.selNota]] : t.ev.note);
    evidenzia();
    costruisciScheda();
    return;
  }
  const info = rigoSottoIlPunto(e.clientX, e.clientY);
  // tocco vicino a una nota (le teste sono piccole sul tablet): si seleziona la più vicina
  const vicina = notaVicina(e.clientX, e.clientY, info, S.toccoInserisce ? 0.9 : 2.2);
  if (vicina) { suTocco({ target: vicina, shiftKey: e.shiftKey }); return; }
  if (!info) { if (S.sel.length) { S.sel = []; S.modo = 'inserisci'; evidenzia(); } return; }
  const stessa = info.b === S.cursore.b && info.r === S.cursore.r;
  const v = info.r === S.cursore.r ? (S.cursore.v || 0) : 0;
  if (!stessa) S.cursore = { b: info.b, r: info.r, v, i: livello(info.b, info.r, v).length };
  S.sel = [];
  if (S.toccoInserisce) inserisciAltezza(altezzaDaY(info, e.clientY));
  else evidenzia();
}
function anteprima(e) {
  if (!S.toccoInserisce || e.pointerType === 'touch') return;
  let a = document.querySelector('.anteprima-nota');
  const info = e.target.closest('g.note, g.rest, g.chord') ? null : rigoSottoIlPunto(e.clientX, e.clientY);
  if (!info) { if (a) a.style.display = 'none'; return; }
  const pagina = info.st.closest('.pagina');
  if (!a || a.parentElement !== pagina) {
    if (a) a.remove();
    a = document.createElement('div'); a.className = 'anteprima-nota'; pagina.appendChild(a);
  }
  const k = Math.round((info.y0 - e.clientY) / (info.s / 2));
  const pr = pagina.getBoundingClientRect();
  Object.assign(a.style, {
    display: 'block', left: `${e.clientX - pr.left}px`, top: `${info.y0 - k * info.s / 2 - pr.top}px`,
    width: `${info.s * 1.3}px`, height: `${info.s * 0.95}px`,
  });
}

// ---------------------------------------------------------------- tastiera
function costruisciTastiera() {
  const t = $('tastiera');
  t.innerHTML = '';
  const NERI = new Set([1, 3, 6, 8, 10]);
  let x = 0;
  for (let m = 36; m <= 96; m++) {
    const el = document.createElement('div');
    if (NERI.has(m % 12)) { el.className = 'nero'; el.style.left = `${x - 10}px`; }
    else { el.className = 'bianco'; if (m % 12 === 0) el.textContent = nomeNota(m); x += 30; }
    el.dataset.m = m;
    t.appendChild(el);
  }
  t.style.width = `${x}px`;
  t.addEventListener('pointerdown', (e) => {
    const el = e.target.closest('[data-m]');
    if (!el) return;
    el.classList.add('premuto'); setTimeout(() => el.classList.remove('premuto'), 180);
    inserisciAltezza(P.daMidi(+el.dataset.m, P.armaturaDi(S.comp, S.cursore.b)));
  });
}
function mostraTastiera(si) {
  $('tastiera-cornice').style.display = si ? '' : 'none';
  if (si) {
    const c = $('tastiera-cornice');
    const do4 = $('tastiera').querySelector('[data-m="60"]');
    if (do4) c.scrollLeft = do4.offsetLeft - c.clientWidth / 2 + 100;
  }
}

// ---------------------------------------------------------------- pannello
function tasto(html, azione, opz = {}) {
  const b = document.createElement('button');
  b.className = `t${opz.on ? ' on' : ''}${opz.classe ? ` ${opz.classe}` : ''}`;
  b.innerHTML = html;
  if (opz.titolo) b.title = opz.titolo;
  b.onclick = (e) => { e.preventDefault(); azione(); };
  return b;
}
function sep() { const s = document.createElement('div'); s.className = 'sep'; return s; }
function etichetta(t) { const s = document.createElement('span'); s.className = 'etichetta'; s.textContent = t; return s; }

function evSelezionato() { const t = selezionati()[0]; return t ? t.ev : null; }
function haTutti(prop, val) { const s = selezionati(); return s.length > 0 && s.every((t) => (t.ev[prop] || []).includes(val)); }
function attiva(lista, val) { const i = lista.indexOf(val); if (i >= 0) lista.splice(i, 1); else lista.push(val); }

function costruisciScheda() {
  const c = $('contenuto');
  c.innerHTML = '';
  const metti = (...x) => x.forEach((e) => c.appendChild(e));
  const ev = evSelezionato();
  const sch = S.scheda;
  document.querySelectorAll('#schede button').forEach((b) => b.classList.toggle('on', b.dataset.s === sch));

  if (sch === 'note') {
    const inSel = S.modo === 'seleziona' && S.sel.length;
    [1, 2, 4, 8, 16, 32, 64].forEach((d) => metti(tasto(iconaNota(d), () => {
      if (inSel) suSelezione((e) => { e.d = d; });
      S.durata = d; costruisciScheda(); aggiornaStato();
    }, { on: inSel ? ev && ev.d === d : S.durata === d, titolo: P.NOMI_DURATE[d] })));
    metti(tasto(glifo([{ cerchio: [0, 0, 60] }], { h: 10 }), () => {
      if (inSel) suSelezione((e) => { e.p = e.p === 1 ? 0 : 1; });
      S.punti = S.punti === 1 ? 0 : 1; costruisciScheda(); aggiornaStato();
    }, { on: inSel ? ev && ev.p === 1 : S.punti === 1, titolo: 'Punto di valore' }));
    metti(tasto(glifo([{ cerchio: [0, 0, 60] }, { cerchio: [200, 0, 60] }], { h: 10 }), () => {
      if (inSel) suSelezione((e) => { e.p = e.p === 2 ? 0 : 2; });
      S.punti = S.punti === 2 ? 0 : 2; costruisciScheda(); aggiornaStato();
    }, { on: inSel ? ev && ev.p === 2 : S.punti === 2, titolo: 'Doppio punto' }));
    metti(sep());
    metti(tasto(`${iconaPausa(S.durata)} Pausa`, inserisciPausa, { titolo: 'Inserisci una pausa (0)', classe: 'largo' }));
    metti(tasto('Accordo', () => { S.accordo = !S.accordo; costruisciScheda(); aggiornaStato(); }, { on: S.accordo, titolo: 'Le note successive si aggiungono alla precedente' }));
    metti(tasto(`${glifo([{ g: window.GLIFI.E883 ? 'E883' : 'E083' }], { h: 18 })}Terzina`, () => { S.terzina = S.terzina ? 0 : 3; costruisciScheda(); aggiornaStato(); }, { on: S.terzina > 0, titolo: 'Le prossime tre note formano una terzina' }));
    metti(sep());
    ['c', 'd', 'e', 'f', 'g', 'a', 'b'].forEach((p) => metti(tasto(P.NOMI_PASSI[p], () => inserisciAltezza(altezzaVicina(p)), { classe: 'nome-nota', titolo: `${P.NOMI_PASSI[p]} (${p.toUpperCase()})` })));
    metti(sep());
    metti(tasto('Tastiera', () => { const v = $('tastiera-cornice').style.display === 'none'; mostraTastiera(v); costruisciScheda(); }, { on: $('tastiera-cornice').style.display !== 'none' }));
    if (S.comp.righi.length > 1) {
      metti(tasto('Rigo sopra', () => { S.cursore = { b: S.cursore.b, r: 0, v: 0, i: livello(S.cursore.b, 0, 0).length }; S.sel = []; evidenzia(); costruisciScheda(); }, { on: S.cursore.r === 0 }));
      metti(tasto('Rigo sotto', () => { S.cursore = { b: S.cursore.b, r: 1, v: 0, i: livello(S.cursore.b, 1, 0).length }; S.sel = []; evidenzia(); costruisciScheda(); }, { on: S.cursore.r === 1 }));
    }
    metti(tasto('Voce 1', () => cambiaVoce(0), { on: !S.cursore.v, titolo: 'Voce principale del rigo (gambi in su quando c\'è una seconda voce)' }));
    metti(tasto('Voce 2', () => cambiaVoce(1), { on: !!S.cursore.v, titolo: 'Seconda voce sullo stesso rigo (gambi in giù)' }));
    metti(tasto('Seleziona più note', () => { S.estendi = !S.estendi; costruisciScheda(); }, { on: S.estendi, titolo: 'Toccare la prima e l\'ultima nota per selezionare un passaggio (come Maiusc)' }));
    metti(tasto('Il tocco scrive', () => { S.toccoInserisce = !S.toccoInserisce; costruisciScheda(); }, { on: S.toccoInserisce, titolo: 'Toccando il pentagramma si scrive una nota' }));
    metti(tasto('Elimina', eliminaSelezione, { titolo: 'Elimina (Canc)' }));
  }

  if (sch === 'alterazioni') {
    [[1, 'Diesis'], [-1, 'Bemolle'], [0, 'Bequadro'], [2, 'Doppio diesis'], [-2, 'Doppio bemolle']].forEach(([a, nome]) =>
      metti(tasto(glifo([{ g: ALT_GLIFI[a] }], { h: 30 }), () => suSelezione((e) => noteDi(e).forEach((n) => {
        n.alt = a;
      })), { titolo: nome })));
    metti(tasto('Di cortesia', () => suSelezione((e) => noteDi(e).forEach((n) => { n.cortesia = !n.cortesia; })), { titolo: 'Mostra l\'alterazione anche se non necessaria' }));
    metti(tasto('Enarmonia', () => suSelezione((e) => noteDi(e).forEach((n) => Object.assign(n, P.enarmonia(n)))), { titolo: 'Es. Do♯ ↔ Re♭' }));
    metti(sep());
    metti(tasto('▲ semitono', () => sposta(1)), tasto('▼ semitono', () => sposta(-1)), tasto('▲ ottava', () => sposta(12)), tasto('▼ ottava', () => sposta(-12)));
  }

  if (sch === 'segni') {
    Object.entries(P.ARTICOLAZIONI).forEach(([k, nome]) => {
      const g = k === 'ten-stacc' ? glifo([{ g: 'E4A5', y: -60 }, { cerchio: [100, 130, 55] }], { h: 22 }) : glifo([{ g: ARTIC_GLIFI[k] }], { h: 20 });
      metti(tasto(g, () => suSelezione((e) => { e.art = e.art || []; attiva(e.art, k); }), { on: haTutti('art', k), titolo: nome }));
    });
    metti(sep());
    Object.entries(P.ORNAMENTI).forEach(([k, nome]) => {
      const g = k === 'arpeggio' ? '<span class="esp">arp.</span>' : glifo([{ g: ORN_GLIFI[k] }], { h: 22 });
      metti(tasto(g, () => suSelezione((e) => { e.orn = e.orn || []; attiva(e.orn, k); }), { on: haTutti('orn', k), titolo: nome }));
    });
    metti(sep());
    metti(tasto('Legatura di valore', () => suSelezione((e) => noteDi(e).forEach((n) => { n.leg = !n.leg; })), { titolo: 'Lega la nota alla successiva della stessa altezza (T)' }));
    metti(tasto('Legatura di portamento', legaturaPortamento, { titolo: 'Selezionare dalla prima all\'ultima nota (S)' }));
    metti(tasto('Acciaccatura', () => suSelezione((e) => { e.grazia = e.grazia === 'unacc' ? null : 'unacc'; if (e.grazia) e.d = 8; })));
    metti(tasto('Appoggiatura', () => suSelezione((e) => { e.grazia = e.grazia === 'acc' ? null : 'acc'; if (e.grazia) e.d = 8; })));
    metti(tasto('Togli segni', () => suSelezione((e) => {
      e.art = []; e.orn = []; e.din = null; e.esp = null; e.diciTempo = null; e.grazia = null;
      S.comp.legature = S.comp.legature.filter((l) => l.da !== e.id && l.a !== e.id);
      S.comp.forcelle = S.comp.forcelle.filter((l) => l.da !== e.id && l.a !== e.id);
    })));
  }

  if (sch === 'dinamiche') {
    P.DINAMICHE.forEach((d) => metti(tasto(`<span class="din">${d}</span>`, () => suSelezione((e) => { e.din = e.din === d ? null : d; }), { on: ev && ev.din === d })));
    metti(sep());
    metti(tasto('<span class="esp">cresc.</span> ⟨', () => forcella('cres'), { titolo: 'Forcella di crescendo sulla selezione' }));
    metti(tasto('<span class="esp">dim.</span> ⟩', () => forcella('dim'), { titolo: 'Forcella di diminuendo sulla selezione' }));
  }

  if (sch === 'espressione') {
    P.ESPRESSIONI.forEach((x) => metti(tasto(`<span class="esp">${x}</span>`, () => suSelezione((e) => { e.esp = e.esp === x ? null : x; }), { on: ev && ev.esp === x })));
    const inp = document.createElement('input');
    inp.type = 'text'; inp.placeholder = 'Altra indicazione…';
    inp.onkeydown = (e) => { if (e.key === 'Enter' && inp.value.trim()) { const v = inp.value.trim(); suSelezione((x) => { x.esp = v; }); } e.stopPropagation(); };
    metti(inp);
  }

  if (sch === 'tempo') {
    const fila = document.createElement('div'); fila.className = 'fila';
    P.DICITURE_TEMPO.forEach(([nome, bpm]) => fila.appendChild(tasto(`<span class="tmp">${nome}</span>`, () => applicaTempo(nome, bpm), { on: ev ? ev.diciTempo && ev.diciTempo.dicitura === nome : S.comp.tempo.dicitura === nome, titolo: `♩ = ${bpm}` })));
    metti(fila);
    metti(etichetta(ev ? 'Dalla nota selezionata ♩ =' : 'Inizio del brano ♩ ='));
    const n = document.createElement('input');
    n.type = 'number'; n.min = 20; n.max = 260;
    n.value = ev && ev.diciTempo ? ev.diciTempo.bpm : S.comp.tempo.bpm;
    n.onchange = () => { const v = Math.max(20, Math.min(260, +n.value || 100)); if (ev) suSelezione((x) => { x.diciTempo = { dicitura: (x.diciTempo && x.diciTempo.dicitura) || '', bpm: v }; }); else modifica(() => { S.comp.tempo.bpm = v; }); };
    n.onkeydown = (e) => e.stopPropagation();
    metti(n);
    metti(etichetta('Nuovo metro dalla battuta corrente'));
    const sm = document.createElement('div'); sm.className = 'gruppo-tasti';
    METRI.forEach((m) => sm.appendChild(tasto(m === 'C' ? glifo([{ g: 'E08A' }], { h: 20 }) : m === 'C|' ? glifo([{ g: 'E08B' }], { h: 24 }) : `<span class="tmp">${m}</span>`, () => cambioBattuta({ metro: daMetro(m) }))));
    metti(sm);
  }

  if (sch === 'battute') {
    metti(tasto('Aggiungi battuta', () => modifica(() => { S.comp.battute.splice(S.cursore.b + 1, 0, P.nuovaBattuta(S.comp.righi.length)); S.cursore = { b: S.cursore.b + 1, r: S.cursore.r, v: S.cursore.v || 0, i: 0 }; })));
    metti(tasto('Elimina battuta', () => modifica(() => {
      if (S.comp.battute.length <= 1) { S.comp.battute[0] = P.nuovaBattuta(S.comp.righi.length); S.cursore = { b: 0, r: S.cursore.r, v: 0, i: 0 }; return; }
      S.comp.battute.splice(S.cursore.b, 1);
      const b = Math.min(S.cursore.b, S.comp.battute.length - 1);
      S.cursore = { b, r: S.cursore.r, v: 0, i: 0 }; S.sel = [];
    })));
    metti(sep());
    const fine = S.comp.battute[S.cursore.b].fine || 'single';
    const sbarre = [
      ['single', 'Normale', [{ rett: [0, 0, 30, 1000] }]],
      ['dbl', 'Doppia', [{ rett: [0, 0, 30, 1000] }, { rett: [110, 0, 30, 1000] }]],
      ['end', 'Finale', [{ rett: [0, 0, 30, 1000] }, { rett: [100, 0, 110, 1000] }]],
      ['rptstart', 'Inizio ritornello', [{ rett: [0, 0, 110, 1000] }, { rett: [170, 0, 30, 1000] }, { cerchio: [290, 380, 55] }, { cerchio: [290, 620, 55] }]],
      ['rptend', 'Fine ritornello', [{ cerchio: [0, 380, 55] }, { cerchio: [0, 620, 55] }, { rett: [90, 0, 30, 1000] }, { rett: [180, 0, 110, 1000] }]],
      ['rptboth', 'Doppio ritornello', [{ cerchio: [0, 380, 55] }, { cerchio: [0, 620, 55] }, { rett: [90, 0, 30, 1000] }, { rett: [170, 0, 110, 1000] }, { rett: [330, 0, 30, 1000] }, { cerchio: [450, 380, 55] }, { cerchio: [450, 620, 55] }]],
    ];
    sbarre.forEach(([k, nome, g]) => metti(tasto(glifo(g, { h: 26 }), () => modifica(() => { S.comp.battute[S.cursore.b].fine = k; }), { on: fine === k, titolo: `Stanghetta: ${nome}` })));
    metti(sep());
    metti(etichetta('Cambio di tonalità'));
    const sel = document.createElement('select');
    sel.className = 'strumento';
    sel.innerHTML = '<option value="">—</option>' + Object.keys(TONALITA).map(Number).sort((a, b) => b - a).map((k) => `<option value="${k}">${TONALITA[k]}</option>`).join('');
    const cb = S.comp.battute[S.cursore.b].cambio;
    sel.value = cb && cb.armatura != null ? String(cb.armatura) : '';
    sel.onchange = () => cambioBattuta({ armatura: sel.value === '' ? null : +sel.value });
    metti(sel);
  }

  if (sch === 'testo') {
    metti(etichetta('Sillaba sotto la nota'));
    const inp = document.createElement('input');
    inp.type = 'text'; inp.placeholder = 'Scrivere e premere Invio per passare alla nota seguente';
    inp.value = ev && ev.testo ? ev.testo : '';
    inp.style.minWidth = '320px';
    inp.onkeydown = (e) => {
      e.stopPropagation();
      if (e.key === 'Enter' || e.key === ' ' || e.key === '-') {
        e.preventDefault();
        const t = selezionati()[0];
        if (!t) { avviso('Selezionare la prima nota del testo'); return; }
        const valore = inp.value.trim() + (e.key === '-' ? '-' : '');
        modifica(() => { t.ev.testo = valore || null; });
        const seq = P.sequenza(S.comp, t.r);
        let k = seq.findIndex((x) => x.ev.id === t.ev.id) + 1;
        while (seq[k] && seq[k].ev.pausa) k++;
        if (seq[k]) { seleziona(seq[k].ev.id); evidenzia(); }
        costruisciScheda();
        setTimeout(() => { const n = $('contenuto').querySelector('input'); if (n) { n.focus(); n.value = ''; } }, 0);
      }
    };
    metti(inp);
    metti(tasto('Togli testo', () => suSelezione((e) => { e.testo = null; })));
  }
  requestAnimationFrame(() => adattaGlifi(c));
}

function legaturaPortamento() {
  const sel = selezionati();
  if (!sel.length) { avviso('Selezionare le note da legare'); return; }
  let da = sel[0], a = sel[sel.length - 1];
  if (sel.length === 1) {
    const seq = P.sequenza(S.comp, da.r);
    const k = seq.findIndex((x) => x.ev.id === da.ev.id);
    if (!seq[k + 1]) return;
    a = seq[k + 1];
  }
  modifica(() => {
    const esiste = S.comp.legature.findIndex((l) => l.da === da.ev.id && l.a === a.ev.id);
    if (esiste >= 0) S.comp.legature.splice(esiste, 1);
    else S.comp.legature.push({ da: da.ev.id, a: a.ev.id });
  });
}
function forcella(tipo) {
  const sel = selezionati();
  if (sel.length < 2) { avviso('Selezionare almeno due note: attivare «Seleziona più note» (o tenere premuto Maiusc) e toccare la prima e l\'ultima'); return; }
  modifica(() => S.comp.forcelle.push({ da: sel[0].ev.id, a: sel[sel.length - 1].ev.id, tipo }));
}
function applicaTempo(nome, bpm) {
  const sel = selezionati();
  if (sel.length) modifica(() => sel.forEach((t) => { t.ev.diciTempo = { dicitura: nome, bpm }; }));
  else modifica(() => { S.comp.tempo = { dicitura: nome, bpm }; });
}
function cambioBattuta(c) {
  const b = S.cursore.b;
  if (b === 0) {
    modifica(() => {
      if (c.metro) S.comp.metro = c.metro;
      if (c.armatura != null) S.comp.armatura = c.armatura;
    });
    return;
  }
  modifica(() => {
    const bat = S.comp.battute[b];
    bat.cambio = { ...(bat.cambio || {}), ...c };
    if (bat.cambio.armatura == null && !bat.cambio.metro) delete bat.cambio;
  });
}

// ---------------------------------------------------------------- esecuzione
function iconaPlay() {
  const on = !!S.esec;
  $('ico-play').style.display = on ? 'none' : '';
  $('ico-pausa').style.display = on ? '' : 'none';
}
async function avviaEsecuzione() {
  const st = strumento();
  motore.avvia();
  await motore.carica(st.suono);
  const tk = S.tk;
  const tm = tk.renderToTimemap({ includeMeasures: true, includeRests: false });
  const vel = P.intensita(S.comp);
  const eventi = [];
  const visti = new Set();
  for (const v of tm) for (const id of v.on || []) {
    if (visti.has(id)) continue;
    visti.add(id);
    const x = tk.getMIDIValuesForElement(id);
    if (!x || !(x.pitch > 0)) continue;
    eventi.push({ t: x.time, d: x.duration, p: x.pitch, id, v: vel.get(id) ?? 0.68 });
  }
  eventi.sort((a, b) => a.t - b.t);
  // (la funzione può restituire lo stesso elenco: si copia prima di svuotarlo)
  const abbelliti = Ornamenti.espandiAbbellimenti(tk, eventi).slice();
  eventi.length = 0;
  eventi.push(...abbelliti);
  const idBattuta = S.comp.battute[S.cursore.b].id;
  const inizio = (tm.find((v) => v.measureOn === idBattuta) || { tstamp: 0 }).tstamp;
  const durata = eventi.reduce((m, e) => Math.max(m, e.t + e.d), 0);
  const t0 = motore.ctx.currentTime + 0.1;
  let k = eventi.findIndex((e) => e.t >= inizio - 1);
  if (k < 0) k = eventi.length;
  const esec = { attive: new Set() };
  S.esec = esec;
  const ora = () => inizio + (motore.ctx.currentTime - t0) * 1000;
  esec.timer = setInterval(() => {
    const fin = ora() + 400;
    while (k < eventi.length && eventi[k].t < fin) {
      const e = eventi[k++];
      motore.nota(st.suono, e.p, t0 + (e.t - inizio) / 1000, e.d / 1000, e.v);
    }
    if (ora() > durata + 500) fermaEsecuzione();
  }, 40);
  const anima = () => {
    if (S.esec !== esec) return;
    const t = ora();
    const nuove = new Set();
    for (const e of eventi) { if (e.t > t) break; if (e.t + e.d > t) nuove.add(e.id); }
    esec.attive.forEach((id) => { if (!nuove.has(id)) { const el = document.getElementById(id); if (el) el.classList.remove('attiva'); } });
    nuove.forEach((id) => { const el = document.getElementById(id); if (el) el.classList.add('attiva'); });
    esec.attive = nuove;
    requestAnimationFrame(anima);
  };
  requestAnimationFrame(anima);
  iconaPlay();
}
function fermaEsecuzione() {
  if (!S.esec) return;
  clearInterval(S.esec.timer);
  S.esec.attive.forEach((id) => { const el = document.getElementById(id); if (el) el.classList.remove('attiva'); });
  S.esec = null;
  motore.silenzio();
  iconaPlay();
}

// ---------------------------------------------------------------- impostazioni
function apriImpostazioni() {
  const f = $('form-impostazioni');
  const c = S.comp;
  f.titolo.value = c.titolo; f.sottotitolo.value = c.sottotitolo || ''; f.autore.value = c.autore || '';
  f.strumento.value = c.strumento;
  f.organico.value = c.righi.length > 1 ? 'piano' : c.righi[0].chiave;
  f.armatura.value = String(c.armatura);
  f.metro.value = aMetro(c.metro);
  f.dicitura.value = c.tempo.dicitura || '';
  f.bpm.value = c.tempo.bpm;
  $('impostazioni').showModal();
}
function preparaImpostazioni() {
  const f = $('form-impostazioni');
  f.strumento.innerHTML = S.strumenti.map((s) => `<option value="${s.id}">${s.nome}</option>`).join('');
  f.armatura.innerHTML = Object.keys(TONALITA).map(Number).sort((a, b) => b - a).map((k) => `<option value="${k}">${TONALITA[k]}</option>`).join('');
  f.metro.innerHTML = METRI.map((m) => `<option value="${m}">${m === 'C' ? 'C (tempo ordinario)' : m === 'C|' ? '¢ (tempo tagliato)' : m}</option>`).join('');
  f.dicitura.innerHTML = '<option value="">(nessuna)</option>' + P.DICITURE_TEMPO.map(([n, b]) => `<option value="${n}" data-bpm="${b}">${n} (♩ ≈ ${b})</option>`).join('');
  f.dicitura.onchange = () => { const o = f.dicitura.selectedOptions[0]; if (o && o.dataset.bpm) f.bpm.value = o.dataset.bpm; };
  f.querySelectorAll('input').forEach((i) => i.addEventListener('keydown', (e) => e.stopPropagation()));
  $('impostazioni').addEventListener('close', () => {
    if ($('impostazioni').returnValue !== 'ok') return;
    modifica(() => {
      const c = S.comp;
      c.titolo = f.titolo.value.trim() || 'Senza titolo';
      c.sottotitolo = f.sottotitolo.value.trim();
      c.autore = f.autore.value.trim();
      c.strumento = f.strumento.value;
      const org = f.organico.value;
      if (org === 'piano' && c.righi.length === 1) {
        c.righi = [{ chiave: 'G2' }, { chiave: 'F4' }];
        c.battute.forEach((b) => b.righi.push([]));
      } else if (org !== 'piano') {
        if (c.righi.length > 1) c.battute.forEach((b) => b.righi.splice(1));
        c.righi = [{ chiave: org }];
        S.cursore.r = 0;
      }
      c.armatura = +f.armatura.value;
      c.metro = daMetro(f.metro.value);
      c.tempo = { dicitura: f.dicitura.value, bpm: Math.max(20, Math.min(260, +f.bpm.value || 100)) };
    });
    const st = strumento();
    if (st) motore.carica(st.suono);
  });
}

// ---------------------------------------------------------------- esportazione
function base64DaTesto(t) {
  const b = new TextEncoder().encode(t);
  let s = '';
  for (let i = 0; i < b.length; i += 0x8000) s += String.fromCharCode.apply(null, b.subarray(i, i + 0x8000));
  return btoa(s);
}
function nomeFile(est) {
  return `${(S.comp.titolo || 'Senza titolo').replace(/[\\/:*?"<>|#&']/g, '').trim() || 'Senza titolo'}.${est}`;
}
async function consegna(nome, base64, tipo) {
  if (flutter()) {
    const ok = await flutter().callHandler('esporta', nome, base64, tipo);
    if (ok) avviso(`«${nome}» salvato`);
    return;
  }
  const a = document.createElement('a');
  a.href = `data:${tipo};base64,${base64}`;
  a.download = nome;
  document.body.appendChild(a); a.click(); a.remove();
}
async function pdf() {
  avviso('Preparazione del PDF…');
  const tk = S.tk;
  tk.setOptions({ pageWidth: 1400, pageHeight: 1980, scale: 100, adjustPageHeight: false, breaks: 'auto', footer: 'none', header: 'auto', pageMarginTop: 80, pageMarginBottom: 70, pageMarginLeft: 80, pageMarginRight: 80, spacingSystem: 12 });
  tk.loadData(meiCorrente());
  const { jsPDF } = window.jspdf;
  const doc = new jsPDF({ unit: 'mm', format: 'a4', orientation: 'portrait' });
  const appoggio = document.createElement('div');
  appoggio.style.cssText = 'position:fixed;left:-99999px;top:0;width:1400px';
  document.body.appendChild(appoggio);
  const n = tk.getPageCount();
  for (let p = 1; p <= n; p++) {
    appoggio.innerHTML = tk.renderToSVG(p);
    const svg = appoggio.querySelector('svg');
    if (p > 1) doc.addPage();
    await doc.svg(svg, { x: 0, y: 0, width: 210, height: 297 });
  }
  appoggio.remove();
  doc.setProperties({ title: S.comp.titolo, author: S.comp.autore || '', creator: 'Musicalia' });
  const b64 = doc.output('datauristring').split(',')[1];
  disegna();
  await consegna(nomeFile('pdf'), b64, 'application/pdf');
}
async function esporta(formato) {
  const st = strumento();
  const opz = { programma: GM[st && st.suono] ?? 0, nomeStrumento: st ? st.nome : '' };
  try {
    if (formato === 'pdf') await pdf();
    if (formato === 'midi') { S.tk.loadData(meiCorrente()); await consegna(nomeFile('mid'), S.tk.renderToMIDI(), 'audio/midi'); }
    if (formato === 'musicxml') await consegna(nomeFile('musicxml'), base64DaTesto(P.aMusicXml(S.comp, opz)), 'application/vnd.recordare.musicxml+xml');
    if (formato === 'mei') await consegna(nomeFile('mei'), base64DaTesto(meiCorrente()), 'application/mei+xml');
    if (formato === 'musicalia') await consegna(nomeFile('musicalia'), base64DaTesto(JSON.stringify(S.comp, null, 1)), 'application/json');
    if (formato === 'leggio') {
      if (flutter()) {
        await flutter().callHandler('biblioteca', nomeFile('mei'), meiCorrente(), S.comp.titolo, S.comp.autore || '', S.comp.strumento);
        avviso('Aggiunto alla biblioteca');
      } else avviso('Disponibile nell\'app');
    }
  } catch (e) {
    console.error(e);
    avviso('Esportazione non riuscita');
  }
}

// ---------------------------------------------------------------- tastiera del computer
function suTasto(e) {
  if (document.querySelector('dialog[open]')) return;
  if (e.target.matches('input, select, textarea')) return;
  const ctrl = e.ctrlKey || e.metaKey;
  const k = e.key;
  if (ctrl && k.toLowerCase() === 'z') { e.preventDefault(); if (e.shiftKey) ripeti(); else annulla(); return; }
  if (ctrl && k.toLowerCase() === 'y') { e.preventDefault(); ripeti(); return; }
  if (ctrl && k.toLowerCase() === 'c') { if (copia()) e.preventDefault(); return; }
  if (ctrl && k.toLowerCase() === 'x') { if (copia()) { e.preventDefault(); eliminaSelezione(); } return; }
  if (ctrl && k.toLowerCase() === 'v') { e.preventDefault(); incolla(); return; }
  if (ctrl && k.toLowerCase() === 'd') { e.preventDefault(); duplica(); return; }
  if (k === ' ') { e.preventDefault(); $('suona').click(); return; }
  if (/^[a-gA-G]$/.test(k) && !ctrl) { inserisciAltezza(altezzaVicina(k.toLowerCase())); return; }
  if (/^[1-7]$/.test(k)) { const d = [1, 2, 4, 8, 16, 32, 64][+k - 1]; if (S.modo === 'seleziona' && S.sel.length) suSelezione((x) => { x.d = d; }); S.durata = d; costruisciScheda(); aggiornaStato(); return; }
  if (k === '0') { inserisciPausa(); return; }
  if (k === '.') { S.punti = S.punti ? 0 : 1; if (S.modo === 'seleziona' && S.sel.length) suSelezione((x) => { x.p = x.p ? 0 : 1; }); costruisciScheda(); aggiornaStato(); return; }
  if (k === 'ArrowUp') { e.preventDefault(); sposta(ctrl ? 12 : 1); return; }
  if (k === 'ArrowDown') { e.preventDefault(); sposta(ctrl ? -12 : -1); return; }
  if (k === 'ArrowLeft') { e.preventDefault(); muovi(-1); return; }
  if (k === 'ArrowRight') { e.preventDefault(); muovi(1); return; }
  if (k === 'Delete' || k === 'Backspace') { e.preventDefault(); eliminaSelezione(); return; }
  if (k === 'Escape') { S.sel = []; S.modo = 'inserisci'; S.accordo = false; evidenzia(); costruisciScheda(); return; }
  if (k === '+' || k === '#') { suSelezione((x) => noteDi(x).forEach((n) => { n.alt = Math.min(2, (n.alt || 0) + 1); })); return; }
  if (k === '-') { suSelezione((x) => noteDi(x).forEach((n) => { n.alt = Math.max(-2, (n.alt || 0) - 1); })); return; }
  if (k === '=') { suSelezione((x) => noteDi(x).forEach((n) => { n.alt = 0; })); return; }
  if (k.toLowerCase() === 't') { suSelezione((x) => noteDi(x).forEach((n) => { n.leg = !n.leg; })); return; }
  if (k.toLowerCase() === 's') { legaturaPortamento(); }
}

// ---------------------------------------------------------------- avvio
async function caricaComposizione() {
  let comp = null;
  if (S.id) {
    try {
      const r = await fetch(`/composizioni/${encodeURIComponent(S.id)}.json`);
      if (r.ok) comp = await r.json();
    } catch (e) { /* nuova */ }
    if (!comp && !flutter()) try { comp = JSON.parse(localStorage.getItem(`musicalia-${S.id}`)); } catch (e) { /* niente */ }
  }
  if (!comp && parametri.get('da')) {
    $('attesa-testo').textContent = 'Preparazione dello spartito da correggere…';
    const { comp: c, rapporto } = await importaBrano(parametri.get('da'), parametri.get('originale'));
    comp = c;
    S.rapportoImport = rapporto;
  }
  if (!comp) comp = P.nuova({ pianoforte: true });
  S.comp = comp;
  if (comp.originale || comp.fonte) {
    S.toccoInserisce = false;   // in correzione un tocco seleziona, non scrive
    S.correzione = true;
  }
}
function collega() {
  $('suona').onclick = () => (S.esec ? fermaEsecuzione() : avviaEsecuzione());
  $('ferma').onclick = fermaEsecuzione;
  $('annulla').onclick = annulla;
  $('incolla').onclick = incolla;
  aggiornaIncolla();
  $('ripeti').onclick = ripeti;
  $('ingrandisci').onclick = () => { S.scala = Math.min(70, S.scala + 5); disegna(); };
  $('rimpicciolisci').onclick = () => { S.scala = Math.max(22, S.scala - 5); disegna(); };
  $('apri-impostazioni').onclick = apriImpostazioni;
  $('esporta').onclick = () => $('finestra-esporta').showModal();
  $('finestra-esporta').addEventListener('close', () => {
    const v = $('finestra-esporta').returnValue;
    if (v && v !== 'annulla') esporta(v);
  });
  $('schede').onclick = (e) => { const b = e.target.closest('button'); if (b) { S.scheda = b.dataset.s; costruisciScheda(); } };
  $('spartito').addEventListener('click', suTocco);
  $('spartito').addEventListener('pointermove', anteprima);
  document.addEventListener('keydown', suTasto);
  let t;
  window.addEventListener('resize', () => { clearTimeout(t); t = setTimeout(disegna, 250); });
}

async function avvioVerovio() {
  try {
    S.tk = new verovio.toolkit();
    S.strumenti = (await (await fetch('/dati/strumenti.json')).json()).strumenti;
    await caricaComposizione();
    preparaImpostazioni();
    collega();
    preparaCorrezione();
    costruisciTastiera();
    aggiorna();
    $('attesa').classList.add('via');
    motore.avvia();
    motore.carica(strumento().suono);
    if (parametri.get('nuovo') === '1') apriImpostazioni();
    if (S.rapportoImport) {
      salvaPresto();
      const r = S.rapportoImport;
      const parti = [`${r.note} note importate`];
      if (r.sospette) parti.push(`${r.sospette} battute da controllare`);
      if (r.perse) parti.push(`${r.perse} note in voci in più non riportate`);
      avviso(parti.join(' · '));
    }
  } catch (e) {
    console.error(e);
    $('attesa-testo').textContent = `Errore: ${e.message || e}`;
  }
}
// il modulo potrebbe essere già pronto quando questo script viene eseguito
if (window.verovioPronto) avvioVerovio();
else window.suVerovioPronto = avvioVerovio;
