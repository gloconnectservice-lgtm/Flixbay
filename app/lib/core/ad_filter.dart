import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Régies publicitaires, fenêtres surgissantes et sites de paris : jamais chargés, jamais ouverts.
/// La liste est facile à compléter : ajoutez simplement un nom de domaine.
const kAdHosts = <String>[
  'doubleclick.net', 'googlesyndication.com', 'googleadservices.com', 'adservice.google.com',
  'popads.net', 'popcash.net', 'propellerads.com', 'propellerclick.com', 'adsterra.com',
  'exoclick.com', 'exosrv.com', 'juicyads.com', 'clickadu.com', 'hilltopads.net', 'hilltopads.com',
  'trafficjunky.com', 'trafficjunky.net', 'onclickads.net', 'adcash.com', 'ad-maven.com', 'admaven.com',
  'richads.com', 'monetag.com', 'profitablecpmrate.com', 'profitablegatecpm.com', 'highperformanceformat.com',
  'a-ads.com', 'tsyndicate.com', 'mgid.com', 'taboola.com', 'outbrain.com', 'revcontent.com',
  'yllix.com', 'zeropark.com', 'popunder.net', 'clickaine.com', 'pushails.com', 'notix.io',
  'adskeeper.com', 'bidgear.com', 'trafficstars.com', 'adnxs.com', 'adsrvr.org', 'criteo.com',
  'pubmatic.com', 'rubiconproject.com', 'openx.net', 'smartadserver.com', 'adform.net', 'moatads.com',
  'cloudfront-ads.net', 'acint.net', 'bet365.com', '1xbet.com', '1xbet.org', 'melbet.com',
  'betwinner.com', 'linebet.com', 'mostbet.com', '22bet.com', 'parimatch.com', '1win.com',
  'betway.com', 'stake.com',
];

// Mots qui, dans un nom de domaine, trahissent un site de paris
const _betWords = <String>['1xbet', 'melbet', 'betwinner', 'linebet', 'mostbet', '22bet', 'parimatch', '1win'];

bool isAdHost(String host) {
  final h = host.toLowerCase();
  if (_betWords.any(h.contains)) return true;
  return kAdHosts.any((a) => h == a || h.endsWith('.$a'));
}

/// Domaine « racine » d'un site : www.exemple.com et cdn.exemple.com donnent exemple.com
String siteRoot(String host) {
  final p = host.toLowerCase().split('.');
  if (p.length <= 2) return host.toLowerCase();
  const second = {'co', 'com', 'org', 'net', 'gov', 'ac', 'edu'};
  if (p.last.length == 2 && second.contains(p[p.length - 2])) {
    return p.sublist(p.length - 3).join('.');
  }
  return p.sublist(p.length - 2).join('.');
}

/// Bloque au niveau du réseau toute requête vers une régie publicitaire.
List<ContentBlocker> adContentBlockers() => [
      ContentBlocker(
        // Seulement les adresses dont le nom de domaine est celui d'une régie (pas un simple mot dans le chemin)
        trigger: ContentBlockerTrigger(
          urlFilter: r'^https?://([^/:]+\.)?(' +
              kAdHosts.map(RegExp.escape).join('|') +
              r')([:/?#].*)?$',
        ),
        action: ContentBlockerAction(type: ContentBlockerActionType.BLOCK),
      ),
    ];

/// Script injecté dans chaque page : pas de nouvelle fenêtre, pas de demande de notifications,
/// et suppression des calques et fenêtres publicitaires qui recouvrent l'écran.
String adBlockScript() => _js.replaceFirst('__HOSTS__', jsonEncode(kAdHosts));

const _js = r'''
(function () {
  if (window.__fbAdGuard) return;
  window.__fbAdGuard = true;
  try { window.open = function () { return null; }; } catch (e) {}
  try { if (window.Notification) { Notification.requestPermission = function () { return Promise.resolve('denied'); }; } } catch (e) {}
  var HOSTS = __HOSTS__;
  var TEXT = /(install(ez)?\s+(our|notre|the)?\s*app|installez|activer les notifications|enable notifications|allow notifications|autoriser les notifications|you (have )?won|vous avez gagn|congratulations|f[ée]licitations|your (device|phone) is)/i;
  function bad(u) {
    try {
      var h = new URL(u, location.href).hostname;
      return HOSTS.some(function (a) { return h === a || h.slice(-a.length - 1) === '.' + a; });
    } catch (e) { return false; }
  }
  document.addEventListener('click', function (ev) {
    var a = ev.target && ev.target.closest ? ev.target.closest('a[href]') : null;
    if (a && bad(a.href)) { ev.preventDefault(); ev.stopPropagation(); }
  }, true);
  function clean() {
    try {
      var vw = window.innerWidth, vh = window.innerHeight, removed = false;
      var nodes = document.querySelectorAll('div,a,section,aside,iframe,ins,span');
      for (var i = 0; i < nodes.length; i++) {
        var e = nodes[i];
        if (e.tagName === 'IFRAME' && e.src && bad(e.src)) { e.remove(); removed = true; continue; }
        var s = window.getComputedStyle(e);
        if (s.position !== 'fixed' && s.position !== 'absolute') continue;
        var z = parseInt(s.zIndex, 10) || 0;
        if (z < 900) continue;
        var r = e.getBoundingClientRect();
        var big = r.width >= vw * 0.8 && r.height >= vh * 0.6;
        var full = e.innerText || '';
        // Calque publicitaire transparent : vide, sans aucun contenu à l'intérieur
        var plain = e.children.length === 0 && full.trim().length === 0;
        var emptyLink = e.tagName === 'A' && !e.querySelector('img,video,canvas,svg') && full.trim().length < 3;
        // Fenêtre d'incitation : texte court seulement (jamais une page entière)
        var promo = z >= 1000 && r.width > 0 && r.height > 0 && full.length < 300 &&
          !e.querySelector('video,audio,canvas') && TEXT.test(full);
        if ((big && (plain || emptyLink)) || promo) { e.remove(); removed = true; }
      }
      if (removed) {
        document.documentElement.style.overflow = 'auto';
        if (document.body) document.body.style.overflow = 'auto';
      }
    } catch (e) {}
  }
  var t = null;
  function later() { if (t) return; t = setTimeout(function () { t = null; clean(); }, 400); }
  document.addEventListener('DOMContentLoaded', clean);
  try { new MutationObserver(later).observe(document.documentElement, { childList: true, subtree: true }); } catch (e) {}
  setInterval(clean, 2500);
})();
''';
