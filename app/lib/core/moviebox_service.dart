import 'dart:convert';
import 'dart:io';
import 'moviebox_flutter_patch_empreinte_tls_jetons_cloudfront.dart';

/// Réponse d'une requête passée par le moteur.
class EngineReply {
  const EngineReply(this.status, this.body);
  final int status;
  final String body;
  bool get ok => status >= 200 && status < 300;
}

/// Point d'entrée unique vers MovieBoxEngine : tout appel qui doit passer par
/// le moteur (et non par Dio / http) passe ici.
class MovieBoxService {
  const MovieBoxService._();

  /// MovieBoxEngine.instance.get(...) puis lecture du corps de la réponse.
  static Future<EngineReply> get(Uri uri, {Map<String, String>? headers}) async {
    final HttpClientResponse res = await MovieBoxEngine.instance.get(uri, headers: headers);
    final body = await utf8.decoder.bind(res).join();
    return EngineReply(res.statusCode, body);
  }

  /// MovieBoxEngine.instance.getFlows(...) : renvoie le nombre de flux trouvés.
  /// (Les champs d'un MovieBoxFlow seront branchés sur le lecteur à l'étape suivante.)
  static Future<int> flowCount({required String contentId, required String secretKey}) async {
    final flows = await MovieBoxEngine.instance.getFlows(contentId: contentId, secretKey: secretKey);
    return flows.length;
  }

  // post(...) : à ajouter dès que sa signature est connue.
}
