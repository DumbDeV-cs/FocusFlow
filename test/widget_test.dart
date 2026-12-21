import 'package:flutter_test/flutter_test.dart';
import 'package:focusflow/main.dart';

void main() {
  testWidgets('FocusFlow home screen renders', (tester) async {
    await tester.pumpWidget(const FocusFlowApp());
    expect(find.text('FocusFlow'), findsOneWidget);
    expect(find.text('Make today count.'), findsOneWidget);
    expect(find.text('Start focusing'), findsOneWidget);
  });
