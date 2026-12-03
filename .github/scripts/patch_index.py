#!/usr/bin/env python3
"""Add the on-screen pad and a cache-busting stamp to the built index.html."""
import os
import re

PAD = '.github/scripts/touch-controls.html'
TARGET = os.environ.get('CNE_INDEX', 'export/release/html5/bin/index.html')
NEWLINE = chr(10)

pad = open(PAD, encoding='utf-8').read()
html = open(TARGET, encoding='utf-8').read()

if 'cne-pad' in html:
    start = html.index('<div id="cne-pad">')
    end = html.index('</script>', start) + len('</script>')
    html = html[:start] + pad + html[end:]
elif '</body>' in html:
    html = html.replace('</body>', pad + NEWLINE + '</body>', 1)
else:
    html = html + NEWLINE + pad

GATE = """<script>
(function () {
  if (window.__cneGateInstalled) return;
  window.__cneGateInstalled = true;

  // every asset is pulled into an in-memory disk once; the engine then loads
  // from these blob urls (or the warmed browser cache) instead of the network
  window.__CNE_FS_MAP = window.__CNE_FS_MAP || {};
  window.__CNE_FS_TEXT = window.__CNE_FS_TEXT || {};
  window.__CNE_FS_IMAGES = window.__CNE_FS_IMAGES || {};
  window.__CNE_FS_url = function (path) {
    if (!path) return null;
    var k = String(path).replace(/^\.\//, '');
    var m = window.__CNE_FS_MAP;
    var hit = m[k] || m[decodeURIComponent(k)];
    // the disk keeps the manifest prefix while callers hand over plain paths
    if (!hit && k.indexOf('assets/') !== 0) hit = m['assets/' + k];
    if (!hit && k.indexOf('assets/') !== 0) hit = m['assets/' + decodeURIComponent(k)];
    return hit || null;
  };

  window.__CNE_FS_prepareAll = function (onProgress) {
    var list = window.__CNE_ASSETS || [];
    var paths = [], seen = {};
    for (var i = 0; i < list.length; i++) {
      var id = list[i] && list[i].id;
      if (!id) continue;
      var p = decodeURIComponent(id);
      if (!/\.(png|jpe?g|gif|webp|ttf|otf|woff2?|txt|json|xml|hx|frag|vert)$/i.test(p)) continue;
      if (!seen[p]) { seen[p] = 1; paths.push(p); }
    }
    var total = paths.length, done = 0, idx = 0, failed = 0;
    var store = Promise.resolve(null);

    // plain fetch into memory blobs: a cache.match per file made the first boot
    // crawl through 990 disk lookups, which is exactly what felt like a freeze
    function loadOne(url) {
      return fetch(url).then(function (r) {
        if (!r.ok) throw 0;
        return r.blob();
      });
    }

    return store.then(function (cache) {
      function next() {
        if (idx >= total) return Promise.resolve();
        var p = paths[idx++], url = './' + p;
        if (window.__CNE_FS_MAP[p]) { done++; if (onProgress) onProgress(done, total, failed); return next(); }
        return loadOne(url).then(function (b) {
          window.__CNE_FS_MAP[p] = URL.createObjectURL(b);
          // text can be read once now and handed out synchronously later
          if (/\.(txt|json|xml|hx)$/i.test(p)) {
            return b.text().then(function (t) { window.__CNE_FS_TEXT[p] = t; });
          }
        }).catch(function () {
          failed++;
          window.__CNE_FAILED = window.__CNE_FAILED || [];
          if (window.__CNE_FAILED.length < 20) window.__CNE_FAILED.push(p);
          if (window.console) console.warn('[cne] failed', p);
        }).then(function () {
          done++;
          if (onProgress) onProgress(done, total, failed);
          return next();
        });
      }
      var ws = [];
      for (var w = 0; w < 6; w++) ws.push(next());
      return Promise.all(ws).then(function () { return failed; });
    });
  };

  window.__cneStart = function () {
    if (window.__cneStarted) return;
    window.__cneStarted = true;
    var gate = document.getElement byId('cne-gate');
    var logEl = document.getElementById('cne-log');
    var statusEl = document.getElementById('cne-status');
    function log(msg) { var t = new Date().toLocaleTimeString(); var line = '[' + t + '] ' + msg; if (logEl) { logEl.textContent += '
' + line; logEl.scrollTop = logEl.scrollHeight; } if (window.console) console.log('[cne] ' + msg); }
    function status(msg) { if (window.console) console.log('[cne] ' + msg); if (statusEl) statusEl.textContent = msg; }
    function finish() {
      log('finish() called');
      if (gate && gate.parentNode) { log('removing gate'); gate.parentNode.removeChild(gate); }
      if (window.__cneEmbed) { log('calling __cneEmbed'); window.__cneEmbed(); } else { log('__cneEmbed not defined'); }
    }
    log('__cneStart entered');
    if (!gate) { log('gate not found'); finish(); return; }
    if (!window.__CNE_FS_prepareAll) { log('__CNE_FS_prepareAll not defined'); finish(); return; }
    status('正在准备资源...');
    window.__CNE_FS_prepareAll(function (done, total, failed) {
      var msg = '正在载入资源 ' + done + ' / ' + total + (failed ? ' 失败 ' + failed : '');
      status(msg);
      log('progress: ' + msg);
    }).then(
      function() { log('prepareAll resolved, calling finish'); finish(); },
      function(err) { log('prepareAll rejected: ' + err); finish(); }
    );
  };

  document.addEventListener('pointerdown', window.__cneStart, true);
  document.addEventListener('keydown', window.__cneStart, true);
})();
</script>
<div id="cne-gate" style="position:fixed;inset:0;z-index:2147483640;display:flex;align-items:center;justify-content:center;background:#0d0d12;color:#e8e8f0;font:600 20px system-ui,sans-serif;cursor:pointer;user-select:none;text-align:center"><div>点击开始<br><span style="font:400 13px system-ui,sans-serif;opacity:.65">tap to start</span><div id="cne-status" style="margin-top:8px;font:400 12px system-ui,sans-serif;opacity:.8"></div><div id="cne-log" style="margin-top:8px;font:400 11px monospace;opacity:.7;max-height:120px;overflow:auto;text-align:left"></div></div></div>"""

# the asset table is unreadable at runtime on the inlined web build, so the build
# also writes the flat list of ids next to the engine and the page loads it first
if 'asset-ids.js' not in html:
    tag = '<script type="text/javascript" src="./asset-ids.js"></script>'
    engine = re.search(r'<script[^>]*src="[^"]*CodenameEngine\.js', html)
    if engine:
        html = html[:engine.start()] + tag + NEWLINE + html[engine.start():]
    elif '</head>' in html:
        html = html.replace('</head>', tag + NEWLINE + '</head>', 1)

# browsers only allow audio after a gesture; the engine starts from the first tap
# the wrapper stays inside the original script tag, and the gate markup is added
# at the end of the body so no script tag is ever nested inside another one
if 'cne-gate' not in html:
    html = re.sub(r'lime\.embed\s*\(([^;]*?)\);',
                  lambda m: ('window.__cneEmbed = function () { '
                            'function show(t) { var el = document.getElementById("cne-status"); if (el) el.textContent = t; } '
                            'show("lime.embed 开始"); '
                            'try { lime.embed(' + m.group(1) + '); show("lime.embed 已返回"); '
                            '} catch (e) { show("lime.embed 失败: " + (e && e.message ? e.message : e)); } };'),
                  html, count=1)

    if '</body>' in html:
        html = html.replace('</body>', GATE + NEWLINE + '</body>', 1)
    else:
        html = html + NEWLINE + GATE

rev = os.environ.get('GITHUB_SHA', '')[:7]
if rev:
    html = re.sub(r'(src="[^"]*\.js)(\?[^"]*)?(")',
                  lambda m: m.group(1) + '?v=' + rev + m.group(3), html)

open(TARGET, 'w', encoding='utf-8').write(html)
print('index.html patched, rev=%s, pad=%s' % (rev, 'cne-pad' in html))
