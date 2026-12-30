import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Adresse de la recherche : « {q} » est remplacé par les mots tapés.
/// OmniSave (videodownloader.site) : https://videodownloader.site/?q={q}
String searchUrlFor(Map site, String q) =>
    '${site['url']}'.replaceAll('{q}', Uri.encodeQueryComponent(q));

/// Habillage du site : éléments masqués et couleurs de Flixbay.
/// Sans « {q} » dans l'adresse, les mots sont écrits dans le champ de recherche du site.
List<UserScript> siteScripts(Map site, String q) {
  final hide = '${site['hide'] ?? ''}'.trim();
  final css = [
    for (final s in hide.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty))
      '$s{display:none!important}',
    'html,body{background:#0b0b0d!important;color:#fff!important}',
    '${site['css'] ?? ''}',
  ].join('\n');
  return [
    UserScript(
      injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
      source: '''
(function () {
  function add() {
    if (!document.documentElement) return setTimeout(add, 20);
    var s = document.createElement('style');
    s.textContent = ${jsonEncode(css)};
    document.documentElement.appendChild(s);
  }
  add();
})();''',
    ),
    if (!'${site['url']}'.contains('{q}'))
      UserScript(
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        source: '''
(function () {
  if (sessionStorage.getItem('fb_q') === ${jsonEncode(q)}) return;
  var i = document.querySelector('input[type=search],input[name=q],input[name=s],input[name=search],input[name=query],input[name=keyword],input[type=text]');
  if (!i) return;
  sessionStorage.setItem('fb_q', ${jsonEncode(q)});
  var set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
  set.call(i, ${jsonEncode(q)});
  i.dispatchEvent(new Event('input', {bubbles: true}));
  var btn = Array.prototype.find.call(document.querySelectorAll('button'), function (b) {
    return /^(search|rechercher)\$/i.test((b.textContent || '').trim());
  });
  if (btn) btn.click();
  else if (i.form) { i.form.requestSubmit ? i.form.requestSubmit() : i.form.submit(); }
  else i.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', keyCode: 13, bubbles: true}));
})();''',
      ),
  ];
}

/// Pilotage OmniSave / videodownloader.site + repli générique.
/// Flux : résultats (boutons Download) → modal → épisodes 1..N → qualité → URL MP4.
List<UserScript> controlScripts() => [
      UserScript(
        injectionTime: UserScriptInjectionTime.AT_DOCUMENT_END,
        source: r'''
(function () {
  if (window.__fbControl) return;
  window.__fbControl = true;

  function abs(u) {
    try { return new URL(u, location.href).href; } catch (e) { return u || ''; }
  }
  function txt(el) {
    return (el && (el.getAttribute('title') || el.getAttribute('aria-label') || el.innerText || el.textContent || '') || '')
      .replace(/\s+/g, ' ').trim();
  }
  function isOmni() {
    return /(videodownloader\.site|omnisave)/i.test(location.hostname + location.href);
  }

  /** Cartes résultat OmniSave : chaque bouton « Download » dans la grille. */
  window.fbExtractResults = function () {
    var out = [], seen = {};
    var dlBtns = Array.prototype.filter.call(document.querySelectorAll('button'), function (b) {
      return /^\s*Download\s*$/i.test(b.textContent || '');
    });
    if (dlBtns.length) {
      for (var i = 0; i < dlBtns.length; i++) {
        var btn = dlBtns[i];
        var card = btn.parentElement;
        for (var up = 0; up < 8 && card; up++) {
          var dls = Array.prototype.filter.call(card.querySelectorAll('button'), function (b) {
            return /^\s*Download\s*$/i.test(b.textContent || '');
          });
          var t = (card.innerText || '').trim();
          if (dls.length === 1 && t.length > 8 && t.length < 500) break;
          card = card.parentElement;
        }
        if (!card) continue;
        var lines = (card.innerText || '').split('\n').map(function (s) { return s.trim(); }).filter(Boolean);
        var skip = /^(movie|tv series|tv|anime|download|comedy|drama|action|fantasy|romance|horror|thriller|animation|adventure|crime|erotic|hot|\d+\.\d+)$/i;
        var title = '';
        for (var li = 0; li < lines.length; li++) {
          if (!skip.test(lines[li]) && !/^\d{4}-\d{2}-\d{2}$/.test(lines[li]) && lines[li].length > 1) {
            title = lines[li];
            break;
          }
        }
        if (!title || seen[title.toLowerCase()]) continue;
        seen[title.toLowerCase()] = true;
        var img = card.querySelector('img');
        var poster = img ? abs(img.currentSrc || img.src || '') : null;
        if (!poster) {
          var parent = card.parentElement;
          if (parent) {
            img = parent.querySelector('img');
            if (img) poster = abs(img.currentSrc || img.src || '');
          }
        }
        out.push({ i: out.length, title: title, poster: poster, href: null, _kind: 'omni-dl' });
      }
      if (out.length) return out;
    }
    // Repli générique
    var nodes = document.querySelectorAll('a[href]');
    for (var j = 0; j < nodes.length; j++) {
      var a = nodes[j];
      var href = abs(a.href);
      if (!href || href.indexOf('http') !== 0) continue;
      var title2 = txt(a);
      if (title2.length < 3 || title2.length > 160) continue;
      if (seen[title2.toLowerCase()]) continue;
      seen[title2.toLowerCase()] = true;
      var im = a.querySelector('img');
      out.push({ i: out.length, title: title2, poster: im ? abs(im.src) : null, href: href });
      if (out.length >= 40) break;
    }
    return out;
  };

  window.fbExtractEpisodes = function () {
    var out = [], seen = {};
    // OmniSave : boutons carrés h-12 avec numéro seul, dans le modal
    var btns = document.querySelectorAll('button');
    for (var i = 0; i < btns.length; i++) {
      var b = btns[i];
      var t = (b.textContent || '').trim();
      if (!/^\d{1,3}$/.test(t)) continue;
      var n = parseInt(t, 10);
      if (!n || n > 500 || seen[n]) continue;
      // Préférer ceux du modal / grille d'épisodes
      var cls = (b.className || '');
      if (cls.indexOf('h-12') !== -1 || cls.indexOf('w-12') !== -1 || b.closest('[class*="fixed"]')) {
        seen[n] = true;
        out.push({ n: n, label: t });
      }
    }
    if (!out.length) {
      var re = /(?:ep(?:isode)?|épisode|e)\s*[.\-:]?\s*(\d{1,3})\b|^(\d{1,3})$/i;
      for (var k = 0; k < btns.length; k++) {
        var el = btns[k];
        var tt = txt(el);
        if (!tt || tt.length > 40) continue;
        var m = tt.match(re);
        if (!m) continue;
        var num = parseInt(m[1] || m[2], 10);
        if (!num || seen[num]) continue;
        seen[num] = true;
        out.push({ n: num, label: tt });
      }
    }
    out.sort(function (a, b) { return a.n - b.n; });
    return out;
  };

  window.fbClickResult = function (idx) {
    var list = window.fbExtractResults();
    var item = list[idx];
    if (!item) return false;
    // OmniSave : recliquer le n-ième bouton Download
    var dlBtns = Array.prototype.filter.call(document.querySelectorAll('button'), function (b) {
      return /^\s*Download\s*$/i.test(b.textContent || '');
    });
    if (dlBtns[idx]) {
      dlBtns[idx].click();
      return true;
    }
    if (item.href) {
      location.href = item.href;
      return true;
    }
    return false;
  };

  window.fbClickEpisode = function (num) {
    num = parseInt(num, 10);
    if (!num) return false;
    var target = null;
    var btns = document.querySelectorAll('button');
    for (var i = 0; i < btns.length; i++) {
      var b = btns[i];
      var t = (b.textContent || '').trim();
      if (t === String(num) || t === String(num).padStart(2, '0')) {
        var cls = (b.className || '');
        if (cls.indexOf('h-12') !== -1 || cls.indexOf('w-12') !== -1 || b.closest('[class*="fixed"]')) {
          target = b;
          break;
        }
        if (!target) target = b;
      }
    }
    if (!target) return false;
    target.click();
    // Après l'épisode : choisir automatiquement la meilleure qualité (1080 > 720 > 480)
    setTimeout(function () {
      var order = ['1080P', '720P', '480P', '360P'];
      for (var q = 0; q < order.length; q++) {
        var label = order[q];
        var qb = Array.prototype.find.call(document.querySelectorAll('button'), function (b) {
          var tx = (b.textContent || '');
          return tx.indexOf(label) !== -1 && /MP4/i.test(tx);
        });
        if (qb) {
          qb.click();
          return;
        }
      }
    }, 900);
    return true;
  };

  window.fbFindMedia = function () {
    // Page devenue une URL MP4 directe
    if (/\.mp4(\?|$)/i.test(location.href)) return location.href;
    var v = document.querySelector('video');
    if (v) {
      var s = v.currentSrc || v.src;
      if (s && s.indexOf('http') === 0) return s;
      var src = v.querySelector('source');
      if (src && src.src) return abs(src.src);
    }
    return null;
  };

  function report() {
    try {
      if (window.flutter_inappwebview && window.flutter_inappwebview.callHandler) {
        window.flutter_inappwebview.callHandler('fbReport', {
          results: window.fbExtractResults(),
          episodes: window.fbExtractEpisodes(),
          media: window.fbFindMedia(),
          url: location.href,
          title: document.title || ''
        });
      }
    } catch (e) {}
  }
  report();
  var n = 0, id = setInterval(function () {
    report();
    if (++n > 30) clearInterval(id);
  }, 1000);
  document.addEventListener('click', function () { setTimeout(report, 600); }, true);
})();
''',
      ),
    ];
