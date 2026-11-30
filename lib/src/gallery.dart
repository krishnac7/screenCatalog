/// A static HTML page for one run. Pure Dart, no scripts from anywhere else.
library;

import 'dart:convert';

import 'inspect.dart';

const HtmlEscape _escape = HtmlEscape(
  HtmlEscapeMode(escapeLtGt: true, escapeQuot: true, escapeApos: true),
);

String _e(Object? value) => _escape.convert('$value');

/// Builds `index.html` from a manifest. Image paths are relative, so the
/// output directory can be zipped, uploaded as a CI artifact or opened from
/// disk.
String buildGallery(Map<String, Object?> manifest) {
  final frames =
      (manifest['frames'] as List? ?? const []).cast<Map<String, Object?>>();
  final totals = (manifest['totals'] as Map?)?.cast<String, Object?>() ?? {};
  final config = (manifest['config'] as Map?)?.cast<String, Object?>() ?? {};
  final byScreen = <String, List<Map<String, Object?>>>{};
  for (final f in frames) {
    byScreen.putIfAbsent('${f['screen']}', () => []).add(f);
  }
  final name = '${config['package_name'] ?? ''}';
  final threshold = (config['threshold'] as num?)?.toDouble() ?? 0;
  final inspect = (manifest['inspect'] as Map?)?.cast<String, Object?>();
  final baselineMode = inspect?['baseline'] == true ||
      (config['baseline'] != null && '${config['baseline']}'.isNotEmpty);
  final b = StringBuffer()
    ..writeln('<!doctype html>')
    ..writeln('<html lang="en"><head><meta charset="utf-8">')
    ..writeln(
      '<meta name="viewport" content="width=device-width, initial-scale=1">',
    )
    ..writeln(
      '<title>${_e(name.isEmpty ? 'Screens' : '$name screens')}</title>',
    )
    ..writeln('<style>$_css</style></head><body>')
    ..writeln('<header><h1>${_e(name.isEmpty ? 'Screens' : name)}</h1>')
    ..writeln(
      '<p class="meta">${_e(totals['rendered'] ?? 0)} frames'
      ' · ${_e(totals['errors'] ?? 0)} with errors'
      '${totals['changed'] == null ? '' : ' · ${_e(totals['changed'])} changed against the baseline'}'
      ' · ${_e(((totals['ms'] as num? ?? 0) / 1000).toStringAsFixed(1))} s'
      '${(manifest['git_sha'] ?? '').toString().isEmpty ? '' : ' · ${_e(manifest['git_sha'])}'}'
      '${(manifest['flutter'] ?? '').toString().isEmpty ? '' : ' · Flutter ${_e(manifest['flutter'])}'}'
      '</p>',
    )
    ..writeln(
      '<p class="meta">Rendered by <code>flutter test</code> on '
      '${_e(manifest['host'])}. Layout, type and colour are the app\'s own '
      'widgets; this is not a device capture.</p>',
    )
    ..writeln('<nav aria-label="Run files">');
  if (manifest['overview'] == 'overview.png') {
    b.writeln('<a href="overview.png">Whole-app overview</a> · ');
  }
  if (manifest['contact_sheet'] == 'contact_sheet.png') {
    b.writeln('<a href="contact_sheet.png">Contact sheet</a> · ');
  }
  b.writeln('<a href="manifest.json">Run manifest</a></nav>');
  final channels =
      (manifest['stubbed_channels'] as List? ?? const []).whereType<String>();
  if (channels.isNotEmpty) {
    b.writeln(
      '<p class="meta">Plugin stand-ins: ${channels.map(_e).join(', ')}</p>',
    );
  }
  for (final warning
      in (manifest['warnings'] as List? ?? const []).whereType<String>()) {
    b.writeln('<p class="msg">${_e(warning)}</p>');
  }
  b
    ..writeln(
      '<div class="bar"><input id="q" type="search" '
      'placeholder="Filter by screen, state, theme, device" '
      'aria-label="Filter frames">'
      '<label><input type="checkbox" id="only"> problems and changes only</label>'
      '<button type="button" id="theme-toggle" class="theme-btn" aria-pressed="false">Theme: Auto</button>'
      '${baselineMode ? '<p class="meta">Open a frame to compare the approved baseline with this run. Baselines change only with <code>--update-baseline</code>.</p>' : ''}'
      '</div>',
    )
    ..writeln('</header><main>');
  final sections =
      <String, List<MapEntry<String, List<Map<String, Object?>>>>>{};
  for (final entry in byScreen.entries) {
    final section = '${entry.value.first['section'] ?? ''}';
    sections.putIfAbsent(section, () => []).add(entry);
  }
  final other = sections.remove('');
  if (other != null) sections[''] = other;
  final grouped = sections.keys.any((s) => s.isNotEmpty);
  String? previousSection;
  for (final entry in sections.values.expand((entries) => entries)) {
    final section = '${entry.value.first['section'] ?? ''}';
    if (grouped && section != previousSection) {
      b.writeln('<h2>${_e(section.isEmpty ? 'Other' : section)}</h2>');
      previousSection = section;
    }
    b.writeln(
      '<section data-screen="${_e(entry.key)}"><h2>${_e(entry.key)}</h2>'
      '<div class="row">',
    );
    for (final f in entry.value) {
      final diff = (f['diff'] as Map?)?.cast<String, Object?>();
      final ratio = (diff?['ratio'] as num?)?.toDouble();
      final changed = (ratio ?? 0) > threshold;
      final isNew = diff?['baseline_missing'] == true;
      final error = f['status'] == 'error';
      final warnings = (f['warnings'] as List? ?? const []).cast<Object?>();
      final errors = (f['errors'] as List? ?? const []).cast<Object?>();
      final shown = '${f['framed'] ?? f['file'] ?? ''}';
      final label = [
        f['state'] ?? '',
        f['theme'] ?? '',
        f['device'] ?? '',
        if ('${f['locale'] ?? ''}'.isNotEmpty) f['locale'],
        if (f['text_scale'] != null && f['text_scale'] != 1.0)
          'text x${f['text_scale']}',
      ].where((p) => '$p'.isNotEmpty).join(' · ');
      final flag = error || changed || isNew || warnings.isNotEmpty;
      final baselineFile = '${f['baseline_file'] ?? ''}';
      b
        ..writeln(
          '<figure data-k="${_e('${f['id']} $label'.toLowerCase())}" '
          'data-flag="${flag ? 1 : 0}" data-frame="${_e(f['id'])}" '
          'class="${error ? 'err' : changed ? 'chg' : ''}'
          '${f['framed'] == null ? '' : ' fr'}">',
        )
        ..writeln(
          shown.isEmpty
              ? '<div class="none">no picture</div>'
              : '<button type="button" class="inspect-open" data-frame="${_e(f['id'])}" '
                  'aria-label="Inspect ${_e('${f['screen']}, $label')}">'
                  '<img loading="lazy" src="${_e(shown)}" '
                  'alt="${_e('${f['screen']}, $label')}"></button>',
        )
        ..writeln(
          '<figcaption><span>${_e(label)}</span>'
          '<span class="dim">${_e(f['pixels'] ?? '')} · ${_e(f['ms'] ?? 0)} ms</span>',
        );
      if (error) b.writeln('<span class="tag bad">error</span>');
      if (changed) {
        b.writeln(
          '<span class="tag warn">changed '
          '${_e((ratio! * 100).toStringAsFixed(2))}%</span>',
        );
      }
      if (isNew) b.writeln('<span class="tag">no baseline</span>');
      if (baselineFile.isNotEmpty) {
        b.writeln('<span class="dim">approved baseline bundled</span>');
      }
      if (diff?['file'] != null) {
        b.writeln('<span class="dim">difference in inspect view</span>');
      }
      if (!error &&
          !changed &&
          !isNew &&
          baselineMode &&
          baselineFile.isNotEmpty) {
        b.writeln('<span class="tag ok">matches baseline</span>');
      }
      for (final x in errors) {
        b.writeln('<span class="msg bad">${_e(x)}</span>');
      }
      for (final x in warnings) {
        b.writeln('<span class="msg">${_e(x)}</span>');
      }
      final sources = <String>{};
      for (final item in (f['media'] as List? ?? const []).whereType<Map>()) {
        final count = item['markers'];
        final description = switch (item['how']) {
          'stand-in-map' when count is int =>
            'Offline map substitute ($count markers)',
          'stand-in-map' => 'Offline map substitute',
          'stand-in-image' => 'Local image substituted for a native view',
          'stand-in-custom' => 'Custom native-view substitute',
          'stand-in' => 'Native-view substitute',
          'placeholder-tile' => 'Generated map tile',
          'placeholder-avatar' => 'Generated avatar placeholder',
          'placeholder' => 'Generated image placeholder',
          'fixture' => 'Local image fixture',
          'cache' => 'Previously fetched image',
          'fetched' => 'Fetched image',
          'refused' => 'Request refused',
          _ => null,
        };
        if (description != null) sources.add(description);
      }
      if (sources.isNotEmpty) {
        b.writeln('<details><summary>Image and map sources</summary><ul>');
        for (final source in sources) {
          b.writeln('<li>${_e(source)}</li>');
        }
        b.writeln('</ul></details>');
      }
      final store =
          (f['store'] as List? ?? const []).cast<Map<String, Object?>>();
      for (final s in store) {
        b.writeln(
          '<a class="dim" href="${_e(s['file'])}">store: '
          '${_e(s['target'])} ${_e(s['locale'])} ${_e(s['pixels'])}</a>',
        );
      }
      for (final step in (f['steps'] as List? ?? const [])) {
        final record = step as Map;
        b.writeln(
          '<span class="msg">step ${_e(record['index'])}: '
          '${_e(jsonEncode(record['step']))} — ${_e(record['status'])}</span>',
        );
      }
      b.writeln('</figcaption></figure>');
    }
    b.writeln('</div></section>');
  }
  b
    ..writeln('</main>')
    ..writeln(_viewerShell)
    ..writeln(
      '<script type="application/json" id="inspect-data">${inspectRecordsJson(manifest).replaceAll('</', r'<\/')}</script>',
    )
    ..writeln('<script>$_js</script></body></html>');
  return b.toString();
}

const String _viewerShell = '''
<div id="viewer" class="viewer" hidden>
  <button type="button" class="viewer-backdrop" aria-label="Close inspect view" tabindex="-1"></button>
  <section class="viewer-panel" role="dialog" aria-modal="true" aria-labelledby="viewer-title">
    <header class="viewer-head">
      <h2 id="viewer-title">Inspect</h2>
      <div class="viewer-tools" role="toolbar" aria-label="Inspect controls">
        <button type="button" id="mode-current" class="mode on" aria-pressed="true">Current</button>
        <button type="button" id="mode-baseline" class="mode" aria-pressed="false" disabled>Baseline</button>
        <button type="button" id="mode-diff" class="mode" aria-pressed="false" disabled>Diff</button>
        <button type="button" id="mode-split" class="mode" aria-pressed="false" disabled>Split</button>
        <button type="button" id="mode-pair" class="mode" aria-pressed="false" disabled>Pair</button>
        <span class="tool-sep" aria-hidden="true"></span>
        <div id="device-switch" class="device-switch" role="group" aria-label="Device viewports for this screen"></div>
        <span class="tool-sep" aria-hidden="true"></span>
        <button type="button" id="zoom-out" aria-label="Zoom out">−</button>
        <button type="button" id="zoom-reset" aria-label="Reset zoom">100%</button>
        <button type="button" id="zoom-in" aria-label="Zoom in">+</button>
        <span class="tool-sep" aria-hidden="true"></span>
        <button type="button" id="viewer-prev" aria-label="Previous frame">←</button>
        <button type="button" id="viewer-next" aria-label="Next frame">→</button>
        <button type="button" id="viewer-close" aria-label="Close">Close</button>
      </div>
    </header>
    <div class="viewer-stage">
      <div id="viewer-canvas" class="viewer-canvas" data-zoom="1">
        <img id="img-current" class="layer on" alt="Current render">
        <img id="img-baseline" class="layer" alt="Approved baseline" hidden>
        <img id="img-diff" class="layer" alt="Pixel difference" hidden>
        <div id="split-wrap" class="split" hidden style="--split:50%">
          <div id="split-bar" class="split-bar">
            <span class="dim">Baseline</span>
            <input type="range" id="split-slider" min="0" max="100" value="50" aria-label="Before and after split slider">
            <span class="dim">Current</span>
            <span id="split-pct" class="dim">50%</span>
          </div>
          <div id="split-stage" class="split-stage">
            <img id="img-split-current" class="split-cur" alt="Current render">
            <img id="img-split-baseline" class="split-base" alt="Approved baseline">
            <div class="split-line" aria-hidden="true"></div>
          </div>
        </div>
        <div id="device-pair" class="device-pair" hidden>
          <figure><img id="img-pair-a" alt="First device render"><figcaption id="cap-pair-a"></figcaption></figure>
          <figure><img id="img-pair-b" alt="Second device render"><figcaption id="cap-pair-b"></figcaption></figure>
        </div>
      </div>
    </div>
    <p id="viewer-status" class="viewer-status" role="status"></p>
    <p class="viewer-help dim">Keys: Esc close · +/− zoom · 0 reset · 1 current · 2 baseline · 3 diff · 4 split · 5 pair · ←/→ move</p>
  </section>
</div>
''';

const String _css = '''
:root{--bg:#f4f3ef;--ink:#16181b;--dim:#646a72;--line:#d9d7d0;--card:#fff;--bad:#b3261e;--warn:#8a5300;--ok:#1b5e20;--ok-line:#81c784}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){--bg:#131416;--ink:#ecebe7;--dim:#9aa0a8;--line:#2b2d31;--card:#1c1d20;--bad:#ff8a80;--warn:#f0b35a;--ok:#81c995;--ok-line:#3b7a47}}
:root[data-theme="dark"]{--bg:#131416;--ink:#ecebe7;--dim:#9aa0a8;--line:#2b2d31;--card:#1c1d20;--bad:#ff8a80;--warn:#f0b35a;--ok:#81c995;--ok-line:#3b7a47}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.45 system-ui,-apple-system,"Segoe UI",Roboto,sans-serif}
header{padding:28px 24px 12px;max-width:1500px;margin:0 auto}h1{margin:0 0 6px;font-size:24px;letter-spacing:-.01em}
.meta{margin:2px 0;color:var(--dim)}code{font:13px ui-monospace,SFMono-Regular,Menlo,monospace}
.bar{display:flex;gap:16px;align-items:center;flex-wrap:wrap;margin-top:16px}
#q{flex:1 1 280px;max-width:460px;padding:9px 12px;border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--ink);font:inherit}
.theme-btn{padding:7px 11px;border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--ink);font:inherit;font-size:13px;cursor:pointer}
main{padding:0 24px 56px;max-width:1500px;margin:0 auto}section{margin-top:28px}
h2{font-size:15px;margin:0 0 10px;padding-bottom:6px;border-bottom:1px solid var(--line)}
.row{display:flex;gap:18px;overflow-x:auto;padding-bottom:8px;align-items:flex-start}
figure{margin:0;flex:0 0 220px}figure img,.none{display:block;width:220px;border-radius:10px;border:1px solid var(--line);background:var(--card)}
.none{height:160px;display:grid;place-items:center;color:var(--dim)}
figure.fr img{border:0;background:none;border-radius:0}
figure.err img,figure.err .none{border:3px solid var(--bad)}figure.chg img{border:3px solid var(--warn)}
figcaption{display:flex;flex-direction:column;gap:2px;margin-top:8px}.dim{color:var(--dim);font-size:12px}
.tag{align-self:flex-start;font-size:12px;font-weight:600;padding:1px 7px;border-radius:5px;border:1px solid var(--line)}
.tag.ok{color:var(--ok);border-color:var(--ok-line)}
.bad{color:var(--bad)}.warn{color:var(--warn)}.msg{font-size:12px;overflow-wrap:anywhere}
.inspect-open{display:block;width:220px;padding:0;border:0;background:none;cursor:pointer;border-radius:10px}
.inspect-open:focus-visible{outline:2px solid #1a73e8;outline-offset:2px}
.viewer{position:fixed;inset:0;z-index:20;display:grid;place-items:center}
.viewer[hidden]{display:none!important}
.viewer-backdrop{position:absolute;inset:0;border:0;background:#0008;cursor:pointer}
.viewer-panel{position:relative;z-index:1;width:min(96vw,1200px);max-height:96vh;display:flex;flex-direction:column;background:var(--card);border:1px solid var(--line);border-radius:12px;box-shadow:0 12px 40px #0003;padding:12px 14px 10px}
.viewer-head{display:flex;flex-wrap:wrap;gap:10px;align-items:center;justify-content:space-between}
.viewer-tools{display:flex;flex-wrap:wrap;gap:6px;align-items:center}
.viewer-tools .mode,.viewer-tools button{padding:6px 10px;border:1px solid var(--line);border-radius:8px;background:var(--bg);color:var(--ink);font:inherit;cursor:pointer}
.viewer-tools .mode.on{font-weight:700;border-color:var(--ink)}
.viewer-tools .mode:disabled,.viewer-tools button:disabled{opacity:.45;cursor:not-allowed}
.tool-sep{width:1px;height:22px;background:var(--line)}
.viewer-stage{flex:1 1 auto;min-height:200px;overflow:auto;margin:10px 0;border:1px solid var(--line);border-radius:8px;background:var(--bg);display:grid;place-items:center;padding:12px}
.viewer-canvas{transform-origin:center center;transition:transform .12s ease}
.viewer-canvas img.layer{max-width:100%;height:auto;display:none;border-radius:6px}
.viewer-canvas img.layer.on{display:block}
.split{display:flex;flex-direction:column;gap:8px;width:100%;align-items:center}
.split-bar{display:flex;align-items:center;gap:10px;width:min(100%,460px);font-size:12px}
.split-bar input[type="range"]{flex:1 1 auto;accent-color:var(--ink);cursor:ew-resize}
.split-stage{position:relative;display:inline-grid;max-width:100%;touch-action:none;cursor:ew-resize;user-select:none;border-radius:6px;overflow:hidden;border:1px solid var(--line)}
.split-stage img{grid-area:1/1;display:block;max-width:100%;height:auto;pointer-events:none}
.split-base{clip-path:inset(0 calc(100% - var(--split,50%)) 0 0)}
.split-line{position:absolute;top:0;bottom:0;left:var(--split,50%);width:2px;background:var(--warn);box-shadow:0 0 0 1px #0006;pointer-events:none;transform:translateX(-1px)}
.split-line::after{content:"↔";position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);background:var(--card);color:var(--ink);border:1px solid var(--line);border-radius:999px;width:24px;height:24px;display:grid;place-items:center;font-size:12px;font-weight:700}
.split-stage.side-by-side{display:grid;grid-template-columns:1fr 1fr;gap:12px;border:0;cursor:default;touch-action:auto}
.split-stage.side-by-side img{grid-area:auto;border-radius:6px;border:1px solid var(--line)}
.split-stage.side-by-side .split-base{clip-path:none}
.split-stage.side-by-side .split-line{display:none}
.device-switch{display:flex;flex-wrap:wrap;gap:4px;max-width:280px}
.device-switch button{padding:5px 8px;border:1px solid var(--line);border-radius:8px;background:var(--card);color:var(--ink);font:inherit;cursor:pointer}
.device-switch button[aria-pressed="true"]{font-weight:700;border-color:var(--ink)}
.device-pair{display:grid;grid-template-columns:1fr 1fr;gap:12px;width:100%}
.device-pair figure{margin:0}
.device-pair img{max-width:100%;height:auto;border-radius:6px;border:1px solid var(--line)}
.device-pair figcaption{font-size:12px;color:var(--dim);margin-top:6px}
.viewer-status{margin:0;font-size:13px}
.viewer-help{margin:4px 0 0;font-size:12px}
@media(max-width:720px){.split-stage.side-by-side{grid-template-columns:1fr}.viewer-panel{width:100vw;max-height:100vh;border-radius:0}.viewer-help{font-size:11px}}
[hidden]{display:none!important}
''';

const String _js = r'''
const q=document.getElementById('q'),only=document.getElementById('only');
function applyFilter(){const t=q.value.trim().toLowerCase().split(/\s+/).filter(Boolean);
document.querySelectorAll('main>section').forEach(s=>{let any=false;
s.querySelectorAll('figure').forEach(f=>{const k=f.dataset.k;
const ok=t.every(w=>k.includes(w))&&(!only.checked||f.dataset.flag==='1');f.hidden=!ok;any=any||ok});s.hidden=!any})}
q.addEventListener('input',applyFilter);only.addEventListener('change',applyFilter);
const DATA=JSON.parse(document.getElementById('inspect-data').textContent);
const byId=new Map(DATA.map((r,i)=>[r.id,[r,i]]));
const viewer=document.getElementById('viewer');
const titleEl=document.getElementById('viewer-title');
const statusEl=document.getElementById('viewer-status');
const canvas=document.getElementById('viewer-canvas');
const layers={current:document.getElementById('img-current'),baseline:document.getElementById('img-baseline'),diff:document.getElementById('img-diff')};
const splitWrap=document.getElementById('split-wrap');
const splitBar=document.getElementById('split-bar'),splitSlider=document.getElementById('split-slider'),splitPct=document.getElementById('split-pct'),splitStage=document.getElementById('split-stage');
const splitImgs={current:document.getElementById('img-split-current'),baseline:document.getElementById('img-split-baseline')};
const themeBtn=document.getElementById('theme-toggle');
const modes={current:document.getElementById('mode-current'),baseline:document.getElementById('mode-baseline'),diff:document.getElementById('mode-diff'),split:document.getElementById('mode-split'),pair:document.getElementById('mode-pair')};
const deviceSwitch=document.getElementById('device-switch');
const devicePair=document.getElementById('device-pair');
const pairImgs={a:document.getElementById('img-pair-a'),b:document.getElementById('img-pair-b')};
const pairCaps={a:document.getElementById('cap-pair-a'),b:document.getElementById('cap-pair-b')};
let index=0,mode='current',zoom=1,lastFocus=null,themeMode='auto',splitDrag=false;
const THEME_ORDER=['auto','dark','light'];
function applyTheme(t){themeMode=THEME_ORDER.includes(t)?t:'auto';
if(themeMode==='auto')document.documentElement.removeAttribute('data-theme');else document.documentElement.setAttribute('data-theme',themeMode);
themeBtn.textContent='Theme: '+themeMode[0].toUpperCase()+themeMode.slice(1);themeBtn.setAttribute('aria-pressed',themeMode!=='auto'?'true':'false')}
themeBtn.addEventListener('click',()=>applyTheme(THEME_ORDER[(THEME_ORDER.indexOf(themeMode)+1)%THEME_ORDER.length]));
function setSplit(v){const n=Math.max(0,Math.min(100,Math.round(Number(v)||0)));splitWrap.style.setProperty('--split',n+'%');splitSlider.value=String(n);splitPct.textContent=n+'%'}
splitSlider.addEventListener('input',()=>setSplit(splitSlider.value));
function splitFromX(cx){const box=splitStage.getBoundingClientRect();if(box.width>0)setSplit(((cx-box.left)/box.width)*100)}
splitStage.addEventListener('pointerdown',e=>{if(splitStage.classList.contains('side-by-side'))return;splitDrag=true;if(splitStage.setPointerCapture)try{splitStage.setPointerCapture(e.pointerId)}catch(_){}splitFromX(e.clientX)});
splitStage.addEventListener('pointermove',e=>{if(splitDrag)splitFromX(e.clientX)});
splitStage.addEventListener('pointerup',()=>{splitDrag=false});
splitStage.addEventListener('pointercancel',()=>{splitDrag=false});
function label(r){return [r.screen,r.state,r.theme,r.device,r.locale,r.text_scale!==1?'text x'+r.text_scale:''].filter(Boolean).join(' · ')}
function viewportText(r){const p=[];if(r.logical_viewport)p.push('logical '+r.logical_viewport+' @'+r.pixel_ratio+'x');if(r.pixels)p.push('framebuffer '+r.pixels);return p.join(' · ')}
function setZoom(z){zoom=Math.min(4,Math.max(.25,z));canvas.style.transform='scale('+zoom+')';canvas.dataset.zoom=String(zoom);document.getElementById('zoom-reset').textContent=Math.round(zoom*100)+'%'}
function fillDevices(r){deviceSwitch.textContent='';const devs=r.devices||[];modes.pair.disabled=devs.length<2;
for(const d of devs){const b=document.createElement('button');b.type='button';const on=d.id===r.id;b.setAttribute('aria-pressed',on?'true':'false');
b.textContent=d.device;b.title=[d.logical_viewport?'logical '+d.logical_viewport:'',d.pixels?'framebuffer '+d.pixels:''].filter(Boolean).join(' · ');
if(!on)b.addEventListener('click',()=>openId(d.id));else b.disabled=true;deviceSwitch.appendChild(b)}}
function setMode(m){mode=m;Object.entries(modes).forEach(([k,btn])=>{const on=k===m;btn.classList.toggle('on',on);btn.setAttribute('aria-pressed',on?'true':'false')});
Object.values(layers).forEach(img=>{img.classList.remove('on');img.hidden=true});splitWrap.hidden=true;devicePair.hidden=true;
if(m==='split'){const r=DATA[index];const sbs=Boolean(r&&r.dimension_mismatch);splitBar.hidden=sbs;splitStage.classList.toggle('side-by-side',sbs);splitWrap.hidden=false;return}
if(m==='pair'){const devs=(DATA[index].devices||[]).slice(0,2);devicePair.hidden=false;
if(devs[0]){pairImgs.a.src=devs[0].current||'';pairCaps.a.textContent=devs[0].device+' · '+(devs[0].pixels||'?')}
if(devs[1]){pairImgs.b.src=devs[1].current||'';pairCaps.b.textContent=devs[1].device+' · '+(devs[1].pixels||'?')}
return}
const img=layers[m];if(img){img.hidden=false;img.classList.add('on')}}
function statusText(r){const parts=[label(r)];const vp=viewportText(r);if(vp)parts.push(vp);
if(r.baseline_status==='missing')parts.push('approved baseline missing');
else if(r.dimension_mismatch)parts.push('baseline viewport mismatch — not a golden match');
else if(r.baseline_status==='identical')parts.push('matches approved baseline');
else if(r.baseline_status==='changed'){const pct=typeof r.diff_ratio==='number'&&Number.isFinite(r.diff_ratio)?(r.diff_ratio*100).toFixed(2)+'%':'?';
let msg='changed '+pct+' vs baseline';if(r.diff_bbox)msg+=' (bbox '+r.diff_bbox.w+'x'+r.diff_bbox.h+' at '+r.diff_bbox.x+','+r.diff_bbox.y+')';parts.push(msg)}
else if(r.baseline_status==='none')parts.push('no baseline comparison');
if(r.has_errors)parts.push('render error');return parts.join(' · ')}
function showAt(i){if(!DATA.length)return;index=(i+DATA.length)%DATA.length;const r=DATA[index];
titleEl.textContent='Inspect: '+label(r);statusEl.textContent=statusText(r);fillDevices(r);
const cur=r.current||'';layers.current.src=cur;splitImgs.current.src=cur;
const base=r.baseline||'';layers.baseline.src=base;splitImgs.baseline.src=base;
const diff=r.diff||'';layers.diff.src=diff;
modes.baseline.disabled=!base;modes.diff.disabled=!diff;modes.split.disabled=!base;
const pairOk=(r.devices||[]).length>1;
setMode(mode==='baseline'&&!base?'current':mode==='diff'&&!diff?'current':mode==='split'&&!base?'current':mode==='pair'&&!pairOk?'current':mode);
viewer.hidden=false;document.getElementById('viewer-close').focus()}
function closeViewer(){viewer.hidden=true;if(lastFocus&&lastFocus.isConnected)lastFocus.focus()}
function openId(id){const hit=byId.get(id);if(!hit)return;if(viewer.hidden)lastFocus=document.activeElement;showAt(hit[1])}
document.querySelectorAll('.inspect-open').forEach(btn=>btn.addEventListener('click',e=>{e.preventDefault();openId(btn.dataset.frame)}));
document.getElementById('viewer-close').addEventListener('click',closeViewer);
document.querySelector('.viewer-backdrop').addEventListener('click',closeViewer);
document.getElementById('zoom-in').addEventListener('click',()=>setZoom(zoom*1.25));
document.getElementById('zoom-out').addEventListener('click',()=>setZoom(zoom/1.25));
document.getElementById('zoom-reset').addEventListener('click',()=>setZoom(1));
document.getElementById('viewer-prev').addEventListener('click',()=>showAt(index-1));
document.getElementById('viewer-next').addEventListener('click',()=>showAt(index+1));
Object.entries(modes).forEach(([k,btn])=>btn.addEventListener('click',()=>{if(!btn.disabled)setMode(k)}));
document.addEventListener('keydown',e=>{if(viewer.hidden)return;
if(e.key==='Escape'){e.preventDefault();closeViewer();return}
if(e.key==='+'||e.key==='='){e.preventDefault();setZoom(zoom*1.25)}
if(e.key==='-'||e.key==='_'){e.preventDefault();setZoom(zoom/1.25)}
if(e.key==='0'){e.preventDefault();setZoom(1)}
if(e.key==='ArrowLeft'){e.preventDefault();showAt(index-1)}
if(e.key==='ArrowRight'){e.preventDefault();showAt(index+1)}
if(e.key==='1')setMode('current');
if(e.key==='2'&&!modes.baseline.disabled)setMode('baseline');
if(e.key==='3'&&!modes.diff.disabled)setMode('diff');
if(e.key==='4'&&!modes.split.disabled)setMode('split');
if(e.key==='5'&&!modes.pair.disabled)setMode('pair')});
''';
