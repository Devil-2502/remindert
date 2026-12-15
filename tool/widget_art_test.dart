// Vẽ ảnh gấu trúc tĩnh cho widget Android (res/drawable-nodpi/widget_panda*.png).
// Chạy: flutter test tool/widget_art_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:app_remind/ui/cat.dart' show CatMood;
import 'package:app_remind/ui/panda.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final (name, mood) in [('widget_panda', CatMood.idle), ('widget_panda_done', CatMood.celebrate)]) {
    testWidgets(name, (t) async {
      final key = GlobalKey();
      await t.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox(
              width: 72,
              height: 72,
              child: CustomPaint(painter: PandaPainter(defaultPanda(DateTime(2026)), mood)),
            ),
          ),
        ),
      ));
      final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await t.runAsync(() async {
        final img = await boundary.toImage(pixelRatio: 2);
        final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
        await File('android/app/src/main/res/drawable-nodpi/$name.png').writeAsBytes(bytes!.buffer.asUint8List());
      });
    });
  }
}
