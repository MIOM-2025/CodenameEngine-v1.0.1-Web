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
  window.__CNE_FS_url = function (path) {
    if (!path) return null;
    var k = String(path).replace(/^\.\//, '');
    var m = window.__CNE_FS_MAP;
    return m[k] || m[decodeURIComponent(k)] || null;
  };

  window.__CNE_FS_prepareAll = function (onProgress) {
    var label = document.querySelector('#cne-gate div');
    function setText(t) { if (label) label.textContent = t; }
    function fmtBytes(b) {
      if (b >= 1048576) return (b / 1048576).toFixed(1) + ' MB';
      if (b >= 1024) return (b / 1024).toFixed(0) + ' KB';
      return b + ' B';
    }
    function fmtTime(sec) {
      sec = Math.max(0, Math.round(sec));
      return Math.floor(sec / 60) + ':' + ('0' + (sec % 60)).slice(-2);
    }

    // one request for the whole pack, with download progress, speed and eta
    function loadZip() {
      return fetch('./assets.zip').then(function (r) {
        if (!r.ok) throw 0;
        var total = parseInt(r.headers.get('content-length') || '0', 10);
        var reader = r.body.getReader();
        var received = 0, start = Date.now(), chunks = [];

        function pump() {
          return reader.read().then(function (res) {
            if (res.done) return;
            chunks.push(res.value);
            received += res.value.length;
            var elapsed = (Date.now() - start) / 1000;
            var speed = elapsed > 0 ? received / elapsed : 0;
            var eta = speed > 0 && total > 0 ? (total - received) / speed : 0;
            setText('正在下载 ' + fmtBytes(received) + ' / ' + fmtBytes(total) +
                    '   ' + (speed / 1048576).toFixed(1) + ' MB/s' +
                    '   剩余 ' + fmtTime(eta));
            if (onProgress) onProgress(received, total, speed, eta);
            return pump();
          });
        }

        return pump().then(function () {
          var buf = new Uint8Array(received), off = 0;
          for (var i = 0; i < chunks.length; i++) { buf.set(chunks[i], off); off += chunks[i].length; }
          return buf;
        });
      });
    }

    function unpack(buf) {
      setText('正在解压 ' + fmtBytes(buf.length) + ' …');
      var files = fflate.unzipSync(buf);
      var names = Object.keys(files);
      for (var i = 0; i < names.length; i++) {
        var n = names[i];
        if (n.charAt(n.length - 1) === '/') continue;
        window.__CNE_FS_MAP[n] = URL.createObjectURL(new Blob([files[n]]));
      }
      setText('完成');
    }

    return loadZip().then(unpack).catch(function () {
      // no zip (old build): fall back to fetching the files one by one
      var list = window.__CNE_ASSETS || [];
      var paths = [], seen = {};
      for (var i = 0; i < list.length; i++) {
        var id = list[i] && list[i].id;
        if (!id) continue;
        var p = decodeURIComponent(id);
        if (!seen[p]) { seen[p] = 1; paths.push(p); }
      }
      var total = paths.length, done = 0, idx = 0, failed = 0;
      function next() {
        if (idx >= total) return Promise.resolve();
        var p = paths[idx++];
        if (window.__CNE_FS_MAP[p]) { done++; return next(); }
        return fetch('./' + p).then(function (r) {
          if (!r.ok) throw 0;
          return r.blob();
        }).then(function (b) {
          window.__CNE_FS_MAP[p] = URL.createObjectURL(b);
        }).catch(function () {
          failed++;
        }).then(function () {
          done++;
          if (onProgress) onProgress(done, total, 0, 0);
          return next();
        });
      }
      var ws = [];
      for (var w = 0; w < 6; w++) ws.push(next());
      return Promise.all(ws);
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
    // the loader writes its own text (download / speed / eta / unpack)
    window.__CNE_FS_prepareAll(function () {}).then(finish, finish);
  };

  document.addEventListener('pointerdown', window.__cneStart, true);
  document.addEventListener('keydown', window.__cneStart, true);
})();
</script>
<div id="cne-gate" style="position:fixed;inset:0;z-index:2147483640;display:flex;align-items:center;justify-content:center;background:#0d0d12;color:#e8e8f0;font:600 20px system-ui,sans-serif;cursor:pointer;user-select:none;text-align:center"><div>点击开始<br><span style="font:400 13px system-ui,sans-serif;opacity:.65">tap to start</span></div></div>"""

# the asset table is unreadable at runtime on the inlined web build, so the build
# also writes the flat list of ids next to the engine and the page loads it first
if 'asset-ids.js' not in html:
    tag = '<script type="text/javascript" src="./fflate.js"></script>' + NEWLINE + '<script type="text/javascript" src="./asset-ids.js"></script>'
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
