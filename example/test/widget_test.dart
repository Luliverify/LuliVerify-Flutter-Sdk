import 'package:flutter_test/flutter_test.dart';
import 'package:luliverify_flutter_example/main.dart';

void main() {
  testWidgets(
    'example supports stable workflows and the existing release option',
    (tester) async {
      await tester.pumpWidget(const ExampleApp());
      expect(find.text('LuliVerify'), findsOneWidget);
      expect(find.text('Publishable key'), findsOneWidget);
      expect(find.text('Stable workflow ID'), findsOneWidget);
      await tester.tap(find.text('Pin an exact published release'));
      await tester.pumpAndSettle();
      expect(find.text('Published release ID'), findsOneWidget);
      expect(find.text('Start verification'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
