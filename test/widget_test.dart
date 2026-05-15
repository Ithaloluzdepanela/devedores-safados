import 'package:flutter_test/flutter_test.dart';

import 'package:devedores_safados/main.dart';

void main() {
  testWidgets('app inicia com titulo', (tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('Devedores Safados'), findsOneWidget);
  });
}
