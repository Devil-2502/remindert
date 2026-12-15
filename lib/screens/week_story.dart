import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/period_stats.dart';
import '../data/platform_bridge.dart';
import '../ui/cat.dart';
import '../ui/panda_scenes.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'format.dart';

const _weekday = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
const _weekdayLong = ['thứ Hai', 'thứ Ba', 'thứ Tư', 'thứ Năm', 'thứ Sáu', 'thứ Bảy', 'Chủ nhật'];

/// Một trang trong tổng kết tuần. Không có chuỗi ngày, không so bì, không trách.
class StoryPage {
  final String kicker;
  final String big;
  final String caption;
  final String? note;
  final bool chart;
  final PandaSceneKind panda;
  const StoryPage({
    required this.kicker,
    required this.big,
    required this.caption,
    this.note,
    this.chart = false,
    this.panda = PandaSceneKind.morning,
  });
}

/// Nội dung các trang (thuần dữ liệu, kiểm thử được).
List<StoryPage> weekStoryPages(PeriodStats st) {
  final best = st.donePerDay.isEmpty ? 0 : st.donePerDay.reduce((a, b) => a > b ? a : b);
  final bestDay = best == 0 ? null : st.donePerDay.indexOf(best);
  final rate = st.habitRate;
  return [
    StoryPage(
      kicker: 'Tuần của bạn',
      big: '${st.tasksDone}',
      caption: st.tasksDone == 0 ? 'Tuần này chưa có việc nào xong, và điều đó cũng không sao.' : 'việc đã xong',
      note: st.tasksDone == 0 ? 'Nghỉ ngơi cũng là một phần của kế hoạch.' : null,
      panda: st.tasksDone == 0 ? PandaSceneKind.evening : PandaSceneKind.allDone,
    ),
    StoryPage(
      kicker: 'Nhịp của tuần',
      big: bestDay == null ? '–' : _weekdayLong[bestDay],
      caption: bestDay == null ? 'Chưa có ngày nào nổi bật' : 'là ngày bạn xong nhiều việc nhất ($best việc)',
      note: st.bestHour == null ? null : 'Bạn hay xong việc quanh ${st.bestHour}:00.',
      chart: true,
    ),
    StoryPage(
      kicker: 'Tập trung và thói quen',
      big: st.focusMin == 0 ? '0 phút' : formatMinutes(st.focusMin),
      caption: 'tập trung',
      note: rate == null
          ? (st.habitExtra > 0 ? 'Thêm ${st.habitExtra} lần làm thói quen ngoài lịch.' : null)
          : 'Thói quen theo lịch: ${(rate * 100).round()}%${st.habitExtra > 0 ? ', thêm ${st.habitExtra} lần ngoài lịch' : ''}.',
      panda: PandaSceneKind.morning,
    ),
    StoryPage(
      kicker: 'Gửi bạn',
      big: st.activeDays == 0 ? 'Tuần mới' : '${st.activeDays} ngày',
      caption: st.activeDays == 0 ? 'luôn là một khởi đầu nhẹ nhàng' : 'bạn đã làm được điều gì đó cho mình',
      note: 'Mỗi ngày đều tính, kể cả ngày bạn nghỉ.',
      panda: PandaSceneKind.allDone,
    ),
  ];
}

/// 5.1: tổng kết tuần dạng story. Chạm phải / trái để chuyển, không tự chạy.
/// Chia sẻ trang đang xem thành ảnh.
class WeekStoryScreen extends StatefulWidget {
  const WeekStoryScreen({super.key, this.offset = 0});
  final int offset;

  @override
  State<WeekStoryScreen> createState() => _WeekStoryScreenState();
}

class _WeekStoryScreenState extends State<WeekStoryScreen> {
  final _card = GlobalKey();
  int _i = 0;
  bool _busy = false;

  PeriodStats _stats(AppState s) {
    final (start, end) = periodRange(StatsPeriod.week, s.now, offset: widget.offset);
    return PeriodStats.compute(
      start: start,
      end: end,
      now: s.now,
      tasks: [...s.tasks, ...s.trash.where((t) => t.done)],
      habits: s.habits,
      habitLogs: s.habitLogs,
      focus: s.focusSessions,
    );
  }

  Future<Uint8List?> _png() async {
    final b = _card.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (b == null) return null;
    final img = await b.toImage(pixelRatio: 3);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data?.buffer.asUint8List();
  }

  Future<void> _share({bool save = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final png = await _png();
      if (png == null) throw StateError('no image');
      if (save) {
        final uri = await FilePicker.saveFile(
          dialogTitle: 'Lưu ảnh tổng kết',
          fileName: 'ReminderT_tuan.png',
          mimeType: 'image/png',
          bytes: png,
        );
        showMessage(messenger, uri == null ? 'Chưa lưu vì bạn đã đóng hộp chọn nơi lưu.' : 'Đã lưu ảnh tổng kết tuần.');
      } else {
        final ok = await PlatformBridge.instance.shareImage(png, name: 'ReminderT_tuan.png');
        if (!ok) showMessage(messenger, 'Máy này chưa chia sẻ được ảnh. Bấm "Lưu ảnh" để lưu rồi gửi sau.', error: true);
      }
    } catch (e) {
      showMessage(messenger, friendlyError(save ? 'lưu ảnh' : 'chia sẻ ảnh', e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final st = _stats(state);
    final pages = weekStoryPages(st);
    final last = DateTime(st.end.year, st.end.month, st.end.day - 1);
    final range = '${formatShortDate(st.start)} – ${formatShortDate(last)}';
    void go(int d) => setState(() => _i = (_i + d).clamp(0, pages.length - 1));
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(title: Text('Tổng kết tuần · $range')),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.sm),
              child: Row(
                children: [
                  for (var k = 0; k < pages.length; k++) ...[
                    if (k > 0) const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedContainer(
                        duration: context.motion(Motion.fast),
                        height: 4,
                        decoration: BoxDecoration(
                          color: k <= _i ? context.colors.primary : context.colors.outlineVariant,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.page),
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: GestureDetector(
                      onTapUp: (d) {
                        final w = context.size?.width ?? 400;
                        go(d.globalPosition.dx < w / 3 ? -1 : 1);
                      },
                      child: RepaintBoundary(
                        key: _card,
                        child: AnimatedSwitcher(
                          duration: context.motion(Motion.normal),
                          child: StoryCard(key: ValueKey(_i), page: pages[_i], stats: st, range: range, index: _i, total: pages.length),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.md),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Trang trước',
                    onPressed: _i == 0 ? null : () => go(-1),
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: Gap.sm,
                      runSpacing: Gap.xs,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _busy ? null : () => _share(save: true),
                          icon: const Icon(Icons.download_rounded),
                          label: const Text('Lưu ảnh'),
                        ),
                        FilledButton.icon(
                          onPressed: _busy ? null : _share,
                          icon: const Icon(Icons.ios_share_rounded),
                          label: const Text('Chia sẻ'),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Trang sau',
                    onPressed: _i == pages.length - 1 ? null : () => go(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ 9:16 (cũng là ảnh khi chia sẻ). Chữ co theo khung nên không tràn.
class StoryCard extends StatelessWidget {
  const StoryCard({super.key, required this.page, required this.stats, required this.range, required this.index, required this.total});
  final StoryPage page;
  final PeriodStats stats;
  final String range;
  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final brand = context.brand;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final fg = dark ? Colors.white : const Color(0xFF1F1B2E);
    final state = context.watch<AppState>();
    final pet = state.petIsMain ? state.pet : null;
    final gradients = dark
        ? [
            [Color.lerp(c.primary, Colors.black, .45)!, const Color(0xFF161826)],
            [const Color(0xFF1E3A36), const Color(0xFF151822)],
            [const Color(0xFF3E2945), const Color(0xFF171624)],
            [Color.lerp(brand.mint, Colors.black, .58)!, Color.lerp(c.primary, Colors.black, .55)!],
          ]
        : [
            [brand.mintSoft, brand.accentSoft, c.primaryContainer],
            [const Color(0xFFE3F5FF), c.primaryContainer, brand.mintSoft],
            [const Color(0xFFFFECDF), brand.accentSoft, const Color(0xFFEDE7FF)],
            [brand.mintSoft, const Color(0xFFFFF2D6), c.primaryContainer],
          ];
    final grad = gradients[index % gradients.length];
    return Semantics(
      container: true,
      label: '${page.kicker}: ${page.big} ${page.caption}. ${page.note ?? ''} Trang ${index + 1} trên $total.',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad),
            border: Border.all(color: Colors.white.withValues(alpha: dark ? .12 : .65)),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -40,
                top: -30,
                child: IgnorePointer(
                  child: Container(
                    width: 170,
                    height: 170,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          (dark ? c.primary : Colors.white).withValues(alpha: dark ? .24 : .48),
                          (dark ? c.primary : Colors.white).withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              LayoutBuilder(
                builder: (context, box) {
                  final s = box.maxWidth / 360; // Thang co theo bề rộng thẻ.
                  return MediaQuery.withNoTextScaling(
                    child: Padding(
                      padding: EdgeInsets.all(24 * s),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: EdgeInsets.symmetric(horizontal: 10 * s, vertical: 4 * s),
                            decoration: BoxDecoration(
                              color: fg.withValues(alpha: dark ? .12 : .07),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              'ReminderT · $range',
                              style: TextStyle(fontSize: 12.5 * s, color: fg.withValues(alpha: .82), fontWeight: FontWeight.w600),
                            ),
                          ),
                          SizedBox(height: 18 * s),
                          Text(
                            page.kicker.toUpperCase(),
                            style: TextStyle(fontSize: 14 * s, letterSpacing: 1.2, color: c.primary, fontWeight: FontWeight.w800),
                          ),
                          SizedBox(height: 8 * s),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              page.big,
                              style: TextStyle(fontSize: 64 * s, height: 1.05, fontWeight: FontWeight.w800, color: fg),
                            ),
                          ),
                          SizedBox(height: 6 * s),
                          Text(
                            page.caption,
                            style: TextStyle(fontSize: 20 * s, height: 1.3, color: fg, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 16 * s),
                          if (page.chart)
                            SizedBox(
                              height: 150 * s,
                              child: _WeekBars(values: stats.donePerDay, color: c.primary, fg: fg, scale: s),
                            )
                          else
                            Expanded(
                              child: Center(
                                child: pet != null
                                    ? CatView(
                                        pet: pet,
                                        size: 176 * s,
                                        animate: false,
                                        mood: page.panda == PandaSceneKind.allDone ? CatMood.celebrate : CatMood.happy,
                                      )
                                    : PandaScene(kind: page.panda, size: 210 * s),
                              ),
                            ),
                          if (page.chart) const Spacer(),
                          if (page.note != null)
                            Text(
                              page.note!,
                              style: TextStyle(fontSize: 16 * s, height: 1.4, color: fg.withValues(alpha: .88)),
                            ),
                          SizedBox(height: 10 * s),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WeekBars extends StatelessWidget {
  const _WeekBars({required this.values, required this.color, required this.fg, required this.scale});
  final List<int> values;
  final Color color;
  final Color fg;
  final double scale;

  @override
  Widget build(BuildContext context) {
    final max = values.isEmpty ? 0 : values.reduce((a, b) => a > b ? a : b);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (var i = 0; i < values.length && i < 7; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 4 * scale),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    '${values[i]}',
                    style: TextStyle(fontSize: 12 * scale, color: fg.withValues(alpha: .8)),
                  ),
                  SizedBox(height: 4 * scale),
                  Container(
                    height: (max == 0 ? 0.04 : (values[i] / max).clamp(0.04, 1.0)) * 100 * scale,
                    decoration: BoxDecoration(
                      color: values[i] == max && max > 0 ? color : color.withValues(alpha: .35),
                      borderRadius: BorderRadius.circular(6 * scale),
                    ),
                  ),
                  SizedBox(height: 6 * scale),
                  Text(
                    _weekday[i],
                    style: TextStyle(fontSize: 12 * scale, color: fg, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> openWeekStory(BuildContext context, {int offset = 0}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => WeekStoryScreen(offset: offset)));
