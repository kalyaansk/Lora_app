import 'package:flutter_test/flutter_test.dart';
import 'package:safez_app/main.dart';

void main() {
  testWidgets('SafeZ smoke test: loads Home dashboard', (WidgetTester tester) async {
    await tester.pumpWidget(const SafeZApp());
    expect(find.text('Trekker SafeZ'), findsOneWidget);
    expect(find.text('Off-Grid LoRa Mesh Link'), findsOneWidget);
  });
}
