import 'stockage_base.dart';
// Import conditionnel : la version web n'utilise pas dart:io (absent du navigateur).
import 'stockage_io.dart' if (dart.library.js_interop) 'stockage_web.dart' as impl;

export 'stockage_base.dart';

/// Le stockage de l'appli (fichiers sur le téléphone, mémoire sur le web).
final Stockage stockage = impl.creerStockage();
