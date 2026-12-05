import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nanoun_ai/theme/sv_theme.dart';
import 'package:nanoun_ai/widgets/messages.dart';

const svg = '<svg viewBox="0 0 400 200" xmlns="http://www.w3.org/2000/svg"><rect width="400" height="200" fill="white"/>'
    '<polygon points="50,170 350,170 50,30" fill="none" stroke="black" stroke-width="3"/>'
    '<text x="200" y="190" font-family="sans-serif" font-size="16">Triangle rectangle</text></svg>';

Widget app(Widget w) => MaterialApp(theme: buildSvTheme(Brightness.dark), home: Scaffold(body: SingleChildScrollView(child: w)));

void main() {
  testWidgets('un bloc svg devient un dessin, le texte autour reste', (t) async {
    await t.pumpWidget(app(const MessageIA(text: 'Voici le schéma :\n\n```svg\n$svg\n```\n\nQue remarques-tu ?')));
    expect(find.byType(Dessin), findsOneWidget);
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.textContaining('Voici le schéma'), findsOneWidget);
    expect(find.textContaining('Que remarques-tu'), findsOneWidget);
  });

  testWidgets('un dessin pas fini affiche « Je dessine… »', (t) async {
    await t.pumpWidget(app(const MessageIA(text: 'Regarde :\n```svg\n<svg viewBox="0 0 10 10"><rect', enCours: true)));
    expect(find.byType(Dessin), findsNothing);
    expect(find.textContaining('<rect'), findsNothing);
    await t.pump(const Duration(seconds: 2));
  });

  testWidgets('sans svg, rien ne change', (t) async {
    await t.pumpWidget(app(const MessageIA(text: 'Bonjour **Nanon**')));
    expect(find.byType(Dessin), findsNothing);
  });
}
