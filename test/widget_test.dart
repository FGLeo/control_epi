import 'package:epi_control/app.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('muestra el splash inicial', (WidgetTester tester) async {
    await tester.pumpWidget(const App());
    expect(find.text('EPI control'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2300));
    await tester.pumpAndSettle();
    expect(find.text('Monitoreo EPI'), findsOneWidget);
  });
}
