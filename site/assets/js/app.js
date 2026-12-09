'use strict';
/* GDG Games vitrini — framework'süz, build adımsız. Tüm yollar göreceli (T-14).
   Veri: games.json (göreceli fetch). Kart HTML'i Talha'nın sitesindeki yapıyla aynıdır. */

const RELEASE_BASE = 'https://github.com/selcukdinc/gdg-games/releases/latest/download/';
const EMBED_ORIGIN = 'https://games.selcukdinc.dev/games/';

// Metinler content/tr.json'dan gelir; dosya yoksa/okunamazsa aşağıdaki varsayılanlar ve index.html'deki metinler kullanılır.
let TR = {};
function t(path, fallback) {
  const v = path.split('.').reduce((o, k) => (o == null ? undefined : o[k]), TR);
  return v == null ? fallback : v;
}
function applyTexts() {
  document.querySelectorAll('[data-i18n]').forEach(el => {
    let v = t(el.dataset.i18n);
    if (typeof v !== 'string') return;
    if (el.dataset.i18n === 'hero.eyebrow') v = v.replace(/\s*▮\s*$/, '');
    el.textContent = v;
  });
  if (TR.site && TR.site.lang) document.documentElement.lang = TR.site.lang;
  const nav = t('header.nav');
  if (Array.isArray(nav)) {
    document.getElementById('main-nav').innerHTML = nav.map(n => `<a href="${esc(n.href)}">${esc(n.label)}</a>`).join('');
  }
  const paras = t('about.paragraphs');
  if (Array.isArray(paras)) document.getElementById('about-paras').innerHTML = paras.map(p => `<p>${esc(p)}</p>`).join('');
  // Başlık: "GDG" harfleri Talha'daki gibi renkli, "Oyun" yeşil.
  const title = t('hero.title');
  if (typeof title === 'string') {
    const m = title.match(/^(G)(D)(G)\s+(\S+)\s*(.*)$/);
    document.getElementById('hero-title').innerHTML = m
      ? `<span class="c-b">G</span><span class="c-r">D</span><span class="c-y">G</span>&nbsp;<span class="c-g">${esc(m[4])}</span>${m[5] ? '&nbsp;' + esc(m[5]) : ''}`
      : esc(title);
  }
  if (TR.site && TR.site.title) document.title = 'GDG on Campus Selçuk University — ' + (TR.games ? TR.games.heading : 'Oyunlar');
}
function modeLabel(m) { return t('game_detail.mode_labels.' + m, m); }

let GAMES = [];
const ALL_DEFAULT = 'Tümü';
let ALL = ALL_DEFAULT;
let activeFilter = ALL;

// ─── Yardımcılar ─────────────────────────────────────────────
function esc(s) {
  return String(s == null ? '' : s).replace(/[&<>"']/g, c =>
    ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
}
function safeColor(c) { return /^#[0-9a-f]{6}$/i.test(c || '') ? c : '#4285F4'; }
function hex2rgba(hex, a) {
  const r = parseInt(hex.slice(1, 3), 16), g = parseInt(hex.slice(3, 5), 16), b = parseInt(hex.slice(5, 7), 16);
  return `rgba(${r},${g},${b},${a})`;
}
function accentStyle(g) {
  const a = safeColor(g.accent);
  return `--accent:${a};--accent-light:${hex2rgba(a, .09)};--accent-chip:${hex2rgba(a, .13)}`;
}
function cat(g) { return g.category || 'Oyun'; }
function slugPath(g) { return g.path || `games/${g.slug}/`; }

// ─── Kartlar (Talha'nın kart HTML'i) ─────────────────────────
function renderGames(filter) {
  const grid = document.getElementById('games-grid');
  const list = filter === ALL ? GAMES : GAMES.filter(g => cat(g) === filter);
  if (!list.length) {
    grid.innerHTML = `<div class="no-results">${esc(t('games.empty', 'Bu kategoride henüz oyun yok. 🎮'))}</div>`;
    return;
  }
  grid.innerHTML = list.map(g => {
    const img = g.thumbnail || g.image;
    return `
    <a class="game-card" href="${esc(slugPath(g))}" data-slug="${esc(g.slug)}"
       role="listitem" aria-label="${esc(g.title)} oyununun ayrıntılarını aç" aria-haspopup="dialog"
       style="${accentStyle(g)}">
      <div class="card-cover">
        ${img ? `<img src="${esc(img)}" alt="${esc(g.title)} kapak" loading="lazy">` : `<span aria-hidden="true">${esc(g.emoji)}</span>`}
      </div>
      <div class="card-body">
        <div class="card-meta-row">
          <div class="card-meta-left">
            <span class="card-cat">${esc(cat(g))}</span>
            <span class="card-new">${esc(t('games.new_badge', 'Yeni: Çevrimiçi'))}</span>
          </div>
          ${g.version ? `<span class="card-ver">v${esc(g.version)}</span>` : ''}
        </div>
        <div class="card-title">${esc(g.title)}</div>
        <div class="card-desc">${esc(g.desc || g.tagline)}</div>
        <span class="card-cta" aria-hidden="true">${esc(t('games.play', 'Oyna'))} →</span>
      </div>
    </a>`;
  }).join('');
  // Kapak görseli yoksa (thumb.webp henüz gelmediyse) emojiye düş.
  grid.querySelectorAll('.card-cover img').forEach(im => {
    im.addEventListener('error', () => {
      const g = GAMES.find(x => x.slug === im.closest('.game-card').dataset.slug);
      const span = document.createElement('span');
      span.setAttribute('aria-hidden', 'true');
      span.textContent = g && g.emoji ? g.emoji : '🎮';
      im.replaceWith(span);
    }, { once: true });
  });
}

function renderFilters() {
  const cats = [ALL, ...new Set(GAMES.map(cat))];
  const wrap = document.getElementById('filter-chips');
  wrap.innerHTML = cats.map(c =>
    `<button type="button" class="chip${c === activeFilter ? ' active' : ''}" data-cat="${esc(c)}" aria-pressed="${c === activeFilter}">${esc(c)}</button>`
  ).join('');
  wrap.querySelectorAll('.chip').forEach(btn => {
    btn.addEventListener('click', () => {
      activeFilter = btn.dataset.cat;
      wrap.querySelectorAll('.chip').forEach(b => {
        b.classList.toggle('active', b === btn);
        b.setAttribute('aria-pressed', String(b === btn));
      });
      renderGames(activeFilter);
    });
  });
}

function renderStats() {
  document.getElementById('stat-games').textContent = GAMES.length;
  // Üye / Etkinlik / Yıl değerleri tr.json'dan (stats.members_value ...); yoksa index.html'deki 50+, 12+, 3+.
  [['members', 'stat-members'], ['events', 'stat-events'], ['years', 'stat-years']].forEach(([k, id]) => {
    const v = t('stats.' + k + '_value');
    if (v != null) document.getElementById(id).textContent = v;
  });
}

// ─── Diyalog yönetimi (native <dialog>: odak tuzağı + Esc yerleşik) ─
const modal = document.getElementById('game-modal');
const panel = document.getElementById('embed-panel');
let lastTrigger = null;

function openDialog(dlg) {
  document.body.classList.add('modal-open');
  dlg.showModal();
  const first = dlg.querySelector('[data-autofocus]') || dlg.querySelector('button, a[href]');
  if (first) first.focus();
}
function wireDialog(dlg, onClosed) {
  dlg.addEventListener('close', () => {
    if (!document.querySelector('dialog[open]')) document.body.classList.remove('modal-open');
    if (onClosed) onClosed();
  });
  // Arka plana (backdrop) tıklayınca ya da ✕ ile kapat.
  dlg.addEventListener('click', e => {
    if (e.target === dlg || e.target.closest('[data-close]')) dlg.close();
  });
}

// ─── Detay modalı ────────────────────────────────────────────
function controlsTable(rows) {
  const hasAction = rows.some(r => r.action);
  return `<table class="controls-table"><thead><tr><th scope="col">${esc(t('game_detail.players', 'Oyuncu'))}</th><th scope="col">${esc(t('game_detail.keys', 'Tuşlar'))}</th>${hasAction ? `<th scope="col">${esc(t('game_detail.action', 'Eylem'))}</th>` : ''}</tr></thead><tbody>` +
    rows.map(r => `<tr><th scope="row">${esc(r.player)}</th><td>${esc(r.keys)}</td>${hasAction ? `<td>${esc(r.action || '')}</td>` : ''}</tr>`).join('') +
    '</tbody></table>';
}
function openModal(g, trigger) {
  lastTrigger = trigger;
  const modes = (g.modes || []).map(modeLabel);
  const controls = Array.isArray(g.controls) ? g.controls : [];
  modal.style.cssText = accentStyle(g);
  document.getElementById('modal-body').innerHTML = `
    <button type="button" class="modal-close" aria-label="Kapat" data-close>✕</button>
    <span class="card-cat">${esc(cat(g))}</span>
    <h2 id="modal-title">${esc(g.title)}</h2>
    ${g.tagline ? `<p>${esc(g.tagline)}</p>` : ''}
    <p style="margin-top:10px">${esc(g.desc || '')}</p>
    <div class="modal-facts">
      ${g.players ? `<span>👥 ${esc(t('game_detail.players', 'Oyuncu'))}: ${esc(g.players)}</span>` : ''}
      ${g.engine ? `<span>⚙️ ${esc(g.engine)}</span>` : ''}
      ${g.version ? `<span class="version-badge">${esc(t('game_detail.version', 'Sürüm'))} v${esc(g.version)}</span>` : ''}
    </div>
    ${modes.length ? `<h3>${esc(t('game_detail.modes', 'Mod'))}</h3><ul>${modes.map(m => `<li>${esc(m)}</li>`).join('')}</ul>` : ''}
    ${Array.isArray(t('game_detail.whats_new')) && t('game_detail.whats_new').length ? `<h3>${esc(t('game_detail.whats_new_heading', 'Yenilikler'))}</h3><ul class="whats-new-list">${t('game_detail.whats_new').map(w => `<li>${esc(w)}</li>`).join('')}</ul>` : ''}
    ${controls.length ? `<h3>${esc(t('game_detail.controls', 'Kontroller'))}</h3>${controlsTable(controls)}` : ''}
    ${g.authors && g.authors.length ? `<h3>${esc(t('game_detail.authors', 'Yapımcı'))}</h3><p>${esc([].concat(g.authors).join(', '))}</p>` : ''}
    <div class="modal-actions">
      <a class="btn-primary" href="${esc(slugPath(g))}" data-autofocus>▶ ${esc(t('games.play', 'Oyna'))}</a>
      <button type="button" class="btn-secondary" id="open-guide">📖 Modlar &amp; Kontroller</button>
      <button type="button" class="btn-secondary" id="open-embed">${esc(t('games.add_to_site', 'Bu oyunu sitene ekle'))}</button>
    </div>`;
  document.getElementById('open-guide').addEventListener('click', () => {
    modal.close();
    const el = document.getElementById('rehber');
    if (el) el.scrollIntoView({ behavior: 'smooth' });
  });
  document.getElementById('open-embed').addEventListener('click', () => openEmbedPanel(g));
  openDialog(modal);
}

// ─── "Bu oyunu sitene ekle" paneli ───────────────────────────
function talhaRecord(g) {
  const p = `games/${g.slug}/`;
  return `{\n  title: ${JSON.stringify(g.title)},\n  desc: ${JSON.stringify(g.desc || g.tagline || '')},\n` +
    `  category: ${JSON.stringify(cat(g))},\n  emoji: ${JSON.stringify(g.emoji || '🎮')},\n` +
    `  url: '${p}',\n  accent: ${JSON.stringify(safeColor(g.accent))},\n  image: '${p}thumb.webp'\n}`;
}
function iframeCode(g) {
  return `<iframe src="${EMBED_ORIGIN}${g.slug}/"\n        width="960" height="540" allow="fullscreen; gamepad"\n` +
    `        style="border:0;aspect-ratio:16/9;width:100%"\n        title="${g.title.replace(/"/g, '&quot;')}"></iframe>`;
}
function copyBlock(id, title, hint, text) {
  return `
    <div class="embed-block">
      <div class="embed-head">
        <h3 id="${id}-h">${title}</h3>
        <button type="button" class="copy-btn" data-copy="${id}" aria-describedby="${id}-h">Kopyala</button>
      </div>
      ${hint ? `<p>${hint}</p>` : ''}
      <pre class="code-box" id="${id}" tabindex="0" aria-labelledby="${id}-h">${esc(text)}</pre>
    </div>`;
}

function openEmbedPanel(g) {
  const zip = `${RELEASE_BASE}${g.slug}-web.zip`;
  const p = TR.add_to_site_panel || {};
  document.getElementById('embed-body').innerHTML = `
    <button type="button" class="modal-close" aria-label="${esc(p.close || 'Kapat')}" data-close>✕</button>
    <h2 id="embed-title">${esc(g.title)} — ${esc(p.title || 'Bu oyunu sitene ekle')}</h2>
    <p>${esc(p.intro || 'Üç adımda kendi vitrininize ekleyin.')}</p>
    <div class="embed-block">
      <h3>1) ${esc(p.step1 || 'Oyun paketini (zip) indirin ve sitenizin kök klasörüne açın (içinden games/bug-bash-arena/ çıkar).')}</h3>
      <div class="modal-actions" style="margin-top:8px"><a class="btn-primary" href="${esc(zip)}" rel="noopener" data-autofocus>⬇ ${esc(p.download || "Zip'i indir")} (${esc(g.slug)}-web.zip)</a></div>
      ${copyBlock('copy-zip', 'Zip bağlantısı', '', zip)}
    </div>
    ${copyBlock('copy-talha', '2) ' + esc(p.step2 || 'Kart kaydını kendi oyun listenize ekleyin.') + ' — Talha formatı', '', talhaRecord(g))}
    ${copyBlock('copy-ours', 'games.json kaydı (bizim format)', '', JSON.stringify(g, null, 2))}
    <p><strong>3)</strong> ${esc(p.step3 || 'Commit ve push yapın.')}</p>
    ${copyBlock('copy-iframe', esc(p.iframe_heading || 'Ya da oyunu iframe ile gömün'), '', iframeCode(g))}
    <p class="visually-hidden" role="status" aria-live="polite" id="copy-status"></p>`;
  panel.querySelectorAll('.copy-btn').forEach(b => { b.textContent = (p.copy || 'Kopyala'); });
  openDialog(panel);
}

// Kopyala (navigator.clipboard + execCommand yedeği)
async function copyText(text) {
  try {
    if (navigator.clipboard && window.isSecureContext) { await navigator.clipboard.writeText(text); return true; }
  } catch (e) { /* yedeğe düş */ }
  const ta = document.createElement('textarea');
  ta.value = text; ta.setAttribute('readonly', ''); ta.style.cssText = 'position:fixed;top:0;left:0;opacity:0';
  panel.appendChild(ta);
  ta.select();
  let ok = false;
  try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
  ta.remove();
  return ok;
}

panel.addEventListener('click', async e => {
  const btn = e.target.closest('[data-copy]');
  if (!btn) return;
  const ok = await copyText(document.getElementById(btn.dataset.copy).textContent);
  const old = btn.dataset.label || btn.textContent;
  btn.dataset.label = old;
  btn.textContent = ok ? t('add_to_site_panel.copied', 'Kopyalandı ✓') : 'Kopyalanamadı — elle seç';
  const st = document.getElementById('copy-status');
  if (st) st.textContent = ok ? 'Panoya kopyalandı' : 'Kopyalanamadı';
  setTimeout(() => { btn.textContent = old; }, 1800);
});

wireDialog(modal, () => { if (lastTrigger && lastTrigger.isConnected) lastTrigger.focus(); });
wireDialog(panel, () => {
  // Panel kapanınca odak modaldaki "Sitene ekle" butonuna döner.
  const b = document.getElementById('open-embed');
  if (modal.open && b) b.focus();
});

// Kart tıklaması → modal (JS yoksa bağlantı doğrudan oyuna gider)
document.getElementById('games-grid').addEventListener('click', e => {
  const a = e.target.closest('.game-card');
  if (!a || e.metaKey || e.ctrlKey || e.shiftKey || e.button === 1) return;
  const g = GAMES.find(x => x.slug === a.dataset.slug);
  if (!g) return;
  e.preventDefault();
  openModal(g, a);
});

// ─── Başlat ──────────────────────────────────────────────────
const optionalJson = url => fetch(url, { cache: 'no-cache' }).then(r => (r.ok ? r.json() : null)).catch(() => null);
Promise.all([
  fetch('games.json', { cache: 'no-cache' }).then(r => { if (!r.ok) throw new Error('games.json ' + r.status); return r.json(); }),
  optionalJson('content/tr.json')
])
  .then(([data, tr]) => {
    TR = tr || {};
    ALL = t('games.filter_all', ALL_DEFAULT);
    activeFilter = ALL;
    applyTexts();
    GAMES = Array.isArray(data) ? data : (data.games || []);
    renderStats();
    renderFilters();
    renderGames(ALL);
  })
  .catch(err => {
    console.error(err);
    document.getElementById('games-grid').innerHTML = '<div class="no-results">Oyun listesi yüklenemedi. Sayfayı yenilemeyi dene.</div>';
  });
