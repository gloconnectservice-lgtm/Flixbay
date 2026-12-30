import 'dart:convert';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// Adresse de la recherche : « {q} » est remplacé par les mots tapés.
String searchUrlFor(Map site, String q) =>
    '${site['url']}'.replaceAll('{q}', Uri.encodeQueryComponent(q));

/// Habillage du site : éléments masqués et couleurs de Flixbay.
/// Sans « {q} » dans l'adresse, les mots sont écrits dans le champ de recherche du site.
List<UserScript> siteScripts(Map site, String q) {
  final hide = '${site['hide'] ?? ''}'.trim();
  final css = [
    // Une règle par sélecteur : un sélecteur mal écrit n'annule pas les autres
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
  var i = document.querySelector('input[type=search],input[name=q],input[name=s],input[name=search],input[name=query],input[name=keyword]');
  if (!i) return;
  sessionStorage.setItem('fb_q', ${jsonEncode(q)});
  var set = Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, 'value').set;
  set.call(i, ${jsonEncode(q)});
  i.dispatchEvent(new Event('input', {bubbles: true}));
  if (i.form) { i.form.requestSubmit ? i.form.requestSubmit() : i.form.submit(); }
  else i.dispatchEvent(new KeyboardEvent('keydown', {key: 'Enter', keyCode: 13, bubbles: true}));
})();''',
      ),
  ];
}
