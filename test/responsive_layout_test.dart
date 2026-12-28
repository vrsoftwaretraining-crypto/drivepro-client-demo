import 'package:drivepro/core/utils/ui_helpers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const widths = <double>[320, 360, 600, 768, 1024, 1440];

  for (final width in widths) {
    testWidgets('responsive metrics fit a ${width.toInt()}px viewport', (tester) async {
      late double dialogWidth;
      late double cardWidth;
      late double pagePadding;

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(size: Size(width, 800)),
            child: Builder(
              builder: (context) {
                dialogWidth = ResponsiveLayout.dialogWidth(context, 520);
                cardWidth = ResponsiveLayout.adaptiveWidth(context, 310);
                pagePadding = ResponsiveLayout.pagePadding(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(dialogWidth, lessThanOrEqualTo(width - 32));
      expect(cardWidth, lessThanOrEqualTo(width - 32));
      expect(pagePadding, greaterThanOrEqualTo(10));
    });
  }
}
