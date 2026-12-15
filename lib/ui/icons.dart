import 'package:material_ui/material_ui.dart';

/// Biểu tượng theo tên (lưu tên trong cơ sở dữ liệu thay vì mã biểu tượng,
/// để bản sao lưu đọc được và không phụ thuộc phiên bản bộ biểu tượng).
const namedIcons = <String, IconData>{
  'task': Icons.task_alt_rounded,
  'sun': Icons.wb_sunny_rounded,
  'cake': Icons.cake_rounded,
  'celebration': Icons.celebration_rounded,
  'favorite': Icons.favorite_rounded,
  'flower': Icons.local_florist_rounded,
  'event': Icons.event_rounded,
  'school': Icons.school_rounded,
  'payments': Icons.payments_rounded,
  'cart': Icons.shopping_cart_rounded,
  'fitness': Icons.fitness_center_rounded,
  'spa': Icons.spa_rounded,
  'water': Icons.water_drop_rounded,
  'book': Icons.menu_book_rounded,
  'run': Icons.directions_run_rounded,
  'sleep': Icons.bedtime_rounded,
  'code': Icons.code_rounded,
  'music': Icons.music_note_rounded,
  'language': Icons.translate_rounded,
  'pray': Icons.self_improvement_rounded,
  'walk': Icons.directions_walk_rounded,
  'food': Icons.restaurant_rounded,
  'money': Icons.savings_rounded,
  'heart': Icons.favorite_border_rounded,
  'list': Icons.checklist_rounded,
  'work': Icons.work_rounded,
  'home': Icons.home_rounded,
  'star': Icons.star_rounded,
  'flight': Icons.flight_rounded,
  'pets': Icons.pets_rounded,
  'palette': Icons.palette_rounded,
  'idea': Icons.lightbulb_rounded,
};

IconData iconNamed(String name) => namedIcons[name] ?? Icons.task_alt_rounded;

/// Màu cho thói quen: đủ tương phản trên nền sáng và tối khi dùng làm chữ/biểu tượng
/// trên nền nhạt của chính nó.
const habitColors = <int>[
  0xFF5B4BDB, // Xanh tím.
  0xFF13987A, // Mint đậm.
  0xFFD8643C, // Đào đậm.
  0xFF8A6FE8, // Lavender đậm.
  0xFF2457C5, // Xanh dương.
  0xFFC2417A, // Hồng.
];
