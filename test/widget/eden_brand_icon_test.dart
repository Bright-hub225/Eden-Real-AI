import 'package:eden_bible/core/widgets/eden_brand_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('inherits icon theme color and size in both themes',
      (tester) async {
    expect(
      (await rootBundle.load('assets/eden_brand_mark.png')).lengthInBytes,
      greaterThan(0),
    );
    const lightColor = Color(0xff123456);
    const darkColor = Color(0xffabcdef);
    final themes = [
      ThemeData.light().copyWith(
        iconTheme: const IconThemeData(color: lightColor, size: 32),
      ),
      ThemeData.dark().copyWith(
        iconTheme: const IconThemeData(color: darkColor, size: 40),
      ),
    ];
    final icons = <ImageIcon>[];

    for (final theme in themes) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Center(
              child: EdenBrandIcon(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final expectedSize = theme.brightness == Brightness.light ? 32.0 : 40.0;
      expect(
        tester.getSize(find.byType(EdenBrandIcon)),
        Size.square(expectedSize),
      );
      final imageIconFinder = find.descendant(
        of: find.byType(EdenBrandIcon),
        matching: find.byType(ImageIcon),
      );
      icons.add(tester.widget<ImageIcon>(imageIconFinder));
    }

    expect(icons.first.color, lightColor);
    expect(icons.last.color, darkColor);
    expect(icons.first.size, 32);
    expect(icons.last.size, 40);
    expect(
      icons.first.image,
      const AssetImage('assets/eden_brand_mark.png'),
    );
  });
}
