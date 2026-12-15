import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

Future<void> openBibleReference(
  BuildContext context, {
  required String book,
  required int chapter,
  int? verse,
  int? endVerse,
  String? translation,
}) async {
  await context.push<void>(
    Uri(
      path: '/bible',
      queryParameters: {
        'book': book,
        'chapter': '$chapter',
        if (translation != null) 'translation': translation,
        if (verse != null) 'verse': '$verse',
        if (endVerse != null) 'endVerse': '$endVerse',
      },
    ).toString(),
  );
}
