import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:toolrent_shop/shared/widgets/branding/toolrent_logo.dart';

void main() {
  testWidgets('logo renders from base64 asset in both themes',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final brightness in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: const Scaffold(
            body: Center(child: ToolRentLogo(size: 112)),
          ),
        ),
      );
      // Asset load is real async I/O; let it complete outside the
      // fake-async test zone, then render the decoded image.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
