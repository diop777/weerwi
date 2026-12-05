import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:weerwi/i18n.dart';
import 'package:weerwi/widgets/legal_and_account_sheets.dart';

void main() {
  test('RTL language detection covers Arabic and Urdu', () {
    expect(isRtlLang('ar'), isTrue);
    expect(isRtlLang('ur'), isTrue);
    expect(isRtlLang('fr'), isFalse);
    expect(isRtlLang('en'), isFalse);
  });

  testWidgets('WeerWiOfflineBanner renders Retry button and fires callback', (tester) async {
    int retries = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WeerWiOfflineBanner(
            lang: 'fr',
            onRetry: () => retries++,
          ),
        ),
      ),
    );
    expect(find.textContaining('Mode hors-ligne'), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    await tester.tap(find.text('Réessayer'));
    expect(retries, 1);
  });
}
