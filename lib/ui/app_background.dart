import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';

/// 5.4: ảnh nền người dùng chọn, phủ một lớp màu nền (độ tối [AppState.bgDim])
/// và làm mờ ([AppState.bgBlur]) để chữ luôn dễ đọc. Ảnh lỗi / bị xoá thì
/// chỉ hiện màu nền.
class AppBackground extends StatelessWidget {
  const AppBackground({super.key});

  @override
  Widget build(BuildContext context) {
    final path = context.select<AppState, String?>((s) => s.bgImage);
    final dim = context.select<AppState, int>((s) => s.bgDim);
    final blur = context.select<AppState, int>((s) => s.bgBlur);
    final surface = Theme.of(context).colorScheme.surface;
    if (path == null) return ColoredBox(color: surface);
    Widget img = Image.file(
      File(path),
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => ColoredBox(color: surface),
    );
    if (blur > 0) {
      img = ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: blur.toDouble(), sigmaY: blur.toDouble()), child: img);
    }
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: Stack(fit: StackFit.expand, children: [
            ColoredBox(color: surface),
            img,
            ColoredBox(color: surface.withValues(alpha: dim / 100)),
          ]),
        ),
      ),
    );
  }
}
