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
  window.__CNE_FS_IMAGES = window.__CNE_FS_IMAGES || {};
  window.__CNE_FS_url = function (path) {
    if (!path) return null;
    var k = String(path).replace(/^\.\//, '');
    var m = window.__CNE_FS_MAP;
    return m[k] || m[decodeURIComponent(k)] || null;
  };

  window.__CNE_FS_prepareAll = function (onProgress) {
    var list = window.__CNE_ASSETS || [];
    var paths = [], seen = {};
    for (var i = 0; i < list.length; i++) {
      var id = list[i] && list[i].id;
      if (!id) continue;
      var p = decodeURIComponent(id);
      if (!seen[p]) { seen[p] = 1; paths.push(p); }
    }
    var total = paths.length, done = 0, idx = 0, failed = 0;
    var hasCache = typeof caches !== 'undefined';
    var store = hasCache ? caches.open('cne-v1') : Promise.resolve(null);

    // read from the browser's disk cache first and only download what is missing,
    // so the server is hit once and later boots build the memory disk locally
    function loadOne(url, cache) {
      if (cache) {
        return cache.match(url).then(function (hit) {
          if (hit) return hit.blob();
          return fetch(url).then(function (r) {
            if (!r.ok) throw 0;
            cache.put(url, r.clone());
            return r.blob();
          });
        });
      }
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
        return loadOne(url, cache).then(function (b) {
          var blobUrl = URL.createObjectURL(b);
          window.__CNE_FS_MAP[p] = blobUrl;
          // decode pictures now: the engine's lookups are synchronous and cannot
          // wait for an async decode later
          if (/\.(png|jpe?g)$/i.test(p)) {
            var im = new Image();
            im.src = blobUrl;
            var dec = im.decode ? im.decode() : new Promise(function (res) { im.onload = res; im.onerror = res; });
            return dec.then(function () { window.__CNE_FS_IMAGES[p] = im; }, function () {});
          }
        }).catch(function () {
          failed++;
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
    var gate = document.getElementById('cne-gate');
    function finish() {
      if (gate && gate.parentNode) gate.parentNode.removeChild(gate);
      if (window.__cneEmbed) window.__cneEmbed();
    }
    if (!gate || !window.__CNE_FS_prepareAll) { finish(); return; }
    var label = gate.querySelector('div');
    if (label) label.textContent = '正在载入资源 0 / 0';
    window.__CNE_FS_prepareAll(function (done, total, failed) {
      if (label) label.textContent = '正在载入资源 ' + done + ' / ' + total + (failed ? '  失败 ' + failed : '');
    }).then(finish, finish);
  };

  document.addEventListener('pointerdown', window.__cneStart, true);
  document.addEventListener('keydown', window.__cneStart, true);
})();
</script>
<div id="cne-gate" style="position:fixed;inset:0;z-index:2147483640;display:flex;align-items:center;justify-content:center;background:#0d0d12;color:#e8e8f0;font:600 20px system-ui,sans-serif;cursor:pointer;user-select:none;text-align:center"><div>点击开始<br><span style="font:400 13px system-ui,sans-serif;opacity:.65">tap to start</span></div></div>"""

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
                  lambda m: 'window.__cneEmbed = function () { lime.embed(' + m.group(1) + '); };',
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
