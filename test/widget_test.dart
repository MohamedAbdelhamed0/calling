import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:local_call_app/main.dart';

void main() {
  testWidgets('Home screen renders', (WidgetTester tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: LocalCallApp(),
      ),
    );
    expect(find.text('Local Network'), findsOneWidget);
  });
}
