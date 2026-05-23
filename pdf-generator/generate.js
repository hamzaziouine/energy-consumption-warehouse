/**
 * Big Data — ASHRAE Energy Project PDF Generator
 *
 * Style: matches the Mamounia 2025 internship report — UIR academic look
 *   - Navy + teal accents, justified body, header/footer bars
 *   - Strict page-break-inside on tables, code blocks, callouts
 *   - Generous widows/orphans to avoid orphaned lines
 *   - Long code lines wrap (no horizontal overflow)
 *
 * Outputs:
 *   - rapport.pdf  (A4 portrait, academic)
 *   - slides.pdf   (A4 landscape, card-based deck)
 */

const fs = require('fs');
const path = require('path');
const { marked } = require('marked');
const hljs = require('highlight.js');
const { chromium } = require('playwright');

// ── PATHS ───────────────────────────────────────────────────────────────────

const PROJECT_ROOT  = path.resolve(__dirname, '..');
const RAPPORT_MD    = path.join(PROJECT_ROOT, 'rapport', 'rapport.md');
const SLIDES_MD     = path.join(PROJECT_ROOT, 'rapport', 'slides.md');
const CHEAT_MD      = path.join(PROJECT_ROOT, 'rapport', 'cheat_sheet.md');
const RAPPORT_PDF   = path.join(PROJECT_ROOT, 'rapport', 'rapport.pdf');
const SLIDES_PDF    = path.join(PROJECT_ROOT, 'rapport', 'slides.pdf');
const CHEAT_PDF     = path.join(PROJECT_ROOT, 'rapport', 'cheat_sheet.pdf');

const TEAM = [
  { name: 'Hamza Ziouine' },
  { name: 'Omar Tamouh' },
  { name: 'Oualid Fazouane' },
  { name: 'Abderahmane Zatri' },
];

const TITLE      = "Plateforme d'Analyse Prédictive de la Consommation Énergétique des Bâtiments Publics";
const SUBTITLE   = "Mini-Projet Big Data Technologies — UIR ESIN 4A — Mai 2026";
const COURSE     = "Génie Informatique - IA & Big Data | Université Internationale de Rabat";
const PROFS      = "Pr. Houda Benbrahim, Pr. Karim Baïna";
const SHORT_PROJ = "Big Data Technologies — ASHRAE Energy";

// ── COLOR PALETTE (Mamounia 2025 — navy + teal) ─────────────────────────────

const C = {
  navy:        '#1B2F4E',
  navyDark:    '#0F1F3A',
  teal:        '#2EA5B3',
  tealDark:    '#1E7A85',
  gold:        '#F4C842',
  text:        '#222222',
  textLight:   '#555555',
  textMuted:   '#888888',
  bg:          '#FFFFFF',
  bgTint:      '#F5F7FA',
  bgStripe:    '#FAFBFD',
  border:      '#E1E5EB',
  codeBg:      '#F7F8FA',
  codeText:    '#1B2F4E',
  // slide deck panel accents
  slideBlue:   '#2E5A9C',
  slideTeal:   '#2EA5B3',
  slideGreen:  '#4F9B5C',
  slidePurple: '#7B5BA6',
  slideOrange: '#D88A3C',
  slideRed:    '#B84545',
};

// ── MARKED ──────────────────────────────────────────────────────────────────

function setupMarked() {
  const renderer = new marked.Renderer();
  renderer.heading = function ({ text, depth }) {
    const id = String(text).toLowerCase().replace(/[^\w]+/g, '-');
    return `<h${depth} id="${id}">${text}</h${depth}>`;
  };
  renderer.image = function ({ href, title, text }) {
    // Inline-embed local images as base64 data URIs (bypasses file:// URL issues
    // with OneDrive paths containing spaces and é characters on Windows).
    try {
      const abs = path.isAbsolute(href) ? href : path.join(PROJECT_ROOT, href);
      if (fs.existsSync(abs)) {
        const ext = path.extname(abs).slice(1).toLowerCase();
        const mime = ext === 'jpg' ? 'image/jpeg' : `image/${ext}`;
        const b64 = fs.readFileSync(abs).toString('base64');
        const titleAttr = title ? ` title="${title}"` : '';
        return `<img src="data:${mime};base64,${b64}" alt="${text}"${titleAttr} />`;
      }
    } catch {}
    return `<img src="${href}" alt="${text}" />`;
  };
  renderer.code = function ({ text, lang }) {
    const language = lang || 'sql';
    let highlighted;
    try {
      highlighted = hljs.highlight(text, { language }).value;
    } catch {
      try { highlighted = hljs.highlightAuto(text).value; }
      catch { highlighted = text.replace(/</g, '&lt;').replace(/>/g, '&gt;'); }
    }
    return `<pre><code class="hljs language-${language}">${highlighted}</code></pre>`;
  };
  renderer.table = function ({ header, rows }) {
    const inline = (t) => String(t)
      .replace(/\*\*(.+?)\*\*/g, '<strong>$1</strong>')
      .replace(/\*(.+?)\*/g, '<em>$1</em>')
      .replace(/`(.+?)`/g, '<code>$1</code>');
    let html = '<table><thead><tr>';
    for (const c of header) html += `<th${c.align ? ` style="text-align:${c.align}"` : ''}>${inline(c.text)}</th>`;
    html += '</tr></thead><tbody>';
    for (const row of rows) {
      html += '<tr>';
      for (const c of row) html += `<td${c.align ? ` style="text-align:${c.align}"` : ''}>${inline(c.text)}</td>`;
      html += '</tr>';
    }
    html += '</tbody></table>';
    return html;
  };
  marked.setOptions({ renderer, gfm: true, breaks: false });
}

// ── HELPERS ─────────────────────────────────────────────────────────────────

function stripFrontMatter(md) {
  const lines = md.split('\n');
  let endIdx = 0;
  if (lines[0].trim() === '---') {
    for (let i = 1; i < lines.length; i++) {
      if (lines[i].trim() === '---') { endIdx = i + 1; break; }
    }
  }
  return lines.slice(endIdx).join('\n').replace(/^# Table des matieres[\s\S]*?(?=\n---)/m, '');
}

function teamHTML() {
  return TEAM.map(t => `${t.name} <span style="color:${C.textLight}">— N° ${t.num}</span>`).join('<br>');
}

function extractToc(md) {
  const out = [];
  const re = /^# (\d+)\.\s+(.+)$/gm;
  let m;
  while ((m = re.exec(md)) !== null) {
    if (!m[2].toLowerCase().includes('table des matieres')) {
      out.push({ num: m[1], title: m[2] });
    }
  }
  return out;
}

// ── RAPPORT CSS ─────────────────────────────────────────────────────────────

function rapportCSS() {
  return `
    @import url('https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600;700;800;900&family=Merriweather:wght@400;700;900&family=JetBrains+Mono:wght@400;500;600&display=swap');

    @page {
      size: A4;
      margin: 22mm 18mm 22mm 18mm;
    }

    * { box-sizing: border-box; }

    html, body {
      font-family: 'Inter', -apple-system, BlinkMacSystemFont, sans-serif;
      font-size: 10.5pt;
      line-height: 1.7;
      color: ${C.text};
      background: ${C.bg};
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
      word-wrap: break-word;
      overflow-wrap: anywhere;
    }

    /* ───── COVER ───── */
    .cover-page {
      page-break-after: always;
      min-height: 245mm;
      display: flex;
      flex-direction: column;
      background: white;
      padding: 0;
    }
    .cover-top-bar {
      height: 4px;
      background: ${C.teal};
      flex-shrink: 0;
    }
    .cover-body {
      flex: 1;
      display: flex;
      flex-direction: column;
      align-items: center;
      text-align: center;
      padding: 40mm 15mm 20mm 15mm;
    }
    .cover-uni {
      color: ${C.navy};
      font-size: 11pt;
      letter-spacing: 1.5pt;
      font-weight: 600;
      text-transform: uppercase;
      margin-bottom: 40mm;
    }
    .cover-label {
      color: ${C.teal};
      font-size: 10pt;
      font-weight: 700;
      letter-spacing: 2pt;
      text-transform: uppercase;
      margin-bottom: 8mm;
    }
    .cover-title {
      font-family: 'Merriweather', Georgia, serif;
      font-size: 26pt;
      font-weight: 900;
      color: ${C.navy};
      line-height: 1.2;
      letter-spacing: -0.5pt;
      margin: 0 0 6mm 0;
      max-width: 150mm;
    }
    .cover-rule {
      width: 60mm;
      height: 2pt;
      background: ${C.teal};
      margin: 4mm auto 8mm auto;
    }
    .cover-subtitle {
      font-family: 'Merriweather', Georgia, serif;
      font-style: italic;
      font-size: 13pt;
      color: ${C.navyDark};
      margin-bottom: 16mm;
      max-width: 140mm;
      line-height: 1.45;
    }
    .cover-table {
      margin: 8mm auto 0 auto;
      max-width: 140mm;
      border-collapse: collapse;
      width: 100%;
      page-break-inside: avoid;
      break-inside: avoid;
    }
    .cover-table td {
      padding: 3mm 5mm;
      border: 1px solid ${C.border};
      font-size: 10pt;
      vertical-align: top;
      text-align: left;
    }
    .cover-table td.label {
      background: ${C.bgTint};
      font-weight: 700;
      color: ${C.navy};
      width: 38%;
    }

    /* ───── TOC ───── */
    .toc-page {
      page-break-after: always;
      padding: 4mm 0;
    }
    .toc-header {
      font-family: 'Merriweather', Georgia, serif;
      color: ${C.navy};
      font-size: 22pt;
      font-weight: 900;
      padding-bottom: 4mm;
      border-bottom: 2pt solid ${C.teal};
      margin-bottom: 8mm;
    }
    .toc-list {
      list-style: none;
      padding: 0;
      margin: 0;
    }
    .toc-list li {
      padding: 3mm 0;
      border-bottom: 1px solid ${C.border};
      display: flex;
      align-items: baseline;
      gap: 4mm;
    }
    .toc-num {
      display: inline-block;
      min-width: 18mm;
      color: ${C.teal};
      font-weight: 700;
      font-size: 11pt;
    }
    .toc-text {
      font-size: 11pt;
      color: ${C.text};
      font-weight: 500;
    }

    /* ───── BODY HEADINGS ───── */
    h1 {
      font-family: 'Merriweather', Georgia, serif;
      color: ${C.navy};
      font-size: 20pt;
      font-weight: 900;
      margin: 12mm 0 4mm 0;
      padding-bottom: 3mm;
      border-bottom: 2pt solid ${C.teal};
      page-break-before: always;
      page-break-after: avoid;
      break-after: avoid;
    }
    h1:first-of-type, h1.no-break { page-break-before: avoid; }
    h2 {
      font-family: 'Inter', sans-serif;
      color: ${C.navy};
      font-size: 14pt;
      font-weight: 800;
      margin: 8mm 0 3mm 0;
      padding: 0;
      page-break-after: avoid;
      break-after: avoid;
    }
    h3 {
      font-family: 'Inter', sans-serif;
      color: ${C.navy};
      font-size: 11.5pt;
      font-weight: 700;
      margin: 6mm 0 2mm 0;
      padding-left: 3mm;
      border-left: 3pt solid ${C.teal};
      page-break-after: avoid;
      break-after: avoid;
    }
    h4 {
      font-size: 10.5pt;
      font-weight: 700;
      color: ${C.navyDark};
      margin: 4mm 0 2mm 0;
      page-break-after: avoid;
      break-after: avoid;
    }

    /* ───── PARAGRAPHS ───── */
    p {
      margin: 0 0 3mm 0;
      text-align: justify;
      hyphens: auto;
      -webkit-hyphens: auto;
      orphans: 3;
      widows: 3;
    }
    strong { color: ${C.navy}; font-weight: 700; }
    em { color: ${C.textLight}; font-style: italic; }
    a { color: ${C.teal}; text-decoration: none; }

    /* ───── TABLES ───── */
    table {
      width: 100%;
      border-collapse: collapse;
      margin: 4mm 0 6mm 0;
      font-size: 9pt;
      page-break-inside: avoid;
      break-inside: avoid;
      background: white;
      border: 1px solid ${C.border};
    }
    thead th {
      background: ${C.navy};
      color: white;
      font-weight: 600;
      padding: 3mm 4mm;
      text-align: left;
      font-size: 9pt;
      border-bottom: 1px solid ${C.navyDark};
    }
    tbody td {
      padding: 2.5mm 4mm;
      border-bottom: 1px solid ${C.border};
      vertical-align: top;
      font-size: 9pt;
      word-wrap: break-word;
      overflow-wrap: anywhere;
    }
    tbody tr:nth-child(even) { background: ${C.bgStripe}; }
    tbody tr:last-child td { border-bottom: none; }

    /* ───── CODE ───── */
    pre {
      background: ${C.codeBg};
      border: 1px solid ${C.border};
      border-left: 3pt solid ${C.teal};
      border-radius: 2pt;
      padding: 3mm 4mm;
      margin: 3mm 0 4mm 0;
      overflow-x: hidden;
      font-size: 8.5pt;
      line-height: 1.55;
      page-break-inside: avoid;
      break-inside: avoid;
      white-space: pre-wrap;
      word-wrap: break-word;
      overflow-wrap: anywhere;
    }
    pre code {
      font-family: 'JetBrains Mono', 'Fira Code', Consolas, monospace;
      color: ${C.codeText};
      background: none;
      padding: 0;
      font-size: 8.5pt;
      white-space: pre-wrap;
      word-wrap: break-word;
      overflow-wrap: anywhere;
    }
    code {
      font-family: 'JetBrains Mono', 'Fira Code', Consolas, monospace;
      background: ${C.bgTint};
      color: ${C.navyDark};
      padding: 0.5pt 3pt;
      border-radius: 2pt;
      font-size: 8.8pt;
      border: 1px solid ${C.border};
    }
    .hljs-keyword { color: #7B3DB5; font-weight: 600; }
    .hljs-string  { color: #2E7D32; }
    .hljs-number  { color: #B45309; }
    .hljs-comment { color: #888888; font-style: italic; }
    .hljs-built_in{ color: #1565C0; }
    .hljs-title   { color: #6A1B9A; font-weight: 600; }
    .hljs-type    { color: #C62828; }

    /* ───── LISTS ───── */
    ul, ol {
      margin: 2mm 0 4mm 0;
      padding-left: 7mm;
    }
    li {
      margin: 1mm 0;
      line-height: 1.6;
      text-align: justify;
    }
    li::marker { color: ${C.teal}; }

    /* ───── BLOCKQUOTE / INFO BOXES ───── */
    blockquote {
      background: ${C.bgTint};
      border-left: 3pt solid ${C.teal};
      padding: 3mm 5mm;
      margin: 3mm 0 4mm 0;
      font-size: 10pt;
      page-break-inside: avoid;
      break-inside: avoid;
    }
    blockquote p { margin: 0; color: ${C.text}; text-align: justify; }

    hr {
      border: none;
      height: 1px;
      background: ${C.border};
      margin: 6mm 0;
    }

    /* avoid splitting inline images */
    img, figure { page-break-inside: avoid; break-inside: avoid; }

    /* ───── FIGURES (screenshots) ───── */
    figure.screenshot {
      margin: 5mm 0 6mm 0;
      padding: 3mm;
      background: ${C.bgTint};
      border: 1pt solid ${C.border};
      border-radius: 3pt;
      page-break-inside: avoid;
      break-inside: avoid;
      text-align: center;
    }
    figure.screenshot img {
      max-width: 100%;
      max-height: 90mm;
      border: 1pt solid ${C.border};
      border-radius: 2pt;
      background: white;
    }
    figure.screenshot figcaption {
      margin-top: 3mm;
      font-size: 9pt;
      line-height: 1.4;
      color: ${C.textLight};
      text-align: left;
      padding: 0 3mm;
    }
    figure.screenshot figcaption strong { color: ${C.navy}; }
    figure.screenshot figcaption code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: white;
      color: ${C.navyDark};
      padding: 0.3mm 1.5mm;
      font-size: 8.5pt;
      border-radius: 2pt;
    }
  `;
}

// ── SLIDES CSS (separate layout) ────────────────────────────────────────────

function slidesCSS() {
  return `
    @import url('https://fonts.googleapis.com/css2?family=Inter:wght@300;400;500;600;700;800;900&family=Merriweather:wght@400;700;900&display=swap');

    @page {
      size: A4 landscape;
      margin: 0;
    }

    * { box-sizing: border-box; margin: 0; padding: 0; }

    html, body {
      font-family: 'Inter', -apple-system, sans-serif;
      color: ${C.text};
      background: white;
      -webkit-print-color-adjust: exact;
      print-color-adjust: exact;
    }

    /* ───── COVER SLIDE ───── */
    .slide-cover {
      page-break-after: always;
      width: 297mm;
      height: 210mm;
      background: ${C.navy};
      position: relative;
      display: flex;
    }
    .slide-cover::before {
      content: '';
      position: absolute;
      top: 0;
      left: 0;
      width: 100%;
      height: 8mm;
      background: ${C.gold};
    }
    .slide-cover::after {
      content: '';
      position: absolute;
      top: 8mm;
      left: 0;
      width: 12mm;
      height: calc(100% - 8mm);
      background: ${C.gold};
    }
    .cover-left {
      flex: 1.7;
      padding: 40mm 25mm 25mm 35mm;
      color: white;
      display: flex;
      flex-direction: column;
    }
    .cover-title-slide {
      font-family: 'Merriweather', Georgia, serif;
      font-size: 32pt;
      font-weight: 900;
      color: white;
      line-height: 1.15;
      margin-bottom: 6mm;
    }
    .cover-sub-slide {
      font-family: 'Merriweather', Georgia, serif;
      font-style: italic;
      font-size: 16pt;
      color: ${C.gold};
      margin-bottom: 8mm;
    }
    .cover-rule-slide {
      width: 60mm;
      height: 2pt;
      background: ${C.gold};
      margin-bottom: 25mm;
    }
    .cover-team {
      margin-top: auto;
      color: white;
      font-size: 11pt;
      line-height: 1.7;
    }
    .cover-team .lead {
      font-weight: 700;
      font-size: 13pt;
      color: white;
      margin-bottom: 2mm;
    }
    .cover-team .num { color: ${C.gold}; }
    .cover-team .meta {
      color: rgba(255,255,255,0.85);
      margin-top: 3mm;
      font-size: 10pt;
    }
    .cover-team .date {
      color: ${C.gold};
      font-weight: 600;
      margin-top: 2mm;
    }
    .cover-right {
      flex: 1;
      background: ${C.navyDark};
      padding: 25mm 20mm;
      display: flex;
      flex-direction: column;
      align-items: center;
      justify-content: center;
      text-align: center;
    }
    .cover-right .label {
      color: ${C.gold};
      font-size: 14pt;
      font-weight: 700;
      letter-spacing: 1pt;
      text-transform: uppercase;
      margin-bottom: 6mm;
    }
    .cover-right .year {
      font-family: 'Merriweather', Georgia, serif;
      color: white;
      font-size: 36pt;
      font-weight: 900;
      margin-bottom: 10mm;
    }
    .cover-right .uni {
      color: white;
      font-size: 10pt;
      letter-spacing: 1pt;
      margin-top: 8mm;
      border-top: 1pt solid rgba(255,255,255,0.3);
      padding-top: 4mm;
    }

    /* ───── CONTENT SLIDE ───── */
    .slide {
      page-break-after: always;
      width: 297mm;
      height: 210mm;
      background: ${C.bgTint};
      display: flex;
      flex-direction: column;
      position: relative;
    }
    .slide-header {
      background: ${C.navy};
      color: white;
      padding: 8mm 18mm 6mm 18mm;
      flex-shrink: 0;
    }
    .slide-header h1 {
      font-family: 'Merriweather', Georgia, serif;
      font-size: 22pt;
      font-weight: 900;
      color: white;
      line-height: 1.15;
      margin: 0;
    }
    .slide-accent {
      height: 5pt;
      background: ${C.gold};
      flex-shrink: 0;
    }
    .slide-body {
      flex: 1;
      padding: 8mm 16mm;
      display: flex;
      flex-direction: column;
      justify-content: space-between;
      overflow: hidden;
      gap: 4mm;
    }
    .slide-body ul {
      list-style: none;
      padding: 0;
      margin: 0;
      font-size: 13pt;
      line-height: 1.9;
      color: ${C.text};
    }
    .slide-body li {
      padding: 2mm 0 2mm 9mm;
      position: relative;
    }
    .slide-body li::before {
      content: '';
      position: absolute;
      left: 0;
      top: 6mm;
      width: 4mm;
      height: 4mm;
      background: ${C.teal};
      border-radius: 50%;
    }
    .slide-body strong { color: ${C.navy}; font-weight: 700; }
    .slide-body em { color: ${C.textLight}; font-style: italic; }
    .slide-body code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: white;
      color: ${C.navy};
      padding: 0.5mm 2mm;
      border: 1px solid ${C.border};
      border-radius: 2pt;
      font-size: 10.5pt;
    }
    .slide-footer {
      background: white;
      border-top: 1pt solid ${C.border};
      padding: 3mm 18mm;
      font-size: 8pt;
      color: ${C.textMuted};
      flex-shrink: 0;
      display: flex;
      justify-content: space-between;
      align-items: center;
    }
    .slide-footer .accent {
      width: 8pt;
      height: 8pt;
      background: ${C.gold};
      border-radius: 50%;
      display: inline-block;
      margin-right: 3mm;
    }

    /* ───── SLIDE 1 : STAT CARDS + PROBLEM BLOCK ───── */
    .stat-grid {
      display: grid;
      grid-template-columns: repeat(4, 1fr);
      gap: 8mm;
      margin: 4mm 0;
    }
    .stat-card {
      background: white;
      border: 1pt solid ${C.border};
      border-top: 4pt solid ${C.teal};
      border-radius: 3pt;
      padding: 6mm 4mm;
      text-align: center;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .stat-num {
      font-family: 'Merriweather', Georgia, serif;
      font-size: 40pt;
      font-weight: 900;
      color: ${C.navy};
      line-height: 1;
    }
    .stat-lbl {
      font-size: 10.5pt;
      color: ${C.textLight};
      text-transform: uppercase;
      letter-spacing: 1pt;
      margin-top: 4mm;
      font-weight: 600;
    }
    .stat-card { padding: 8mm 4mm; }
    .problem-block {
      background: white;
      border-left: 4pt solid ${C.gold};
      border-radius: 2pt;
      padding: 6mm 8mm;
      margin-top: 4mm;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.05);
    }
    .problem-lead {
      font-size: 12pt;
      line-height: 1.6;
      color: ${C.text};
      margin-bottom: 4mm;
    }
    .problem-lead strong { color: ${C.navy}; }
    .q-row {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 4mm;
    }
    .q-pill {
      background: ${C.bgTint};
      border: 1pt solid ${C.border};
      border-radius: 3pt;
      padding: 4mm 5mm;
      font-size: 11pt;
      color: ${C.text};
      display: flex;
      align-items: center;
      gap: 3mm;
    }
    .q-num {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      width: 8mm;
      height: 8mm;
      background: ${C.teal};
      color: white;
      border-radius: 50%;
      font-weight: 700;
      font-size: 11pt;
      flex-shrink: 0;
    }

    /* ───── SLIDE 2 : ARCHITECTURE DIAGRAM ───── */
    .arch-diagram {
      display: flex;
      flex-direction: column;
      gap: 4mm;
      align-items: center;
      padding: 4mm 0;
    }
    .arch-row {
      display: flex;
      align-items: stretch;
      gap: 3mm;
      width: 100%;
      justify-content: center;
    }
    .arch-node {
      background: white;
      border-radius: 3pt;
      padding: 4mm 5mm;
      flex: 1;
      max-width: 75mm;
      box-shadow: 0 2pt 4pt rgba(27,47,78,0.1);
      border-top: 4pt solid ${C.teal};
    }
    .node-source { border-top-color: #888; }
    .node-raw { border-top-color: #B45309; }
    .node-trusted { border-top-color: ${C.teal}; }
    .node-views { border-top-color: ${C.slidePurple}; }
    .node-spark { border-top-color: ${C.slideOrange}; }
    .node-ml { border-top-color: ${C.slideGreen}; }
    .node-label {
      font-size: 7.5pt;
      text-transform: uppercase;
      letter-spacing: 1pt;
      color: ${C.textLight};
      font-weight: 700;
      margin-bottom: 2mm;
    }
    .arch-node { padding: 5mm 6mm; }
    .node-title {
      font-size: 12pt;
      font-weight: 700;
      color: ${C.navy};
      margin-bottom: 2mm;
      line-height: 1.2;
    }
    .node-sub {
      font-size: 9.5pt;
      color: ${C.text};
      line-height: 1.4;
    }
    .arch-arrow {
      display: flex;
      align-items: center;
      justify-content: center;
      color: ${C.teal};
      font-size: 18pt;
      font-weight: 700;
      flex-shrink: 0;
      min-width: 6mm;
    }
    .arch-down {
      color: ${C.teal};
      font-size: 20pt;
      font-weight: 700;
      text-align: center;
      line-height: 1;
    }

    /* ───── SLIDE 3 : CHOICE GRID ───── */
    .choice-grid {
      display: grid;
      grid-template-columns: repeat(2, 1fr);
      gap: 6mm;
    }
    .choice-card {
      background: white;
      border-radius: 3pt;
      padding: 6mm 7mm;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
      border-left: 4pt solid ${C.teal};
      position: relative;
    }
    .choice-icon {
      position: absolute;
      top: 5mm;
      right: 6mm;
      width: 12mm;
      height: 12mm;
      background: ${C.navy};
      color: ${C.gold};
      border-radius: 50%;
      display: flex;
      align-items: center;
      justify-content: center;
      font-family: 'Merriweather', serif;
      font-size: 18pt;
      font-weight: 900;
    }
    .choice-card { padding: 7mm 8mm; }
    .choice-title {
      font-size: 14pt;
      font-weight: 700;
      color: ${C.navy};
      margin-bottom: 3mm;
      padding-right: 14mm;
    }
    .choice-body {
      font-size: 11pt;
      line-height: 1.55;
      color: ${C.text};
    }
    .choice-body code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: ${C.bgTint};
      color: ${C.navy};
      padding: 0.5mm 2mm;
      border-radius: 2pt;
      font-size: 9.5pt;
    }
    .choice-body strong { color: ${C.navy}; }

    /* ───── BAR CHARTS ───── */
    .chart-wrap {
      background: white;
      border-radius: 3pt;
      padding: 5mm 7mm;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .chart-title {
      font-size: 11pt;
      font-weight: 700;
      color: ${C.navy};
      margin-bottom: 5mm;
    }
    .chart-foot {
      font-size: 9pt;
      color: ${C.textLight};
      margin-top: 4mm;
      font-style: italic;
    }
    .chart-foot code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: ${C.bgTint};
      color: ${C.navy};
      padding: 0.3mm 1.5mm;
      font-size: 8.5pt;
      border-radius: 2pt;
    }
    .bar-chart {
      display: flex;
      flex-direction: column;
      gap: 3mm;
    }
    .bar-chart-tight { gap: 2mm; }
    .bar-chart-large { gap: 4mm; }
    .bar-row {
      display: grid;
      grid-template-columns: 65mm 1fr 18mm;
      align-items: center;
      gap: 3mm;
    }
    .bar-chart-tight .bar-row {
      grid-template-columns: 50mm 1fr 0;
    }
    .bar-label {
      font-size: 10pt;
      color: ${C.text};
      text-align: right;
      line-height: 1.3;
    }
    .bar-label-sm {
      font-size: 11pt;
      font-weight: 700;
      color: ${C.navy};
      text-align: right;
    }
    .bar-label .muted { color: ${C.textMuted}; font-size: 8.5pt; }
    .bar-track {
      background: ${C.bgTint};
      border-radius: 2pt;
      height: 11mm;
      position: relative;
      overflow: visible;
    }
    .bar-fill {
      height: 100%;
      border-radius: 2pt;
      display: flex;
      align-items: center;
      justify-content: flex-end;
      padding-right: 3mm;
      color: white;
      font-weight: 700;
      font-size: 11.5pt;
      min-width: 14mm;
      white-space: nowrap;
    }
    .bar-chart-tight .bar-track { height: 8mm; }
    .bar-chart-tight .bar-fill { font-size: 10pt; min-width: 12mm; }
    .bar-baseline { background: #888; }
    .bar-good { background: ${C.slideGreen}; }
    .bar-best { background: ${C.teal}; }
    .bar-mid { background: ${C.slideOrange}; }
    .bar-warn { background: ${C.slideRed}; }
    .bar-lr { background: #6B7C99; }
    .bar-rf { background: ${C.slideOrange}; }
    .bar-tag {
      font-size: 9pt;
      font-weight: 700;
      padding: 1mm 2mm;
      border-radius: 2pt;
      text-align: center;
    }
    .tag-ref { background: ${C.bgTint}; color: ${C.textLight}; }
    .tag-good { background: ${C.slideGreen}; color: white; }
    .tag-best { background: ${C.teal}; color: white; }

    /* ───── SLIDE 5 : SPLIT CONTENT ───── */
    .split-content {
      display: grid;
      grid-template-columns: 1fr 1.3fr;
      gap: 8mm;
    }
    .split-left, .split-right {
      background: white;
      border-radius: 3pt;
      padding: 6mm;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .step-list { display: flex; flex-direction: column; gap: 4mm; }
    .step {
      display: flex;
      align-items: flex-start;
      gap: 4mm;
      font-size: 10.5pt;
      line-height: 1.4;
      color: ${C.text};
    }
    .step-n {
      display: inline-flex;
      align-items: center;
      justify-content: center;
      width: 7mm;
      height: 7mm;
      background: ${C.teal};
      color: white;
      border-radius: 50%;
      font-size: 10pt;
      font-weight: 700;
      flex-shrink: 0;
    }
    .step code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: ${C.bgTint};
      padding: 0.5mm 2mm;
      border-radius: 2pt;
      font-size: 9pt;
    }
    .step em { color: ${C.textLight}; }
    .callout-bubble {
      background: ${C.navy};
      color: white;
      padding: 4mm 5mm;
      border-radius: 3pt;
      font-size: 10.5pt;
      line-height: 1.4;
      margin-top: 4mm;
      border-left: 4pt solid ${C.gold};
    }
    .callout-bubble strong { color: ${C.gold}; font-size: 14pt; }

    /* ───── SLIDE 6 : PIPELINE FLOW ───── */
    .pipeline-flow {
      display: flex;
      align-items: center;
      justify-content: space-between;
      gap: 2mm;
      background: white;
      padding: 6mm 5mm;
      border-radius: 3pt;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .pipe-stage {
      flex: 1;
      background: ${C.bgTint};
      border-radius: 3pt;
      padding: 4mm 3mm;
      text-align: center;
      border-top: 3pt solid ${C.teal};
    }
    .pipe-final { border-top-color: ${C.gold}; background: ${C.navy}; color: white; }
    .pipe-final .pipe-title, .pipe-final .pipe-sub { color: white; }
    .pipe-num {
      width: 8mm; height: 8mm;
      background: ${C.navy};
      color: white;
      border-radius: 50%;
      display: flex; align-items: center; justify-content: center;
      font-weight: 700; font-size: 10pt;
      margin: 0 auto 2mm auto;
    }
    .pipe-final .pipe-num { background: ${C.gold}; color: ${C.navy}; }
    .pipe-title { font-size: 9.5pt; font-weight: 700; color: ${C.navy}; line-height: 1.2; margin-bottom: 1mm; }
    .pipe-sub { font-size: 8pt; color: ${C.textLight}; line-height: 1.3; }
    .pipe-arrow { color: ${C.teal}; font-size: 14pt; font-weight: 700; flex-shrink: 0; }
    .feature-grid {
      display: flex;
      flex-direction: column;
      gap: 3mm;
      margin-top: 2mm;
    }
    .feat-cat {
      background: white;
      padding: 3mm 5mm;
      border-radius: 2pt;
      font-size: 10.5pt;
      color: ${C.text};
      border-left: 3pt solid ${C.teal};
      box-shadow: 0 1pt 3pt rgba(27,47,78,0.05);
    }
    .feat-tag {
      display: inline-block;
      padding: 1mm 3mm;
      border-radius: 2pt;
      font-size: 9pt;
      font-weight: 700;
      color: white;
      margin-right: 3mm;
    }
    .tag-time { background: ${C.slideBlue}; }
    .tag-build { background: ${C.slidePurple}; }
    .tag-meteo { background: ${C.slideTeal}; }
    .feat-cat strong { color: ${C.navy}; }

    /* ───── SLIDE 7 : COMPARISON TABLE ───── */
    .compare-table {
      width: 100%;
      border-collapse: collapse;
      background: white;
      border-radius: 3pt;
      overflow: hidden;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
      font-size: 10.5pt;
    }
    .compare-table thead th {
      background: ${C.navy};
      color: white;
      padding: 4mm 5mm;
      text-align: left;
      font-weight: 700;
      font-size: 10.5pt;
    }
    .compare-table th.col-best {
      background: ${C.teal};
    }
    .compare-table tbody td {
      padding: 3mm 5mm;
      border-bottom: 1px solid ${C.border};
      color: ${C.text};
    }
    .compare-table tbody tr:last-child td { border-bottom: none; }
    .compare-table tbody tr:nth-child(even) { background: ${C.bgStripe}; }
    .compare-table tbody td:first-child { font-weight: 600; color: ${C.navy}; }
    .compare-table strong { color: ${C.teal}; }
    .split-foot {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 4mm;
      margin-top: 4mm;
    }
    .foot-pill {
      background: white;
      border-left: 3pt solid ${C.gold};
      padding: 3mm 5mm;
      font-size: 10pt;
      color: ${C.text};
      border-radius: 2pt;
      line-height: 1.4;
    }
    .foot-pill code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: ${C.bgTint};
      padding: 0.3mm 1.5mm;
      font-size: 9pt;
      border-radius: 2pt;
    }
    .foot-pill strong { color: ${C.navy}; }

    /* ───── SLIDE 8 : RESULTS GRID ───── */
    .results-grid {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 5mm;
    }
    .metric-block {
      background: white;
      padding: 5mm;
      border-radius: 3pt;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .metric-title {
      font-size: 10pt;
      font-weight: 700;
      color: ${C.navy};
      margin-bottom: 4mm;
      padding-bottom: 2mm;
      border-bottom: 1pt solid ${C.border};
    }
    .result-foot {
      background: ${C.navy};
      color: white;
      padding: 4mm 6mm;
      border-radius: 3pt;
      font-size: 10pt;
      line-height: 1.5;
      margin-top: 3mm;
      border-left: 4pt solid ${C.gold};
    }
    .result-foot strong { color: ${C.gold}; }
    .insight-row {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 4mm;
      margin-top: 3mm;
    }
    .insight {
      background: white;
      padding: 4mm 5mm;
      border-radius: 2pt;
      font-size: 10pt;
      color: ${C.text};
      border-left: 3pt solid ${C.teal};
      line-height: 1.4;
    }
    .insight strong { color: ${C.navy}; }

    /* ───── SLIDE 10 : ROADMAP ───── */
    .roadmap {
      display: grid;
      grid-template-columns: repeat(5, 1fr);
      gap: 3mm;
    }
    .rm-card {
      background: white;
      border-radius: 3pt;
      padding: 5mm 4mm;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
      border-top: 4pt solid ${C.teal};
      display: flex;
      flex-direction: column;
      gap: 3mm;
    }
    .rm-high { border-top-color: ${C.gold}; }
    .rm-med { border-top-color: ${C.teal}; }
    .rm-future { border-top-color: ${C.slidePurple}; }
    .rm-num {
      width: 10mm; height: 10mm;
      background: ${C.navy};
      color: white;
      border-radius: 50%;
      display: flex; align-items: center; justify-content: center;
      font-family: 'Merriweather', serif;
      font-weight: 900;
      font-size: 14pt;
    }
    .rm-high .rm-num { background: ${C.gold}; color: ${C.navy}; }
    .rm-title {
      font-size: 11pt;
      font-weight: 700;
      color: ${C.navy};
      line-height: 1.2;
    }
    .rm-body {
      font-size: 9pt;
      color: ${C.text};
      line-height: 1.4;
      flex: 1;
    }
    .rm-body code {
      font-family: 'JetBrains Mono', Consolas, monospace;
      background: ${C.bgTint};
      padding: 0.3mm 1.5mm;
      font-size: 8pt;
      border-radius: 2pt;
    }
    .rm-impact {
      font-size: 8.5pt;
      color: ${C.textLight};
      border-top: 1pt solid ${C.border};
      padding-top: 2mm;
    }
    .rm-impact strong { color: ${C.navy}; }
    .closing {
      text-align: center;
      font-family: 'Merriweather', serif;
      font-style: italic;
      font-size: 13pt;
      color: ${C.navy};
      margin-top: 4mm;
    }

    /* ───── SECONDARY CONTENT BLOCKS (added for slide density) ───── */
    .bottom-strip {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 5mm;
      margin-top: auto;
    }
    .strip-item {
      background: white;
      padding: 4mm 6mm;
      border-radius: 2pt;
      font-size: 10pt;
      color: ${C.text};
      border-left: 3pt solid ${C.gold};
      line-height: 1.4;
      box-shadow: 0 1pt 3pt rgba(27,47,78,0.05);
    }
    .strip-item strong { color: ${C.navy}; }

    .tech-ribbon {
      display: flex;
      flex-wrap: wrap;
      gap: 3mm;
      justify-content: center;
      align-items: center;
      background: ${C.navy};
      padding: 5mm 6mm;
      border-radius: 3pt;
      margin-top: auto;
    }
    .tech-pill {
      background: ${C.navyDark};
      color: white;
      padding: 2mm 5mm;
      border-radius: 3pt;
      font-size: 10pt;
      font-weight: 600;
      border: 1pt solid ${C.teal};
    }
    .tech-pill.gold { border-color: ${C.gold}; color: ${C.gold}; }

    .summary-box {
      background: ${C.navy};
      color: white;
      padding: 5mm 7mm;
      border-radius: 3pt;
      font-size: 11pt;
      line-height: 1.5;
      border-left: 4pt solid ${C.gold};
      margin-top: auto;
    }
    .summary-box strong { color: ${C.gold}; }

    .three-col {
      display: grid;
      grid-template-columns: repeat(3, 1fr);
      gap: 4mm;
      margin-top: auto;
    }
    .insight-col {
      background: white;
      padding: 4mm 5mm;
      border-radius: 2pt;
      font-size: 9.5pt;
      color: ${C.text};
      border-top: 3pt solid ${C.teal};
      line-height: 1.45;
      box-shadow: 0 1pt 3pt rgba(27,47,78,0.05);
    }
    .insight-col strong { color: ${C.navy}; }

    .two-col-foot {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 4mm;
      margin-top: auto;
    }
    .two-col-foot > div {
      background: white;
      padding: 4mm 6mm;
      border-radius: 2pt;
      font-size: 10pt;
      color: ${C.text};
      border-left: 3pt solid ${C.teal};
      line-height: 1.45;
      box-shadow: 0 1pt 3pt rgba(27,47,78,0.05);
    }
    .two-col-foot strong { color: ${C.navy}; }

    .why-block {
      background: white;
      padding: 5mm 7mm;
      border-radius: 3pt;
      border-left: 4pt solid ${C.gold};
      font-size: 10.5pt;
      line-height: 1.5;
      color: ${C.text};
      margin-top: auto;
      box-shadow: 0 2pt 6pt rgba(27,47,78,0.08);
    }
    .why-block strong { color: ${C.navy}; font-size: 12pt; }

    .strategy-box {
      background: ${C.bgTint};
      padding: 5mm 7mm;
      border-radius: 3pt;
      border-left: 4pt solid ${C.slidePurple};
      font-size: 10.5pt;
      line-height: 1.55;
      color: ${C.text};
      margin-top: auto;
    }
    .strategy-box strong { color: ${C.slidePurple}; font-weight: 700; }

    .timeline {
      background: ${C.navy};
      color: white;
      padding: 5mm 7mm;
      border-radius: 3pt;
      font-size: 10.5pt;
      line-height: 1.6;
      margin-top: auto;
      text-align: center;
    }
    .timeline strong { color: ${C.gold}; }
    .timeline .sep { color: ${C.teal}; padding: 0 3mm; font-weight: 700; }
  `;
}

// ── RAPPORT HTML ────────────────────────────────────────────────────────────

function inlineImages(html) {
  return html.replace(/<img\s+([^>]*?)src="([^"]+)"([^>]*?)>/g, (match, pre, src, post) => {
    try {
      if (src.startsWith('data:') || src.startsWith('http')) return match;
      const abs = path.isAbsolute(src) ? src : path.join(PROJECT_ROOT, src);
      if (fs.existsSync(abs)) {
        const ext = path.extname(abs).slice(1).toLowerCase();
        const mime = ext === 'jpg' ? 'image/jpeg' : `image/${ext}`;
        const b64 = fs.readFileSync(abs).toString('base64');
        return `<img ${pre}src="data:${mime};base64,${b64}"${post}>`;
      }
    } catch {}
    return match;
  });
}

function buildRapportHTML(md) {
  const toc = extractToc(md);
  const stripped = stripFrontMatter(md)
    .replace(/^# (\d+\.\s.+)$/gm, '## $1');
  const html = inlineImages(marked.parse(stripped));
  const tocHTML = toc.map(s =>
    `<li><span class="toc-num">${s.num}.</span><span class="toc-text">${s.title}</span></li>`
  ).join('');

  const baseHref = 'file:///' + PROJECT_ROOT.replace(/\\/g, '/').replace(/ /g, '%20') + '/';
  return `<!DOCTYPE html>
<html lang="fr"><head><meta charset="UTF-8">
<base href="${baseHref}">
<title>Rapport — Big Data Technologies</title>
<style>${rapportCSS()}</style>
</head><body>

  <div class="cover-page">
    <div class="cover-top-bar"></div>
    <div class="cover-body">
      <div class="cover-uni">Université Internationale de Rabat</div>
      <div class="cover-label">Mini-Projet — Big Data Technologies</div>
      <h1 class="cover-title">${TITLE}</h1>
      <div class="cover-rule"></div>
      <div class="cover-subtitle">Hortonworks Data Platform 3.0 · Apache Hive · Apache Spark MLlib · Apache Zeppelin</div>
      <table class="cover-table">
        <tr><td class="label">Equipe</td><td>${TEAM.map(t => `${t.name} (N° ${t.num})`).join('<br>')}</td></tr>
        <tr><td class="label">Filière</td><td>Génie Informatique — Spécialité IA &amp; Big Data</td></tr>
        <tr><td class="label">Module</td><td>Big Data Technologies (S8 — ESIN 4A)</td></tr>
        <tr><td class="label">Professeurs</td><td>${PROFS}</td></tr>
        <tr><td class="label">Établissement</td><td>Université Internationale de Rabat</td></tr>
        <tr><td class="label">Dataset</td><td>ASHRAE Great Energy Predictor III (Kaggle 2019)</td></tr>
        <tr><td class="label">Année universitaire</td><td>2025 — 2026</td></tr>
      </table>
    </div>
  </div>

  <div class="toc-page">
    <div class="toc-header">Table des matières</div>
    <ul class="toc-list">${tocHTML}</ul>
  </div>

  <div class="content">${html}</div>

</body></html>`;
}

// ── SLIDES HTML ─────────────────────────────────────────────────────────────

function buildSlidesHTML(md) {
  const stripped = stripFrontMatter(md);

  // Each "# Slide N : title" becomes a separate slide page.
  // Split on `# Slide` boundaries.
  const slideBlocks = stripped.split(/^# Slide\s+\d+\s*:\s*/m).filter(b => b.trim());
  // Each block: first line = title, rest = bullets

  const slidesHTML = slideBlocks.map((block, idx) => {
    const lines = block.trim().split('\n');
    const title = lines[0].replace(/^[-•]\s*/, '').trim();
    const bodyMd = lines.slice(1).join('\n').trim();
    const bodyHTML = marked.parse(bodyMd);
    return `
    <div class="slide">
      <div class="slide-header">
        <h1>${title}</h1>
      </div>
      <div class="slide-accent"></div>
      <div class="slide-body">${bodyHTML}</div>
      <div class="slide-footer">
        <span><span class="accent"></span>${COURSE}</span>
        <span>Slide ${idx + 1} / ${slideBlocks.length} · ${SHORT_PROJ}</span>
      </div>
    </div>`;
  }).join('\n');

  return `<!DOCTYPE html>
<html lang="fr"><head><meta charset="UTF-8">
<title>Slides — Soutenance Big Data</title>
<style>${slidesCSS()}</style>
</head><body>

  <div class="slide-cover">
    <div class="cover-left">
      <div class="cover-title-slide">Plateforme d'Analyse Prédictive</div>
      <div class="cover-sub-slide">Consommation Énergétique des Bâtiments Publics</div>
      <div class="cover-rule-slide"></div>
      <div class="cover-team">
        <div class="lead">Equipe</div>
        ${TEAM.map(t => `<div>${t.name} <span class="num">— N° ${t.num}</span></div>`).join('')}
        <div class="meta">Genie Informatique · IA &amp; Big Data</div>
        <div class="meta">Universite Internationale de Rabat · S8 — ESIN 4A</div>
        <div class="date">Soutenance · Mai 2026</div>
      </div>
    </div>
    <div class="cover-right">
      <div class="label">Big Data Technologies</div>
      <div class="year">2025—2026</div>
      <div style="color:white;font-size:11pt;font-weight:600;">Mini-Projet</div>
      <div style="color:rgba(255,255,255,0.85);font-size:9pt;margin-top:3mm;">${PROFS}</div>
      <div class="uni">UNIVERSITÉ<br>INTERNATIONALE DE RABAT</div>
    </div>
  </div>

  ${slidesHTML}

</body></html>`;
}

// ── CHEAT SHEET HTML (reuse rapport CSS, simpler cover) ─────────────────────

function buildCheatHTML(md) {
  const stripped = stripFrontMatter(md);
  const html = marked.parse(stripped);
  return `<!DOCTYPE html>
<html lang="fr"><head><meta charset="UTF-8">
<title>Cheat Sheet — Equipe Big Data</title>
<style>${rapportCSS()}
  /* Cheat sheet overrides : skip cover/TOC machinery */
  h1 { page-break-before: auto; }
  h1:first-of-type { margin-top: 0; }
  .cheat-cover {
    page-break-after: always;
    min-height: 245mm;
    display: flex;
    flex-direction: column;
    background: white;
  }
  .cheat-cover .top-bar { height: 4px; background: ${C.teal}; }
  .cheat-cover .body {
    flex: 1;
    display: flex;
    flex-direction: column;
    align-items: center;
    text-align: center;
    padding: 50mm 15mm;
  }
  .cheat-cover .uni { color: ${C.navy}; font-size: 11pt; letter-spacing: 1.5pt; font-weight: 600; text-transform: uppercase; margin-bottom: 30mm; }
  .cheat-cover .label { color: ${C.teal}; font-size: 10pt; font-weight: 700; letter-spacing: 2pt; text-transform: uppercase; margin-bottom: 6mm; }
  .cheat-cover .title { font-family: 'Merriweather', Georgia, serif; font-size: 28pt; font-weight: 900; color: ${C.navy}; line-height: 1.2; max-width: 150mm; margin-bottom: 4mm; }
  .cheat-cover .rule { width: 60mm; height: 2pt; background: ${C.teal}; margin: 4mm auto 6mm auto; }
  .cheat-cover .sub { font-family: 'Merriweather', Georgia, serif; font-style: italic; font-size: 13pt; color: ${C.navyDark}; max-width: 140mm; }
  .cheat-cover .stamp { margin-top: auto; padding: 6mm 10mm; background: ${C.bgTint}; border-left: 3pt solid ${C.gold}; max-width: 140mm; text-align: left; font-size: 10pt; }
  .cheat-cover .stamp strong { color: ${C.navy}; }
</style>
</head><body>
  <div class="cheat-cover">
    <div class="top-bar"></div>
    <div class="body">
      <div class="uni">Universite Internationale de Rabat — ESIN 4A</div>
      <div class="label">Cheat Sheet Equipe — Document Interne</div>
      <h1 class="title">Soutenance Big Data Technologies</h1>
      <div class="rule"></div>
      <div class="sub">Tout ce qu'il faut savoir pour la soutenance ASHRAE Energy en 5 minutes de lecture</div>
      <div class="stamp">
        <strong>Equipe :</strong> Hamza Ziouine · Omar Tamouh · Oualid Fazouane · Abderahmane Zatri<br>
        <strong>Soutenance :</strong> Mai 2026 · Duree 10 min · Q&amp;A ~5 min<br>
        <strong>Confidentialite :</strong> document interne — NE PAS partager au jury
      </div>
    </div>
  </div>
  <div class="content">${html}</div>
</body></html>`;
}

// ── PDF RENDERER ────────────────────────────────────────────────────────────

async function renderPDF({ html, outPath, label, withChrome }) {
  console.log(`\nRendering ${label} ...`);
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.setContent(html, { waitUntil: 'networkidle' });
    await page.waitForTimeout(2500); // give fonts time to load

    const opts = {
      path: outPath,
      printBackground: true,
      preferCSSPageSize: true, // honor @page size from CSS (lets slides go landscape)
    };
    if (withChrome) {
      opts.format = 'A4';
      opts.margin = { top: '22mm', right: '18mm', bottom: '22mm', left: '18mm' };
      opts.displayHeaderFooter = true;
      opts.headerTemplate = `
        <div style="width:100%;font-family:Inter,sans-serif;font-size:8pt;color:${C.textMuted};padding:0 18mm;display:flex;justify-content:space-between;align-items:center;border-bottom:1pt solid ${C.teal};padding-bottom:2mm;">
          <span style="font-weight:600;color:${C.navy};">${SHORT_PROJ} — Equipe Ziouine · Tamouh · Fazouane · Zatri</span>
          <span style="color:${C.navy};font-weight:700;">UIR · ESIN 4A</span>
        </div>`;
      opts.footerTemplate = `
        <div style="width:100%;font-family:Inter,sans-serif;font-size:8pt;color:${C.textMuted};padding:0 18mm;display:flex;justify-content:space-between;align-items:center;border-top:1pt solid ${C.teal};padding-top:2mm;">
          <span>${COURSE}</span>
          <span>Page <span class="pageNumber"></span> / <span class="totalPages"></span></span>
        </div>`;
    }
    await page.pdf(opts);
  } finally {
    await browser.close();
  }
  const size = (fs.statSync(outPath).size / 1024).toFixed(0);
  console.log(`  Saved: ${outPath} (${size} KB)`);
}

// ── MAIN ────────────────────────────────────────────────────────────────────

async function main() {
  console.log('='.repeat(64));
  console.log('  Big Data — ASHRAE Energy PDF Generator (Mamounia 2025 style)');
  console.log('='.repeat(64));
  setupMarked();

  const which = (process.argv[2] || 'all').toLowerCase();

  if (which === 'rapport' || which === 'all') {
    const md = fs.readFileSync(RAPPORT_MD, 'utf-8');
    const html = buildRapportHTML(md);
    fs.writeFileSync(path.join(__dirname, 'rapport.html'), html, 'utf-8');
    await renderPDF({ html, outPath: RAPPORT_PDF, label: 'Rapport', withChrome: true });
  }
  if (which === 'slides' || which === 'all') {
    const md = fs.readFileSync(SLIDES_MD, 'utf-8');
    const html = buildSlidesHTML(md);
    fs.writeFileSync(path.join(__dirname, 'slides.html'), html, 'utf-8');
    await renderPDF({ html, outPath: SLIDES_PDF, label: 'Slides', withChrome: false });
  }
  if (which === 'cheatsheet' || which === 'cheat' || which === 'all') {
    const md = fs.readFileSync(CHEAT_MD, 'utf-8');
    const html = buildCheatHTML(md);
    fs.writeFileSync(path.join(__dirname, 'cheat_sheet.html'), html, 'utf-8');
    await renderPDF({ html, outPath: CHEAT_PDF, label: 'Cheat Sheet', withChrome: true });
  }

  console.log('\nDone.');
}

main().catch(err => { console.error('Fatal:', err); process.exit(1); });
