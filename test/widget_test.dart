import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:wc_fantasy/main.dart';

void main() {
  testWidgets('home screen shows league actions', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: HomeScreen(),
      ),
    );

    expect(find.text('World Cup Fantasy'), findsWidgets);
    expect(find.text('Create League'), findsWidgets);
    expect(find.text('Join League'), findsWidgets);
  });
}
