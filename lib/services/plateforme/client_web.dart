import 'package:fetch_client/fetch_client.dart';
import 'package:http/http.dart' as http;

/// Client HTTP du navigateur, basé sur fetch : il reçoit la réponse de Claude
/// au fur et à mesure (le client par défaut du web attend la fin de la réponse).
http.Client creerClient() => FetchClient(mode: RequestMode.cors);
