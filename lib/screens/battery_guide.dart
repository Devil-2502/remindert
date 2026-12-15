import 'package:material_ui/material_ui.dart';

import '../data/platform_bridge.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'feedback.dart';

/// 5.1: hướng dẫn tắt tối ưu pin / bật tự khởi chạy theo từng hãng.
///
/// Mỗi bước có một hình minh hoạ vẽ bằng Flutter (khung điện thoại thu nhỏ,
/// dòng cần bấm được tô sáng) nên không phụ thuộc ảnh chụp màn hình của
/// một phiên bản hệ điều hành cụ thể. Tên mục có thể khác chút theo đời máy.
Future<void> openBatteryGuide(BuildContext context, {BatteryBrand brand = BatteryBrand.other}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => BatteryGuideScreen(initial: brand)));

/// Một dòng trong hình minh hoạ: chữ, có công tắc hay không, đang bật không,
/// có phải dòng cần bấm không.
class MockRow {
  final String text;
  final bool? toggle; // null = không có công tắc (dòng mở trang con).
  final bool highlight;
  final String? value;
  const MockRow(this.text, {this.toggle, this.highlight = false, this.value});
}

class GuideStep {
  final String text;
  final String screenTitle;
  final List<MockRow> rows;
  const GuideStep(this.text, this.screenTitle, this.rows);
}

class BrandGuide {
  final BatteryBrand brand;
  final String name;
  final String system;
  final Color accent;
  final List<GuideStep> steps;
  const BrandGuide(this.brand, this.name, this.system, this.accent, this.steps);
}

const _lockStep = GuideStep(
  'Mở màn đa nhiệm (vuốt từ dưới lên và giữ), nhấn giữ thẻ ReminderT rồi chọn biểu tượng ổ khoá để hệ thống không đóng app khi dọn bộ nhớ.',
  'Đa nhiệm',
  [MockRow('ReminderT (đã khoá)', highlight: true), MockRow('Ứng dụng khác'), MockRow('Ứng dụng khác')],
);

/// Nội dung hướng dẫn. Giữ ngắn: tối đa 3 bước mỗi hãng.
const brandGuides = <BrandGuide>[
  BrandGuide(BatteryBrand.xiaomi, 'Xiaomi / Redmi / POCO', 'HyperOS, MIUI', Color(0xFFFF6900), [
    GuideStep(
      'Cài đặt > Ứng dụng > Quản lý ứng dụng > ReminderT. Bật "Tự khởi chạy".',
      'Thông tin ứng dụng',
      [MockRow('Tự khởi chạy', toggle: true, highlight: true), MockRow('Thông báo', value: 'Bật'), MockRow('Tiết kiệm pin', value: 'Không hạn chế')],
    ),
    GuideStep(
      'Cũng trong trang đó, chọn "Tiết kiệm pin" > "Không hạn chế".',
      'Tiết kiệm pin',
      [MockRow('Không hạn chế', toggle: true, highlight: true), MockRow('Tiết kiệm pin (khuyến nghị)', toggle: false), MockRow('Hạn chế ứng dụng nền', toggle: false)],
    ),
    _lockStep,
  ]),
  BrandGuide(BatteryBrand.oppo, 'Oppo / OnePlus', 'ColorOS, OxygenOS', Color(0xFF1BA784), [
    GuideStep(
      'Cài đặt > Pin > Quản lý pin ứng dụng (hoặc Mức sử dụng pin) > ReminderT.',
      'Pin',
      [MockRow('Quản lý pin ứng dụng', highlight: true), MockRow('Chế độ tiết kiệm pin', toggle: false), MockRow('Sạc tối ưu', toggle: true)],
    ),
    GuideStep(
      'Bật "Cho phép hoạt động nền" và "Cho phép tự khởi chạy".',
      'ReminderT',
      [MockRow('Cho phép hoạt động nền', toggle: true, highlight: true), MockRow('Cho phép tự khởi chạy', toggle: true, highlight: true), MockRow('Cho phép ứng dụng khác khởi chạy', toggle: false)],
    ),
    _lockStep,
  ]),
  BrandGuide(BatteryBrand.samsung, 'Samsung', 'One UI', Color(0xFF1428A0), [
    GuideStep(
      'Cài đặt > Ứng dụng > ReminderT > Pin. Chọn "Không hạn chế".',
      'Pin',
      [MockRow('Không hạn chế', toggle: true, highlight: true), MockRow('Đã tối ưu hoá', toggle: false), MockRow('Bị hạn chế', toggle: false)],
    ),
    GuideStep(
      'Cài đặt > Chăm sóc thiết bị (hoặc Pin) > Giới hạn sử dụng nền > "Ứng dụng không bao giờ ngủ" > thêm ReminderT.',
      'Giới hạn sử dụng nền',
      [MockRow('Đặt ứng dụng không dùng vào chế độ ngủ', toggle: true), MockRow('Ứng dụng ngủ'), MockRow('Ứng dụng không bao giờ ngủ', highlight: true)],
    ),
  ]),
  BrandGuide(BatteryBrand.vivo, 'Vivo / iQOO', 'Funtouch OS, OriginOS', Color(0xFF415FFF), [
    GuideStep(
      'Cài đặt > Pin > Quản lý mức tiêu thụ điện nền > ReminderT > "Cho phép mức tiêu thụ điện cao ở chế độ nền".',
      'Tiêu thụ điện nền',
      [MockRow('ReminderT', value: 'Cho phép', highlight: true), MockRow('Ứng dụng khác', value: 'Hạn chế'), MockRow('Ứng dụng khác', value: 'Hạn chế')],
    ),
    GuideStep(
      'Cài đặt > Ứng dụng > Tự khởi động (hoặc i Quản lý > Quản lý ứng dụng > Tự khởi động). Bật ReminderT.',
      'Tự khởi động',
      [MockRow('ReminderT', toggle: true, highlight: true), MockRow('Ứng dụng khác', toggle: false), MockRow('Ứng dụng khác', toggle: false)],
    ),
    _lockStep,
  ]),
  BrandGuide(BatteryBrand.realme, 'Realme', 'realme UI', Color(0xFFE8B400), [
    GuideStep(
      'Cài đặt > Ứng dụng > Quản lý ứng dụng > ReminderT > Mức sử dụng pin.',
      'Thông tin ứng dụng',
      [MockRow('Thông báo', value: 'Bật'), MockRow('Mức sử dụng pin', highlight: true), MockRow('Quyền')],
    ),
    GuideStep(
      'Bật "Cho phép hoạt động nền", "Cho phép tự khởi chạy" và tắt "Tối ưu hoá pin".',
      'Mức sử dụng pin',
      [MockRow('Cho phép hoạt động nền', toggle: true, highlight: true), MockRow('Cho phép tự khởi chạy', toggle: true, highlight: true), MockRow('Tối ưu hoá pin', toggle: false)],
    ),
    _lockStep,
  ]),
  BrandGuide(BatteryBrand.other, 'Máy khác', 'Android gốc, Pixel, Nokia, Motorola…', Color(0xFF5B4BDB), [
    GuideStep(
      'Cài đặt > Ứng dụng > ReminderT > Pin (hoặc Mức sử dụng pin của ứng dụng). Chọn "Không hạn chế".',
      'Mức sử dụng pin của ứng dụng',
      [MockRow('Không hạn chế', toggle: true, highlight: true), MockRow('Tối ưu hoá', toggle: false), MockRow('Bị hạn chế', toggle: false)],
    ),
  ]),
];

BrandGuide guideFor(BatteryBrand b) => brandGuides.firstWhere((g) => g.brand == b, orElse: () => brandGuides.last);

class BatteryGuideScreen extends StatefulWidget {
  const BatteryGuideScreen({super.key, this.initial = BatteryBrand.other});
  final BatteryBrand initial;

  @override
  State<BatteryGuideScreen> createState() => _BatteryGuideScreenState();
}

class _BatteryGuideScreenState extends State<BatteryGuideScreen> {
  late BatteryBrand _brand = widget.initial;

  @override
  Widget build(BuildContext context) {
    final g = guideFor(_brand);
    return Scaffold(
      appBar: AppBar(title: const Text('Giữ lời nhắc luôn đến')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl * 2),
        children: [
          Text(
            'Một số hãng tự đóng app chạy nền để tiết kiệm pin, làm lời nhắc đến trễ hoặc không đến. '
            'Làm các bước dưới đây một lần là đủ.',
            style: context.text.bodyMedium,
          ),
          const SizedBox(height: Gap.md),
          Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
            for (final b in brandGuides)
              ChoiceChip(
                label: Text(b.brand == BatteryBrand.other ? 'Máy khác' : b.name.split(' /').first),
                selected: b.brand == _brand,
                onSelected: (_) => setState(() => _brand = b.brand),
              ),
          ]),
          const SizedBox(height: Gap.lg),
          Text(g.name, style: context.text.titleLarge),
          Text(g.system, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
          const SizedBox(height: Gap.md),
          for (final (i, step) in g.steps.indexed) _StepCard(index: i + 1, step: step, accent: g.accent),
          const SizedBox(height: Gap.md),
          FilledButton.icon(
            icon: const Icon(Icons.open_in_new_rounded),
            label: const Text('Mở cài đặt trên máy này'),
            onPressed: () async {
              final messenger = ScaffoldMessenger.of(context);
              final opened = await PlatformBridge.instance.openAutostart();
              if (!opened) {
                showMessage(messenger, 'Không tìm thấy trang riêng của hãng, đã mở trang thông tin ReminderT. Vào mục Pin ở đó.');
              }
            },
          ),
          const SizedBox(height: Gap.md),
          const InfoBanner(
            tone: Tone.info,
            text: 'Tên các mục có thể khác chút tuỳ đời máy. Làm xong, quay lại màn "Kiểm tra lời nhắc" và bấm "Nhắc thử sau 1 phút" để chắc chắn.',
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  const _StepCard({required this.index, required this.step, required this.accent});
  final int index;
  final GuideStep step;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: Gap.md),
      child: Padding(
        padding: const EdgeInsets.all(Gap.lg),
        child: LayoutBuilder(builder: (context, c) {
          final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: context.colors.primaryContainer,
              child: Text('$index', style: context.text.labelLarge?.copyWith(color: context.colors.onPrimaryContainer)),
            ),
            const SizedBox(height: Gap.sm),
            Text(step.text, style: context.text.bodyMedium),
          ]);
          final mock = MockPhone(title: step.screenTitle, rows: step.rows, accent: accent);
          // Màn rộng: chữ bên trái, hình bên phải. Màn hẹp / chữ to: xếp dọc.
          if (c.maxWidth < 420 || MediaQuery.textScalerOf(context).scale(1) > 1.4) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              text,
              const SizedBox(height: Gap.md),
              Center(child: mock),
            ]);
          }
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: text),
            const SizedBox(width: Gap.lg),
            mock,
          ]);
        }),
      ),
    );
  }
}

/// Hình minh hoạ: khung điện thoại nhỏ với trang cài đặt giả lập.
/// Chỉ để minh hoạ nên bị loại khỏi trình đọc màn hình (chữ ở bước đã đủ).
class MockPhone extends StatelessWidget {
  const MockPhone({super.key, required this.title, required this.rows, required this.accent});
  final String title;
  final List<MockRow> rows;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final screen = dark ? const Color(0xFF26242E) : Colors.white;
    final frame = dark ? const Color(0xFF55525F) : const Color(0xFF2E2B38);
    final ink = dark ? const Color(0xFFECEAF2) : const Color(0xFF2E2B38);
    final faint = dark ? const Color(0xFF9A97A6) : const Color(0xFF8A8796);
    return ExcludeSemantics(
      child: MediaQuery.withNoTextScaling(
        child: Container(
          width: 180,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: frame, borderRadius: BorderRadius.circular(24)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              color: screen,
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Center(child: Container(width: 40, height: 5, decoration: BoxDecoration(color: frame, borderRadius: BorderRadius.circular(3)))),
                const SizedBox(height: 8),
                Row(children: [
                  Icon(Icons.arrow_back_rounded, size: 12, color: ink),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink)),
                  ),
                ]),
                const SizedBox(height: 8),
                for (final r in rows)
                  Container(
                    margin: const EdgeInsets.only(bottom: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    decoration: BoxDecoration(
                      color: r.highlight ? accent.withValues(alpha: dark ? .28 : .14) : null,
                      border: r.highlight ? Border.all(color: accent, width: 1.5) : null,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Text(r.text,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 9.5, color: ink, fontWeight: r.highlight ? FontWeight.w700 : null)),
                      ),
                      if (r.value != null)
                        Text(r.value!, style: TextStyle(fontSize: 8.5, color: r.highlight ? accent : faint)),
                      if (r.toggle != null) _MiniSwitch(on: r.toggle!, accent: accent, off: faint),
                      if (r.toggle == null && r.value == null) Icon(Icons.chevron_right_rounded, size: 12, color: faint),
                    ]),
                  ),
                if (rows.any((r) => r.highlight))
                  Align(
                    alignment: Alignment.centerRight,
                    child: Icon(Icons.touch_app_rounded, size: 20, color: accent),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniSwitch extends StatelessWidget {
  const _MiniSwitch({required this.on, required this.accent, required this.off});
  final bool on;
  final Color accent;
  final Color off;

  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 12,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: on ? accent : off.withValues(alpha: .4), borderRadius: BorderRadius.circular(6)),
        alignment: on ? Alignment.centerRight : Alignment.centerLeft,
        child: Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle)),
      );
}
