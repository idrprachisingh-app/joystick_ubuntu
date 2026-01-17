import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:joy_stickcontroller/main.dart';

void main() {
  testWidgets('App has a controller UI', (WidgetTester tester) async {
    await tester.pumpWidget(const ControllerApp());
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
