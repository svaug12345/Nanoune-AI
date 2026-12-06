import 'package:http/http.dart' as http;

import 'client_io.dart' if (dart.library.js_interop) 'client_web.dart' as impl;

/// Nouveau client HTTP adapté à la plateforme (à fermer après usage).
http.Client creerClient() => impl.creerClient();
