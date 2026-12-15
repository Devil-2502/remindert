import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../ui/color_picker.dart';
import '../ui/custom_theme.dart';

/// 5.4.1: mở bảng chọn màu kèm "Màu vừa dùng", và nhớ màu được chọn.
Future<Color?> pickColor(
  BuildContext context, {
  required Color initial,
  String title = 'Chọn màu',
  List<int> presets = presetColors,
}) async {
  final state = context.read<AppState>();
  final c = await showColorPicker(context, initial: initial, title: title, presets: presets, recent: state.recentColors);
  // Không chờ ghi xong: danh sách trong bộ nhớ đã cập nhật ngay.
  if (c != null) unawaited(state.rememberColor(c));
  return c;
}
