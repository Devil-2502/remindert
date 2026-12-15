import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../data/companion_models.dart';
import '../data/planner_extra.dart';
import '../ui/cat.dart';
import '../ui/companion.dart';
import '../ui/pet_visual.dart';
import '../ui/plant.dart';
import '../ui/theme.dart';
import 'feedback.dart';
import 'garden_screen.dart';

enum CornerTab { garden, pet, collection }

/// Mở Góc đồng hành (vườn cây, nhà thú, bộ sưu tập).
Future<void> openCompanionCorner(BuildContext context, {CornerTab? tab}) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => CompanionCornerScreen(initialTab: tab)));

/// Góc đồng hành: phát triển từ khu vườn cũ, gồm Vườn cây, Nhà thú cưng và
/// Bộ sưu tập. Phục vụ việc lập kế hoạch: mọi tiến độ đến từ việc thật,
/// thói quen và phút tập trung; không có gì bị mất khi người dùng nghỉ.
class CompanionCornerScreen extends StatefulWidget {
  const CompanionCornerScreen({super.key, this.initialTab});
  final CornerTab? initialTab;

  @override
  State<CompanionCornerScreen> createState() => _CompanionCornerScreenState();
}

class _CompanionCornerScreenState extends State<CompanionCornerScreen> {
  late CornerTab? _tab = widget.initialTab;

  List<CornerTab> _tabs(AppState s) => [
        if (s.showGarden) CornerTab.garden,
        if (s.showPet) CornerTab.pet,
        if (s.showPet) CornerTab.collection,
      ];

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final tabs = _tabs(state);
    final chooser = !state.cornerVisible || tabs.isEmpty;
    final tab = tabs.contains(_tab) ? _tab! : (tabs.isEmpty ? null : tabs.first);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Góc đồng hành'),
        actions: [
          if (!chooser)
            Padding(
              padding: const EdgeInsets.only(right: Gap.sm),
              child: SeedBalance(balance: state.companion.balance, onTap: () => showRewardRules(context)),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: chooser
            ? ListView(
                padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xl),
                children: [
                  if (!state.cornerVisible) ...[
                    Text('Góc đồng hành đang tắt. Bật lại để xem vườn cây và các bé; mọi thành quả vẫn được giữ.',
                        style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
                    const SizedBox(height: Gap.md),
                  ],
                  const CompanionChooser(),
                ],
              )
            : Column(children: [
                if (tabs.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xs),
                    // Như thanh điều hướng: chữ phóng to tối đa 130% để nút chuyển gọn.
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.3,
                      child: SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<CornerTab>(
                        showSelectedIcon: false,
                        segments: [
                          for (final t in tabs)
                            ButtonSegment(
                              value: t,
                              icon: Icon(switch (t) {
                                CornerTab.garden => Icons.local_florist_rounded,
                                CornerTab.pet => Icons.pets_rounded,
                                CornerTab.collection => Icons.inventory_2_rounded,
                              }),
                              label: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(switch (t) {
                                  CornerTab.garden => 'Vườn cây',
                                  CornerTab.pet => 'Nhà thú',
                                  CornerTab.collection => 'Bộ sưu tập',
                                }),
                              ),
                            ),
                        ],
                        selected: {tab!},
                        onSelectionChanged: (v) => setState(() => _tab = v.first),
                      ),
                    ),
                    ),
                  ),
                Expanded(
                  child: switch (tab!) {
                    CornerTab.garden => Column(children: [
                        const Expanded(child: GardenView()),
                        if (!state.showPet) const _InviteBar(),
                      ]),
                    CornerTab.pet => PetHouseView(onOpenCollection: () => setState(() => _tab = CornerTab.collection)),
                    CornerTab.collection => const CollectionView(),
                  },
                ),
              ]),
      ),
    );
  }
}

/// Gợi ý nhẹ cho người chỉ trồng cây (không bắt buộc).
class _InviteBar extends StatelessWidget {
  const _InviteBar();
  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    return Material(
      color: context.colors.surfaceContainerLow,
      child: ListTile(
        leading: const Icon(Icons.pets_rounded),
        title: const Text('Muốn nuôi một bé gấu trúc?'),
        subtitle: const Text('Cùng lớn lên với vườn cây; tắt được bất cứ lúc nào'),
        trailing: TextButton(
          onPressed: () => state.setCompanionModules(garden: true, pet: true),
          child: const Text('Nuôi gấu trúc'),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Chọn chế độ
// ---------------------------------------------------------------------------

/// Chọn trồng cây / nuôi thú / cả hai / để sau. Đổi lại được trong Cài đặt.
class CompanionChooser extends StatelessWidget {
  const CompanionChooser({super.key, this.compact = false, this.onChosen});
  final bool compact;
  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final demo = Pet(species: 'panda', name: 'Gấu trúc', coat: 'p_classic', adoptedAt: state.now);
    final options = [
      ('garden', 'Trồng cây', 'Phút tập trung giúp cây lớn và ra hoa', Plant(kind: 'mam', growth: .7, size: compact ? 40 : 56)),
      ('pet', 'Nuôi thú', 'Bé gấu trúc (hoặc mèo) lớn lên cùng việc bạn hoàn thành', CatView(pet: demo, size: compact ? 40 : 56, animate: false, semanticLabel: '')),
      ('both', 'Cả hai', 'Vườn cây và bé gấu trúc cùng đồng hành', Row(mainAxisSize: MainAxisSize.min, children: [
        Plant(kind: 'hoa', growth: 1, size: compact ? 32 : 44),
        CatView(pet: demo, size: compact ? 32 : 44, animate: false, semanticLabel: ''),
      ])),
      ('later', 'Để sau', 'Chỉ dùng việc, lịch và ghi chú. Bật lại lúc nào cũng được', Icon(Icons.schedule_rounded, size: compact ? 28 : 36, color: context.colors.primary)),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!compact) ...[
        Text('Chọn bạn đồng hành', style: context.text.titleLarge),
        const SizedBox(height: Gap.xs),
        Text('Hoàn thành việc, thói quen và phút tập trung giúp bạn đồng hành lớn lên. Không ai bị bỏ đói, héo hay bỏ đi khi bạn nghỉ.',
            style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
        const SizedBox(height: Gap.md),
      ],
      for (final (id, title, sub, art) in options)
        Padding(
          padding: const EdgeInsets.only(bottom: Gap.sm),
          child: Material(
            color: state.companionMode == id && state.cornerVisible ? context.colors.primaryContainer : context.colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(Radii.lg),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () async {
                await state.setCompanionMode(id);
                onChosen?.call();
              },
              child: Semantics(
                selected: state.companionMode == id,
                button: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: Gap.md, vertical: compact ? Gap.sm : Gap.md),
                  child: Row(children: [
                    SizedBox(width: compact ? 72 : 96, child: Center(child: art)),
                    const SizedBox(width: Gap.md),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: context.text.titleMedium),
                        if (!compact) Text(sub, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                      ]),
                    ),
                    if (state.companionMode == id && state.cornerVisible) Icon(Icons.check_circle_rounded, color: context.colors.primary),
                  ]),
                ),
              ),
            ),
          ),
        ),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Hạt nắng
// ---------------------------------------------------------------------------

/// Biểu tượng Hạt nắng (vẽ vector, không dùng emoji).
class SeedIcon extends StatelessWidget {
  const SeedIcon({super.key, this.size = 18});
  final double size;
  @override
  Widget build(BuildContext context) =>
      ExcludeSemantics(child: SizedBox.square(dimension: size, child: const CustomPaint(painter: _SeedPainter())));
}

class _SeedPainter extends CustomPainter {
  const _SeedPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final ray = Paint()
      ..color = const Color(0xFFFFB84D)
      ..strokeWidth = r * .22
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      canvas.drawLine(c + Offset(math.cos(a), math.sin(a)) * r * .68, c + Offset(math.cos(a), math.sin(a)) * r * .95, ray);
    }
    canvas.drawCircle(c, r * .5, Paint()..color = const Color(0xFFFFD66B));
    canvas.drawCircle(c, r * .5, Paint()
      ..color = MamColors.outline
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * .12);
    canvas.drawCircle(c.translate(-r * .15, -r * .15), r * .12, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_SeedPainter old) => false;
}

/// Số dư Hạt nắng (chạm để xem cách nhận).
class SeedBalance extends StatelessWidget {
  const SeedBalance({super.key, required this.balance, this.onTap});
  final int balance;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: '$balance Hạt nắng${onTap == null ? '' : '. Chạm để xem cách nhận'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.sm),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const SeedIcon(size: 20),
              const SizedBox(width: Gap.xs),
              Text('$balance', style: context.text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Bảng giải thích cách nhận Hạt nắng, kèm số đã nhận hôm nay.
Future<void> showRewardRules(BuildContext context) => showModalBottomSheet(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        final c = ctx.watch<AppState>().companion;
        Widget usage(String label, RewardSource s) => Text(
              '$label: ${c.todaySeeds[s] ?? 0}/${RewardRules.dailyCap(s)}',
              style: ctx.text.bodySmall,
            );
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.xl),
            children: [
              Row(children: [
                const SeedIcon(size: 28),
                const SizedBox(width: Gap.sm),
                Expanded(child: Text('Cách nhận Hạt nắng', style: ctx.text.titleLarge)),
              ]),
              const SizedBox(height: Gap.md),
              for (final (a, b) in rewardExplanation)
                Padding(
                  padding: const EdgeInsets.only(bottom: Gap.sm),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a, style: ctx.text.titleSmall),
                    Text(b, style: ctx.text.bodyMedium?.copyWith(color: ctx.status.subtle)),
                  ]),
                ),
              const SizedBox(height: Gap.xs),
              Text(rewardFinePrint, style: ctx.text.bodySmall?.copyWith(color: ctx.status.subtle)),
              const SizedBox(height: Gap.md),
              Text('Hôm nay đã nhận', style: ctx.text.titleSmall),
              const SizedBox(height: Gap.xs),
              Wrap(spacing: Gap.md, runSpacing: Gap.xs, children: [
                usage('Việc', RewardSource.task),
                usage('Thói quen', RewardSource.habit),
                usage('Tập trung', RewardSource.focus),
              ]),
              const SizedBox(height: Gap.sm),
              Text('Giờ trên điện thoại được dùng để tính "hôm nay". Đổi giờ máy không làm một việc được thưởng lại lần nữa.',
                  style: ctx.text.bodySmall?.copyWith(color: ctx.status.subtle)),
            ],
          ),
        );
      },
    );

// ---------------------------------------------------------------------------
// Nhà thú cưng
// ---------------------------------------------------------------------------

/// Nhà của bé mèo: nhân vật ở giữa, tên và giai đoạn, tiến độ, thanh thao tác.
class PetHouseView extends StatefulWidget {
  const PetHouseView({super.key, this.onOpenCollection});
  final VoidCallback? onOpenCollection;
  @override
  State<PetHouseView> createState() => _PetHouseViewState();
}

class _PetHouseViewState extends State<PetHouseView> {
  CatMood? _reaction;
  String? _line;
  String? _bubble;
  Timer? _timer;
  Timer? _rubTimer;
  bool _rubbing = false;
  double _tiltX = 0;
  double _tiltY = 0;
  double _pokeX = 0.5;
  double _pokeY = 0.5;
  double _pokeTarget = 0;
  bool _blush = false;
  Alignment _tapAlign = const Alignment(0, 0.25);
  bool _dropHover = false;

  @override
  void dispose() {
    _timer?.cancel();
    _rubTimer?.cancel();
    super.dispose();
  }

  /// Phản hồi ngắn (không hộp thoại, không thưởng).
  void _react(CatMood mood, String line, {String? bubble}) {
    final state = context.read<AppState>();
    if (state.haptics) HapticFeedback.selectionClick();
    if (state.petSound) SystemSound.play(SystemSoundType.click);
    _timer?.cancel();
    setState(() {
      _reaction = mood;
      _line = line;
      _bubble = bubble;
    });
    _timer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        setState(() {
          _reaction = null;
          _bubble = null;
        });
      }
    });
  }

  int _pets = 0;

  /// Câu thoại ngắn theo tính cách từng loài và khung giờ trong ngày.
  String _speciesSpeech(Pet pet, DateTime now) {
    final h = now.hour;
    final morning = h >= 5 && h < 11;
    final night = h >= 21 || h < 5;
    final pool = switch (pet.species) {
      'panda' => morning
          ? const ['Chào sáng mới! Làm đốt tre nhé~', 'Nắng sớm đẹp quá, cùng bắt đầu nào!']
          : night
              ? const ['Khuya rồi, ôm tre nghỉ ngơi nha~', 'Hôm nay bạn giỏi lắm, ngủ sớm nhé!']
              : const ['Gặm chút tre lấy sức làm tiếp nè!', 'Cứ từ tốn từng việc một nha!'],
      'dog' => morning
          ? const ['Gâu! Chào buổi sáng đầy năng lượng!', 'Hôm nay mình cùng hoàn thành thật vui nhé!']
          : night
              ? const ['Hôm nay vất vả rồi, mình canh giấc cho bạn!', 'Nghỉ tay thôi, mai mình lại đồng hành!']
              : const ['Bạn làm giỏi lắm, vẫy đuôi cổ vũ nè!', 'Đang đi đúng nhịp rồi đó!'],
      'rabbit' => morning
          ? const ['Nhún tai chào nắng sớm nha!', 'Bật nhịp nhẹ nhàng khởi đầu ngày mới!']
          : night
              ? const ['Mềm tai rồi nè, chúc bạn ngủ thật ngon~', 'Khép lại ngày êm dịu thôi nào!']
              : const ['Uống ngụm nước rồi làm tiếp nhé!', 'Nghe một nhịp êm cho đỡ mỏi nha!'],
      'fox' => morning
          ? const ['Chào sáng tinh mơ, bình tĩnh từng bước thôi.', 'Mọi việc lớn đều bắt đầu từ bước nhỏ.']
          : night
              ? const ['Đêm yên tĩnh quá, nghỉ ngơi cho lại sức nhé.', 'Cất gọn mọi lo toan hôm nay nào.']
              : const ['Giữ nhịp đều tay là bí quyết đấy.', 'Bạn đang xử lý gọn gàng lắm rồi!'],
      'capybara' => morning
          ? const ['Thong thả đón nắng sớm, đội quả quýt thật chill~', 'Không cần vội đâu, mọi chuyện sẽ ổn thôi.']
          : night
              ? const ['Tối nay ngâm mình thư giãn rồi ngủ sớm nha~', 'Hôm nay bạn đã rất bình tĩnh và giỏi lắm rồi.']
              : const ['Cứ từ tốn như Capy nhé, tặng bạn năng lượng êm dịu 🍊', 'Hít sâu một hơi rồi làm nhẹ nhàng thôi!'],
      'otter' => morning
          ? const ['Chào buổi sáng! Viên sỏi may mắn đang cổ vũ bạn nè!', 'Hôm nay mình cùng trôi êm đềm qua hết việc nhé!']
          : night
              ? const ['Ôm sỏi ngủ thôi nào, hôm nay bạn làm tốt lắm!', 'Chúc bạn một giấc ngủ thật sâu và bình yên~']
              : const ['Nắm tay nhau đi từng bước nhỏ nhé!', 'Bạn đang làm siêu cừ luôn đó!'],
      'owl' => morning
          ? const ['Chào sáng tinh mơ, cùng sắp xếp ngày thật rõ ràng nhé.', 'Mình đeo kính sẵn sàng đồng hành cùng bạn rồi!']
          : night
              ? const ['Gấp sổ lại thôi, đêm là để nghỉ ngơi thật tốt nhé.', 'Hôm nay đã thu hoạch được nhiều điều quý giá rồi.']
              : const ['Tập trung một chút nữa là xong gọn gàng ngay!', 'Mình đang ghi chép chăm chỉ cạnh bạn nè.'],
      _ => morning
          ? const ['Meo~ Vươn vai đón ngày mới nào.', 'Sáng nay trời đẹp, thong thả bắt đầu nhé.']
          : night
              ? const ['Meo~ Cuộn tròn đi ngủ sớm thôi nào.', 'Tối nay nghỉ ngơi thật êm nhé.']
              : const ['Cố thêm chút rồi cùng phơi nắng nha~', 'Mình ở ngay đây cạnh bạn nè.'],
    };
    return pool[_pets % pool.length];
  }

  /// Vuốt ve theo vùng cơ thể (đầu / bụng / chân): luôn miễn phí, không cộng gì.
  void _pet(Pet pet, {String zone = 'head'}) {
    final state = context.read<AppState>();
    if (zone == 'belly') {
      setState(() => _blush = false);
      _react(CatMood.happy, '${pet.name} cười khanh khách khi bị cù bụng!', bubble: 'Nhột quá đi~ hihi!');
      return;
    }
    if (zone == 'paws') {
      setState(() => _blush = false);
      _react(CatMood.happy, '${pet.name} giơ tay đập tay ăn mừng cùng bạn!', bubble: 'Đập tay nào! 🐾');
      return;
    }
    setState(() => _blush = true);
    final lines = switch (pet.species) {
      'panda' => const ['ôm đốt tre cười tít mắt.', 'dụi đầu vào tay bạn.', 'lăn một vòng tròn vo.', 'vẫy tay chào bạn.'],
      'dog' => const ['vẫy đuôi tít mù thích chí!', 'nghiêng đầu nhìn bạn rất chăm chú.', 'chạy vòng quanh mừng rỡ.', 'cọ mũi nhẹ vào tay bạn.'],
      'rabbit' => const ['nhún đôi tai dài thật dễ thương.', 'nhảy cẫng lên một cái nhỏ xíu.', 'rung mũi hít hà đầy tò mò.', 'nằm cuộn tròn sát bên bạn.'],
      'fox' => const ['vẫy chiếc đuôi bông mềm mượt.', 'vểnh tai nghe bạn kể chuyện.', 'cười tinh nghịch đầy năng lượng.', 'dụi má vào tay bạn thật ấm.'],
      'capybara' => const ['khẽ gật đầu làm quả quýt lắc lư đáng yêu.', 'nhắm mắt lim dim tận hưởng thật bình yên.', 'cười hiền khô khiến mọi mệt mỏi tan biến.', 'ngồi sát lại bên bạn thật ấm áp.'],
      'otter' => const ['đưa viên sỏi may mắn cho bạn xem!', 'vỗ đôi tay nhỏ xíu đầy phấn khích.', 'nghiêng đầu cười tít mắt siêu dễ thương.', 'lăn một vòng tròn thật vui vẻ.'],
      'owl' => const ['đẩy nhẹ gọng kính gật gù hài lòng.', 'vỗ đôi cánh bông mềm cổ vũ bạn.', 'chớp đôi mắt to tròn chăm chú lắng nghe.', 'kêu khẽ một tiếng dịu dàng đầy trìu mến.'],
      _ => const ['thích được vuốt ve lắm.', 'cọ nhẹ vào tay bạn.', 'kêu "meo" rất khẽ.', 'nheo mắt vui vẻ.'],
    };
    final speech = _speciesSpeech(pet, state.now);
    _react(CatMood.happy, '${pet.name} ${lines[_pets++ % lines.length]}', bubble: speech);
  }

  void _startRub(Pet pet) {
    final state = context.read<AppState>();
    _timer?.cancel();
    _rubTimer?.cancel();
    if (state.haptics) HapticFeedback.selectionClick();
    setState(() {
      _rubbing = true;
      _blush = true;
      _pokeTarget = 0.85;
      _reaction = CatMood.happy;
      _pets++;
      _line = '${pet.name} lim dim thích thú khi được xoa đầu~';
      _bubble = 'Êm quá đi~ ♥';
    });
    _rubTimer = Timer.periodic(const Duration(milliseconds: 420), (_) {
      if (!mounted || !_rubbing) return;
      if (state.haptics) HapticFeedback.selectionClick();
      setState(() => _pets++);
    });
  }

  void _stopRub(Pet pet) {
    _rubTimer?.cancel();
    if (!_rubbing && _tiltX == 0 && _tiltY == 0 && _pokeTarget == 0) return;
    setState(() {
      _rubbing = false;
      _tiltX = 0;
      _tiltY = 0;
      _pokeTarget = 0;
    });
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 1800), () {
      if (mounted) {
        setState(() {
          _reaction = null;
          _bubble = null;
          _blush = false;
        });
      }
    });
  }

  void _updatePetTilt(Offset local, double size) {
    final px = (local.dx / size).clamp(0.08, 0.92);
    final py = (local.dy / size).clamp(0.08, 0.92);
    final nx = (px * 2 - 1).clamp(-1.0, 1.0);
    final ny = (py * 2 - 1).clamp(-1.0, 1.0);
    if ((nx - _tiltX).abs() > 0.03 || (ny - _tiltY).abs() > 0.03 || (px - _pokeX).abs() > 0.03) {
      setState(() {
        _tiltX = nx;
        _tiltY = ny;
        _pokeX = px;
        _pokeY = py;
        _pokeTarget = 0.85;
      });
    }
  }

  void _onQuickCareDrop(Pet pet, ({String kind, String label}) item) {
    if (item.kind == 'play') {
      _react(
        CatMood.play,
        '${pet.name} vui vẻ chơi với ${item.label.toLowerCase()}!',
        bubble: 'Vui quá đi~',
      );
    } else {
      _react(
        CatMood.eat,
        '${pet.name} nhai ${item.label.toLowerCase()} ngon lành!',
        bubble: 'Ngon tuyệt~ ♥',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final pet = state.housePet;
    if (pet == null) return const AdoptView(species: 'panda');
    final c = state.companion;
    final isMain = state.pet?.id == pet.id && state.mainCharacter == 'pet';
    final adoptable = availableSpecies.where((s) => c.petOf(s.id) == null).toList();
    final celebrating = pet.stage > pet.stageSeen;
    final mood = _reaction ?? (celebrating ? CatMood.celebrate : _restMood(state.now));
    final p = pet.nextProgress;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
      children: [
        if (c.pets.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Wrap(spacing: Gap.sm, runSpacing: Gap.xs, children: [
              for (final p in c.pets)
                ChoiceChip(
                  avatar: ExcludeSemantics(child: CatView(pet: p, size: 24, animate: false)),
                  label: Text(p.name),
                  tooltip: '${p.kind.name} ${p.name}',
                  selected: p.id == pet.id,
                  onSelected: (_) => state.viewPet(p.id),
                ),
            ]),
          ),
        if (celebrating)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Material(
              color: context.colors.tertiaryContainer,
              borderRadius: BorderRadius.circular(Radii.lg),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.sm),
                child: Row(children: [
                  Icon(Icons.celebration_rounded, color: context.colors.onTertiaryContainer),
                  const SizedBox(width: Gap.sm),
                  Expanded(
                    child: Text('${pet.name} đã thành ${pet.stageName.toLowerCase()}! Cảm ơn bạn đã chăm chỉ.',
                        style: context.text.bodyMedium?.copyWith(color: context.colors.onTertiaryContainer)),
                  ),
                  TextButton(onPressed: state.markStageSeen, child: const Text('Tuyệt')),
                ]),
              ),
            ),
          ),
        // Căn phòng 3D ấm áp với thú cưng 3D Plush, Drag-to-Pet và thả thức ăn trực tiếp.
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.xl),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: PetRoomBackdrop(
              room: pet.room,
              plant: pet.plant,
              dark: dark,
              hour: state.now.hour,
              child: LayoutBuilder(builder: (context, box) {
                final size = math.min(box.maxHeight * .78, box.maxWidth * .62);
                return Stack(
                  children: [
                    Align(
                      alignment: const Alignment(0, .78),
                      child: DragTarget<({String kind, String label})>(
                        onWillAcceptWithDetails: (_) {
                          if (!_dropHover) setState(() => _dropHover = true);
                          return true;
                        },
                        onLeave: (_) {
                          if (_dropHover) setState(() => _dropHover = false);
                        },
                        onAcceptWithDetails: (det) {
                          setState(() => _dropHover = false);
                          _onQuickCareDrop(pet, det.data);
                        },
                        builder: (context, _, _) => AnimatedContainer(
                          duration: context.motion(const Duration(milliseconds: 180)),
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: _dropHover
                                ? Border.all(color: context.brand.mint, width: 2.5)
                                : null,
                            color: _dropHover ? context.brand.mint.withValues(alpha: .16) : null,
                          ),
                          child: GestureDetector(
                            onTapDown: (d) {
                              final px = (d.localPosition.dx / size).clamp(0.1, 0.9);
                              final py = (d.localPosition.dy / size).clamp(0.1, 0.9);
                              setState(() {
                                _pokeX = px;
                                _pokeY = py;
                                _pokeTarget = 0.72;
                              });
                            },
                            onTapCancel: () => setState(() => _pokeTarget = 0),
                            onTapUp: (d) {
                              final px = (d.localPosition.dx / size).clamp(0.1, 0.9);
                              final py = (d.localPosition.dy / size).clamp(0.1, 0.9);
                              final ax = (px * 2 - 1).clamp(-0.6, 0.6);
                              final ay = (py * 2 - 1).clamp(-0.4, 0.5);
                              final zone = py < 0.44 ? 'head' : (py < 0.78 ? 'belly' : 'paws');
                              setState(() {
                                _pokeX = px;
                                _pokeY = py;
                                _pokeTarget = 0;
                                _tapAlign = Alignment(ax * 0.55, 0.15 + ay * 0.45);
                              });
                              _pet(pet, zone: zone);
                            },
                            onPanStart: (d) {
                              _startRub(pet);
                              _updatePetTilt(d.localPosition, size);
                            },
                            onPanUpdate: (d) => _updatePetTilt(d.localPosition, size),
                            onPanEnd: (_) => _stopRub(pet),
                            onPanCancel: () => _stopRub(pet),
                            onLongPressStart: (d) {
                              _startRub(pet);
                              _updatePetTilt(d.localPosition, size);
                            },
                            onLongPressMoveUpdate: (d) => _updatePetTilt(d.localPosition, size),
                            onLongPressEnd: (_) => _stopRub(pet),
                            onLongPressCancel: () => _stopRub(pet),
                            child: Semantics(
                              button: true,
                              hint: 'Chạm, vuốt hoặc giữ để xoa đầu',
                              child: TweenAnimationBuilder<double>(
                                key: ValueKey('pet-bounce-$_pets'),
                                tween: Tween(begin: _pets == 0 ? 1.0 : (_rubbing ? 0.94 : 0.88), end: 1.0),
                                duration: context.motion(Motion.slow),
                                curve: Motion.bounce,
                                builder: (_, v, child) => Transform.scale(scale: v, child: child),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween(begin: 0.0, end: _pokeTarget),
                                  duration: context.motion(const Duration(milliseconds: 220)),
                                  curve: Curves.easeOutCubic,
                                  builder: (_, pokeVal, _) {
                                    final petWidget = CatView(
                                      pet: pet,
                                      mood: _dropHover ? CatMood.happy : mood,
                                      size: size,
                                      showToy: mood == CatMood.idle,
                                      tiltX: _tiltX,
                                      tiltY: _tiltY,
                                      isPetting: _rubbing,
                                      tapTick: _pets,
                                      pokeX: _pokeX,
                                      pokeY: _pokeY,
                                      pokeStrength: pokeVal,
                                      blush: _blush && (_rubbing || _reaction == CatMood.happy),
                                    );
                                    return pet.id == null
                                        ? petWidget
                                        : Hero(tag: 'pet-hero-${pet.id}', child: petWidget);
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Hạt tim & sao nhỏ bay lên mượt khi vuốt ve / xoa đầu / cho ăn (tôn trọng effectsOn).
                    if (_pets > 0 && (_reaction == CatMood.happy || _reaction == CatMood.eat || _reaction == CatMood.play) && context.effectsOn)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: TweenAnimationBuilder<double>(
                            key: ValueKey('pet-hearts-$_pets-${_reaction?.index}'),
                            tween: Tween(begin: 0.0, end: 1.0),
                            duration: const Duration(milliseconds: 780),
                            curve: Curves.easeOutCubic,
                            builder: (_, t, _) {
                              final op = (1.0 - t).clamp(0.0, 1.0);
                              return Stack(
                                children: [
                                  for (final (dx, dy0, icon, col, sc) in _speciesParticles(pet.species, _tapAlign))
                                    Align(
                                      alignment: Alignment(dx + (t - .5) * (dx - _tapAlign.x) * .65, dy0 - t * .34),
                                      child: Opacity(
                                        opacity: op,
                                        child: Transform.scale(
                                          scale: .7 + t * .45,
                                          child: Icon(icon, size: sc, color: col),
                                        ),
                                      ),
                                    ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    // Nhãn trạng thái kính mờ gọn ở góc trên trái phòng 3D (ẩn khi có bóng thoại).
                    if (_bubble == null)
                      Positioned(
                        top: Gap.sm,
                        left: Gap.sm,
                        child: IgnorePointer(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            decoration: BoxDecoration(
                              color: context.colors.surfaceContainerLowest.withValues(alpha: dark ? .68 : .82),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: dark ? .14 : .65),
                              ),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(
                                switch (mood) {
                                  CatMood.sleep => Icons.nightlight_round,
                                  CatMood.happy || CatMood.celebrate => Icons.auto_awesome_rounded,
                                  CatMood.play => Icons.sports_baseball_rounded,
                                  CatMood.eat => Icons.eco_rounded,
                                  _ => Icons.home_rounded,
                                },
                                size: 13,
                                color: context.colors.primary,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                itemById(pet.room)?.name ?? 'Phòng ấm',
                                style: context.text.labelSmall?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ]),
                          ),
                        ),
                      ),
                    // Bong bóng thoại theo tính cách loài & khung giờ.
                    if (_bubble != null)
                      Positioned(
                        top: Gap.sm,
                        left: Gap.md,
                        right: Gap.md,
                        child: IgnorePointer(
                          child: Center(
                            child: AnimatedSwitcher(
                              duration: context.motion(const Duration(milliseconds: 220)),
                              child: Container(
                                key: ValueKey(_bubble),
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: context.colors.surfaceContainerLowest.withValues(alpha: dark ? .88 : .94),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: context.colors.primary.withValues(alpha: .25)),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: dark ? .22 : .08),
                                      blurRadius: 10,
                                      offset: const Offset(0, 3),
                                    ),
                                  ],
                                ),
                                child: Text(
                                  _bubble!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              }),
            ),
          ),
        ),
        // Dải kéo-thả tương tác nhanh: kéo món ăn hoặc đồ chơi thả thẳng vào bé (chạm cũng dùng được).
        Padding(
          padding: const EdgeInsets.only(top: Gap.xs),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in [
                    (kind: 'food', label: freeFoodsFor(pet.species).first.$2, icon: Icons.eco_rounded),
                    (kind: 'food', label: freeFoodsFor(pet.species)[1].$2, icon: Icons.bakery_dining_rounded),
                    (kind: 'play', label: itemById(pet.toy)?.name ?? 'Đồ chơi', icon: Icons.sports_baseball_rounded),
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: Gap.xs),
                      child: Draggable<({String kind, String label})>(
                        data: (kind: item.kind, label: item.label),
                        feedback: Material(
                          color: Colors.transparent,
                          child: Chip(
                            avatar: Icon(item.icon, size: 16, color: context.colors.primary),
                            label: Text(item.label),
                            elevation: 6,
                          ),
                        ),
                        childWhenDragging: Opacity(
                          opacity: .4,
                          child: Chip(
                            avatar: Icon(item.icon, size: 16),
                            label: Text(item.label),
                          ),
                        ),
                        child: ActionChip(
                          avatar: Icon(item.icon, size: 16, color: context.colors.primary),
                          label: Text(item.label),
                          tooltip: 'Kéo thả vào ${pet.name} hoặc chạm để tặng ${item.label.toLowerCase()}',
                          onPressed: () => _onQuickCareDrop(pet, (kind: item.kind, label: item.label)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gap.xs),
            child: Center(
              child: AnimatedSwitcher(
                duration: context.motion(const Duration(milliseconds: 250)),
                child: Text(
                  _reaction != null && _line != null ? _line! : 'Chạm, vuốt hoặc giữ để xoa đầu ${pet.name}.',
                  key: ValueKey(_reaction != null ? _line : 'hint'),
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall?.copyWith(color: context.status.subtle),
                ),
              ),
            ),
          ),
        ),
        // Tên, giai đoạn và tiến độ.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(pet.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              Text('${pet.stageName} · về nhà ngày ${_date(pet.adoptedAt)}',
                  style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
            ]),
          ),
          IconButton(
            tooltip: 'Đổi tên hoặc màu lông',
            icon: const Icon(Icons.edit_rounded),
            onPressed: () => showPetLookSheet(context),
          ),
        ]),
        if (c.pets.length > 1 || state.mainCharacter != 'pet')
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.xs),
            child: isMain
                ? Row(children: [
                    Icon(Icons.star_rounded, size: 18, color: context.colors.primary),
                    const SizedBox(width: Gap.xs),
                    Expanded(child: Text('Nhân vật chính trên Hôm nay và Tập trung', style: context.text.bodySmall)),
                  ])
                : Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => state.setMainPet(pet.id!),
                      icon: const Icon(Icons.star_outline_rounded),
                      label: Text('Chọn ${pet.name} làm nhân vật chính'),
                    ),
                  ),
          ),
        const SizedBox(height: Gap.sm),
        Semantics(
          label: pet.grownUp ? 'Đã trưởng thành' : 'Tiến độ ${p.have} trên ${p.need} điểm',
          excludeSemantics: true,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(value: p.ratio, minHeight: 10),
          ),
        ),
        const SizedBox(height: Gap.xs),
        Text(
          pet.grownUp
              ? 'Đã trưởng thành · ${pet.growth} điểm phát triển. ${pet.name} vẫn ở bên bạn và tiếp tục mở khoá đồ mới.'
              : '${p.have}/${p.need} điểm · còn ${p.need - p.have} điểm để thành ${pet.kind.stageNames[pet.stage + 1].toLowerCase()}',
          style: context.text.bodySmall?.copyWith(color: context.status.subtle),
        ),
        const SizedBox(height: Gap.md),
        _ActionBar(
          actions: [
            (Icons.sports_baseball_rounded, 'Chơi', () => _play(pet)),
            if (pet.species != 'cat')
              (Icons.eco_rounded, 'Cho ăn', () => _freeFood(pet))
            else
              (Icons.set_meal_rounded, 'Món thưởng', () => _treats(pet)),
            (Icons.checkroom_rounded, 'Trang phục', () => _pick(ItemCategory.accessory)),
            (Icons.chair_rounded, 'Trang trí', () => _pick(ItemCategory.room)),
          ],
        ),
        const SizedBox(height: Gap.sm),
        OutlinedButton.icon(
          onPressed: widget.onOpenCollection,
          icon: const Icon(Icons.inventory_2_rounded),
          label: Text('Bộ sưu tập · ${shopItems.where((i) => i.fits(pet.species) && c.owns(i)).length}/${shopItems.where((i) => i.fits(pet.species)).length}'),
        ),
        const SizedBox(height: Gap.md),
        // Bưu thiếp lời nhắn hôm nay theo tính cách riêng của từng loài.
        Container(
          padding: const EdgeInsets.all(Gap.md),
          decoration: BoxDecoration(
            color: context.colors.primaryContainer.withValues(alpha: dark ? .28 : .35),
            borderRadius: BorderRadius.circular(Radii.lg),
            border: Border.all(color: context.colors.primary.withValues(alpha: dark ? .25 : .18)),
          ),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(Icons.mail_outline_rounded, size: 20, color: context.colors.primary),
            const SizedBox(width: Gap.sm),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Lời nhắn hôm nay của ${pet.name}',
                    style: context.text.labelLarge?.copyWith(color: context.colors.primary, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  dailyPostcardLine(
                    pet,
                    done: state.todayProgress.done,
                    hour: state.now.hour,
                    focusMin: state.focusSessions
                        .where((s) =>
                            !s.isBreak &&
                            s.endedAt.year == state.now.year &&
                            s.endedAt.month == state.now.month &&
                            s.endedAt.day == state.now.day)
                        .fold<int>(0, (sum, s) => sum + (s.actualSec ~/ 60)),
                  ),
                  style: context.text.bodySmall,
                ),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: Gap.lg),
        Text('Kỷ niệm', style: context.text.titleMedium),
        const SizedBox(height: Gap.xs),
        for (final m in (c.allMilestones[pet.id] ?? const <PetMilestone>[]).reversed)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(m.kind == 'adopted' ? Icons.home_rounded : Icons.auto_awesome_rounded, color: context.colors.primary),
            title: Text(m.labelFor(pet.kind)),
            trailing: Text(_date(m.at), style: context.text.bodySmall),
          ),
        const SizedBox(height: Gap.sm),
        Text('${pet.name} không bao giờ đói, ốm hay bỏ đi khi bạn vắng nhà. Vuốt ve và chơi luôn miễn phí; chơi và cho ăn không cộng Hạt nắng.',
            style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
        if (adoptable.isNotEmpty) ...[
          const SizedBox(height: Gap.md),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => Scaffold(
                appBar: AppBar(title: Text(adoptable.length == 1 ? 'Nuôi thêm ${adoptable.first.name.toLowerCase()}' : 'Đón thêm bạn mới')),
                body: SafeArea(
                  top: false,
                  child: AdoptView(
                    species: adoptable.first.id,
                    popAfter: true,
                    choices: adoptable,
                  ),
                ),
              ),
            )),
            icon: const Icon(Icons.add_rounded),
            label: Text(adoptable.length == 1
                ? 'Nuôi thêm một bé ${adoptable.first.name.toLowerCase()}'
                : 'Đón thêm bạn mới (${adoptable.length} loài)'),
          ),
        ],
      ],
    );
  }

  CatMood _restMood(DateTime now) => now.hour >= 22 || now.hour < 6 ? CatMood.sleep : CatMood.idle;

  Future<void> _play(Pet pet) async {
    final state = context.read<AppState>();
    final toys = shopItems.where((i) => i.category == ItemCategory.toy && state.companion.owns(i)).toList();
    if (toys.length > 1) {
      final picked = await _chooseItem(context, ItemCategory.toy, title: 'Chơi với đồ chơi nào?');
      if (picked == null || !mounted) return;
      if (picked != pet.toy) await state.equip(ItemCategory.toy, picked);
    }
    if (!mounted) return;
    final toy = itemById(state.housePet?.toy ?? pet.toy);
    final verb = switch (toy?.id) {
      'toy_ball' => 'đang lăn ${toy!.name.toLowerCase()}',
      'toy_swing' => 'đang đu dây tre',
      _ => 'đang chơi với ${toy?.name.toLowerCase() ?? 'đồ chơi'}',
    };
    _react(CatMood.play, '${pet.name} $verb.');
  }

  /// Món ăn miễn phí theo loài (gấu trúc, cún, thỏ, cáo): không tiêu hao, không cộng gì.
  Future<void> _freeFood(Pet pet) async {
    final foods = freeFoodsFor(pet.species);
    final picked = await showModalBottomSheet<(String, String)>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Gap.lg), children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.page),
            child: Text('Cho ${pet.name} ăn', style: ctx.text.titleLarge),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gap.page, Gap.xs, Gap.page, Gap.sm),
            child: Text('Luôn miễn phí, không cộng Hạt nắng.', style: ctx.text.bodySmall?.copyWith(color: ctx.status.subtle)),
          ),
          for (final f in foods)
            ListTile(
              minTileHeight: 56,
              leading: Icon(switch (f.$1) {
                'food_apple' => Icons.apple_rounded,
                'food_cake' => Icons.cake_rounded,
                'food_bone' => Icons.pets_rounded,
                'food_berry' => Icons.local_florist_rounded,
                _ => Icons.eco_rounded,
              }, color: ctx.colors.primary),
              title: Text(f.$2),
              onTap: () => Navigator.pop(ctx, f),
            ),
        ]),
      ),
    );
    if (picked == null || !mounted) return;
    _react(CatMood.eat, '${pet.name} nhai ${picked.$2.toLowerCase()} ngon lành.');
  }

  Future<void> _treats(Pet pet) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final picked = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      showDragHandle: true,
      builder: (ctx) {
        final c = ctx.watch<AppState>().companion;
        final treats = shopItems.where((i) => i.category == ItemCategory.treat).toList();
        return SafeArea(
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.only(bottom: Gap.lg), children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gap.page),
              child: Text('Món thưởng', style: ctx.text.titleLarge),
            ),
            for (final t in treats)
              ListTile(
                leading: ItemArt(t, size: 40),
                title: Text(t.name),
                subtitle: Text(c.qty(t.id) == 0 ? 'Hết rồi · mua trong Bộ sưu tập' : 'Còn ${c.qty(t.id)}'),
                trailing: FilledButton.tonal(
                  onPressed: c.qty(t.id) == 0 ? null : () => Navigator.pop(ctx, t.id),
                  child: const Text('Cho ăn'),
                ),
              ),
          ]),
        );
      },
    );
    if (picked == null || !mounted) return;
    try {
      final r = await state.feed(picked);
      if (r == ShopResult.ok) {
        _react(CatMood.eat, '${pet.name} ăn ${itemById(picked)!.name.toLowerCase()} ngon lành.');
      } else {
        showMessage(messenger, 'Món này đã hết. Có thể mua thêm trong Bộ sưu tập.');
      }
    } catch (e) {
      showMessage(messenger, friendlyError('cho ăn', e), error: true);
    }
  }

  Future<void> _pick(ItemCategory category) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    final picked = await _chooseItem(context, category,
        title: category == ItemCategory.accessory ? 'Trang phục' : 'Trang trí phòng', allowNone: category == ItemCategory.accessory);
    if (picked == null || !mounted) return;
    final item = itemById(picked);
    final cat = item?.category ?? category;
    try {
      final r = await state.equip(cat, picked);
      if (r != ShopResult.ok) showMessage(messenger, 'Chưa dùng được món này.', error: true);
    } catch (e) {
      showMessage(messenger, friendlyError('lưu', e), error: true);
    }
  }
}

String _date(DateTime d) => '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Bảng chọn đồ đã sở hữu cho một ô. Trả về mã vật phẩm, '' (tháo ra) hoặc null.
/// Ô Trang trí gồm cả phòng và chậu cây.
Future<String?> _chooseItem(BuildContext context, ItemCategory category, {required String title, bool allowNone = false}) {
  final appState = context.read<AppState>();
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: context.sheetMotion,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) {
      final state = ctx.watch<AppState>();
      final c = state.companion;
      final pet = state.housePet!;
      final cats = category == ItemCategory.room ? [ItemCategory.room, ItemCategory.plant] : [category];
      String inUse(ItemCategory k) => switch (k) {
            ItemCategory.accessory => pet.accessory,
            ItemCategory.toy => pet.toy,
            ItemCategory.room => pet.room,
            ItemCategory.plant => pet.plant,
            ItemCategory.treat => '',
          };
      return SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg), children: [
            Text(title, style: ctx.text.titleLarge),
            for (final k in cats) ...[
              if (cats.length > 1) Padding(padding: const EdgeInsets.only(top: Gap.md), child: Text(k.label, style: ctx.text.titleSmall)),
              const SizedBox(height: Gap.sm),
              Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
                if (allowNone || k == ItemCategory.plant)
                  _ChoiceTile(
                    label: 'Không dùng',
                    selected: inUse(k).isEmpty,
                    onTap: () => Navigator.pop(ctx, k == ItemCategory.plant ? 'plant:' : ''),
                    child: Icon(Icons.block_rounded, color: ctx.status.subtle),
                  ),
                for (final i in shopItems.where((i) => i.category == k && i.fits(pet.species) && c.owns(i)))
                  _ChoiceTile(
                    label: i.name,
                    selected: inUse(k) == i.id,
                    onTap: () => Navigator.pop(ctx, i.id),
                    child: _shopPreview(ctx, i, 46),
                  ),
              ]),
            ],
            const SizedBox(height: Gap.md),
            Text('Thêm đồ mới trong Bộ sưu tập bằng Hạt nắng.', style: ctx.text.bodySmall?.copyWith(color: ctx.status.subtle)),
          ]),
        ),
      );
    },
  ).then((v) {
    if (v == 'plant:') {
      appState.equip(ItemCategory.plant, '');
      return null;
    }
    return v;
  });
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.label, required this.selected, required this.onTap, required this.child});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: selected ? context.colors.primaryContainer : context.colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.md),
            side: BorderSide(
              color: selected
                  ? context.colors.primary.withValues(alpha: .55)
                  : context.colors.outlineVariant.withValues(alpha: context.isDark ? .38 : .52),
              width: selected ? 1.5 : 1.0,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 96,
              child: Padding(
                padding: const EdgeInsets.all(Gap.sm),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(height: 48, child: Center(child: child)),
                  const SizedBox(height: Gap.xs),
                  Text(label, textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall),
                ]),
              ),
            ),
          ),
        ),
      );
}

/// Thanh thao tác Soft Bento: 4 nút ngang với huy hiệu tròn pastel; màn hẹp / chữ lớn xếp 2 × 2.
class _ActionBar extends StatelessWidget {
  const _ActionBar({required this.actions});
  final List<(IconData, String, VoidCallback)> actions;
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final dark = context.isDark;
    final accents = [
      context.brand.mint,
      const Color(0xFFF5A623),
      colors.primary,
      context.brand.accent,
    ];
    return LayoutBuilder(builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      final perRow = box.maxWidth / 4 < 84 * scale ? 2 : 4;
      Widget button(int idx, (IconData, String, VoidCallback) a) {
        final tone = accents[idx % accents.length];
        return Material(
          color: dark ? colors.surfaceContainerLow : colors.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg),
            side: BorderSide(color: colors.outlineVariant.withValues(alpha: dark ? .38 : .52)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: a.$3,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 74),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: Gap.xs, vertical: Gap.sm + 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: tone.withValues(alpha: dark ? .20 : .14),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(a.$1, size: 19, color: tone),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      a.$2,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final rows = <Widget>[];
      for (var i = 0; i < actions.length; i += perRow) {
        final chunk = actions.sublist(i, math.min(i + perRow, actions.length));
        rows.add(IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var j = 0; j < chunk.length; j++) ...[
              if (j > 0) const SizedBox(width: Gap.sm),
              Expanded(child: button(i + j, chunk[j])),
            ],
          ]),
        ));
      }
      return Column(children: [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: Gap.sm), rows[i]],
      ]);
    });
  }
}

/// Nhận nuôi: đặt tên, chọn màu lông.
class AdoptView extends StatefulWidget {
  const AdoptView({super.key, this.species = 'panda', this.popAfter = false, this.choices});
  /// Loài gợi ý: gấu trúc cho người dùng mới.
  final String species;
  final bool popAfter;
  final List<PetSpecies>? choices;
  @override
  State<AdoptView> createState() => _AdoptViewState();
}

String _defaultPetName(String species) => switch (species) {
      'panda' => 'Tròn',
      'dog' => 'Bông',
      'rabbit' => 'Mít',
      'fox' => 'Cáo nhỏ',
      'capybara' => 'Cam',
      'otter' => 'Sỏi',
      'owl' => 'Minh',
      _ => 'Mochi',
    };

const _defaultPetNames = {'Tròn', 'Mochi', 'Bông', 'Mít', 'Cáo nhỏ', 'Cam', 'Sỏi', 'Minh'};

class _AdoptViewState extends State<AdoptView> {
  late String _species = widget.species;
  late final _name = TextEditingController(text: _defaultPetName(_species));
  late String _coat = coatsFor(_species).first.id;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _adopt() async {
    final clean = cleanPetName(_name.text);
    if (clean == null) {
      setState(() => _error = 'Đặt một cái tên từ 1 đến $petNameMax ký tự nhé.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final state = context.read<AppState>();
    try {
      await state.adoptPet(clean, _coat, species: _species, makeMain: state.companion.pets.isEmpty);
      showMessage(messenger, _species == 'cat' ? '$clean đã về nhà! Bé có sẵn 3 bánh cá để thử cho ăn.' : '$clean đã về nhà rồi!');
      if (widget.popAfter) nav.pop();
    } catch (e) {
      if (mounted) setState(() => _saving = false);
      showMessage(messenger, friendlyError('nhận nuôi', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final sp = speciesById(_species)!;
    final preview = Pet(species: _species, name: _name.text.trim().isEmpty ? sp.name : _name.text.trim(), coat: _coat, adoptedAt: state.now);
    final options = widget.choices ?? availableSpecies;
    final canSwitch = options.length > 1 && (widget.choices != null || (!widget.popAfter && state.companion.pets.isEmpty));
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.md, Gap.page, Gap.xl),
      children: [
        if (canSwitch) ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: Gap.sm,
            runSpacing: Gap.xs,
            children: [
              for (final s in options)
                ChoiceChip(
                  avatar: ExcludeSemantics(
                    child: CatView(
                      pet: Pet(species: s.id, name: s.name, coat: coatsFor(s.id).first.id, adoptedAt: state.now),
                      size: 24,
                      animate: false,
                    ),
                  ),
                  label: Text(s.name),
                  selected: _species == s.id,
                  onSelected: (_) => setState(() {
                    _species = s.id;
                    _coat = coatsFor(_species).first.id;
                    if (_defaultPetNames.contains(_name.text)) _name.text = _defaultPetName(_species);
                  }),
                ),
            ],
          ),
          const SizedBox(height: Gap.md),
        ],
        Center(child: CatView(pet: preview, size: 150, mood: CatMood.happy)),
        const SizedBox(height: Gap.sm),
        Text('Đón một bé ${sp.name.toLowerCase()} về nhà',
            textAlign: TextAlign.center, style: context.text.titleLarge),
        const SizedBox(height: Gap.xs),
        Text(
            'Bé lớn lên từ ${sp.stageNames[0].toLowerCase()} thành ${sp.stageNames[2].toLowerCase()} nhờ việc bạn hoàn thành, thói quen và phút tập trung.',
            textAlign: TextAlign.center,
            style: context.text.bodyMedium?.copyWith(color: context.status.subtle)),
        const SizedBox(height: Gap.lg),
        TextField(
          controller: _name,
          maxLength: petNameMax,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(labelText: 'Tên bé', errorText: _error),
          onChanged: (_) => setState(() => _error = null),
          onSubmitted: (_) => _adopt(),
        ),
        const SizedBox(height: Gap.sm),
        Text('Màu lông', style: context.text.titleSmall),
        const SizedBox(height: Gap.sm),
        CoatPicker(species: _species, selected: _coat, onChanged: (c) => setState(() => _coat = c)),
        const SizedBox(height: Gap.lg),
        FilledButton.icon(
          onPressed: _saving ? null : _adopt,
          icon: const Icon(Icons.pets_rounded),
          label: Text(_saving ? 'Đang đón bé…' : 'Đón bé về nhà'),
        ),
        const SizedBox(height: Gap.sm),
        Text('Đổi tên và màu lông được về sau mà không mất tiến độ.',
            textAlign: TextAlign.center, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
      ],
    );
  }
}

class CoatPicker extends StatelessWidget {
  const CoatPicker({super.key, this.species = 'cat', required this.selected, required this.onChanged});
  final String species;
  final String selected;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
        for (final c in coatsFor(species))
          ChoiceChip(
            avatar: CircleAvatar(
              radius: 9,
              backgroundColor: Color(c.base),
              child: c.patch == null ? null : CircleAvatar(radius: 4, backgroundColor: Color(c.patch!)),
            ),
            label: Text(c.name),
            selected: selected == c.id,
            onSelected: (_) => onChanged(c.id),
          ),
      ]);
}

/// Đổi tên / màu lông (không mất tiến độ).
Future<void> showPetLookSheet(BuildContext context) => showModalBottomSheet(
      context: context,
      sheetAnimationStyle: context.sheetMotion,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _PetLookSheet(),
    );

class _PetLookSheet extends StatefulWidget {
  const _PetLookSheet();
  @override
  State<_PetLookSheet> createState() => _PetLookSheetState();
}

class _PetLookSheetState extends State<_PetLookSheet> {
  late final AppState _state = context.read<AppState>();
  late final Pet? _pet = _state.housePet;
  late final _name = TextEditingController(text: _pet?.name ?? '');
  late String _coat = _pet?.coat ?? 'cam';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final clean = cleanPetName(_name.text);
    if (clean == null) {
      setState(() => _error = 'Tên cần từ 1 đến $petNameMax ký tự.');
      return;
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await _state.updatePetLook(name: clean, coat: _coat);
      nav.pop();
      showMessage(messenger, 'Đã lưu. Tiến độ của bé giữ nguyên.');
    } catch (e) {
      showMessage(messenger, friendlyError('lưu', e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pet = _pet;
    if (pet == null) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(Gap.page, 0, Gap.page, Gap.lg), children: [
          Row(children: [
            CatView(pet: pet.copyWith(coat: _coat), size: 72, animate: false),
            const SizedBox(width: Gap.md),
            Expanded(child: Text('Tên và màu lông', style: context.text.titleLarge)),
          ]),
          const SizedBox(height: Gap.md),
          TextField(
            controller: _name,
            maxLength: petNameMax,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(labelText: 'Tên bé', errorText: _error),
            onChanged: (_) => setState(() => _error = null),
          ),
          CoatPicker(species: pet.species, selected: _coat, onChanged: (c) => setState(() => _coat = c)),
          const SizedBox(height: Gap.lg),
          FilledButton(onPressed: _save, child: const Text('Lưu')),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bộ sưu tập
// ---------------------------------------------------------------------------

/// Bộ sưu tập và cửa hàng nhỏ: mỗi món có giá, điều kiện mở khoá, trạng thái
/// Mua / Đã sở hữu / Đang dùng.
class CollectionView extends StatelessWidget {
  const CollectionView({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final c = state.companion;
    final species = state.housePet?.species ?? 'panda';
    return ListView(
      padding: const EdgeInsets.fromLTRB(Gap.page, Gap.sm, Gap.page, Gap.xl),
      children: [
        if (c.pets.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: Gap.sm),
            child: Wrap(spacing: Gap.sm, children: [
              for (final p in c.pets)
                ChoiceChip(label: Text('Đồ cho ${p.name}'), selected: p.id == state.housePet?.id, onSelected: (_) => state.viewPet(p.id)),
            ]),
          ),
        Material(
          color: context.colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Radii.lg),
            side: BorderSide(color: context.colors.outlineVariant.withValues(alpha: context.isDark ? .34 : .5)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const SeedIcon(size: 32),
            title: Text('${c.balance} Hạt nắng'),
            subtitle: Text('Hôm nay nhận ${c.seedsToday} · chạm để xem cách nhận'),
            onTap: () => showRewardRules(context),
          ),
        ),
        for (final k in ItemCategory.values.where((k) => k != ItemCategory.treat || species == 'cat')) ...[
          Padding(
            padding: const EdgeInsets.only(top: Gap.lg, bottom: Gap.sm),
            child: Text(k.label, style: context.text.titleMedium),
          ),
          LayoutBuilder(builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final cols = (box.maxWidth / (150 * math.max(1.0, scale * .8))).floor().clamp(1, 4);
            final w = (box.maxWidth - Gap.sm * (cols - 1)) / cols;
            return Wrap(spacing: Gap.sm, runSpacing: Gap.sm, children: [
              for (final i in shopItems.where((i) => i.category == k && i.fits(species) && (k != ItemCategory.treat || species == 'cat')))
                SizedBox(width: w, child: ItemCard(item: i)),
            ]);
          }),
        ],
      ],
    );
  }
}

class ItemCard extends StatelessWidget {
  const ItemCard({super.key, required this.item});
  final ShopItem item;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final c = state.companion;
    final pet = state.housePet;
    final owned = c.owns(item);
    final stage = pet?.stage ?? 0;
    final locked = !owned && item.minStage > stage;
    final inUse = pet != null &&
        switch (item.category) {
          ItemCategory.accessory => pet.accessory == item.id,
          ItemCategory.toy => pet.toy == item.id,
          ItemCategory.room => pet.room == item.id,
          ItemCategory.plant => pet.plant == item.id,
          ItemCategory.treat => false,
        };
    final busy = state.isBuying(item.id);
    final String status;
    if (item.consumable) {
      status = 'Còn ${c.qty(item.id)}';
    } else if (inUse) {
      status = 'Đang dùng';
    } else if (owned) {
      status = item.free ? 'Có sẵn' : 'Đã sở hữu';
    } else if (locked) {
      status = 'Mở khi ${(pet?.kind ?? petSpecies.first).stageNames[item.minStage].toLowerCase()}';
    } else {
      status = '${item.price} Hạt nắng';
    }
    Widget button;
    if (item.consumable || (!owned && !locked)) {
      final short = c.balance < item.price;
      button = FilledButton(
        onPressed: busy || short || locked ? null : () => _buy(context),
        child: FittedBox(child: Text(short ? 'Thiếu ${item.price - c.balance}' : 'Mua · ${item.price}')),
      );
    } else if (locked) {
      button = const OutlinedButton(onPressed: null, child: Icon(Icons.lock_rounded, size: 18));
    } else if (inUse) {
      final removable = item.category == ItemCategory.accessory || item.category == ItemCategory.plant;
      button = FilledButton.tonal(
        onPressed: removable ? () => state.equip(item.category, '') : null,
        child: FittedBox(child: Text(removable ? 'Tháo ra' : 'Đang dùng')),
      );
    } else {
      button = OutlinedButton(
        onPressed: pet == null ? null : () => state.equip(item.category, item.id),
        child: const FittedBox(child: Text('Dùng')),
      );
    }
    return Semantics(
      container: true,
      label: '${item.name}, $status',
      child: Container(
        padding: const EdgeInsets.all(Gap.sm),
        decoration: BoxDecoration(
          color: inUse ? context.colors.primaryContainer.withValues(alpha: .6) : context.colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.lg),
          border: Border.all(
            color: inUse
                ? context.colors.primary.withValues(alpha: .42)
                : context.colors.outlineVariant.withValues(alpha: context.isDark ? .34 : .5),
          ),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(height: 64, child: Center(child: Opacity(opacity: locked ? .45 : 1, child: _shopPreview(context, item, 60)))),
          const SizedBox(height: Gap.xs),
          ExcludeSemantics(
              child: Text(item.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.titleSmall)),
          ExcludeSemantics(
            child: Row(children: [
              if (!owned && !locked && !item.consumable) ...[const SeedIcon(size: 14), const SizedBox(width: 2)],
              Expanded(
                child: Text(status,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
              ),
            ]),
          ),
          const SizedBox(height: Gap.xs),
          button,
        ]),
      ),
    );
  }

  Future<void> _buy(BuildContext context) async {
    final state = context.read<AppState>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      final r = await state.buyItem(item);
      if (r == null) return; // Đang xử lý lần bấm trước.
      final left = state.companion.balance;
      switch (r) {
        case ShopResult.ok:
          final canUse = !item.consumable && state.housePet != null;
          showMessage(messenger, 'Đã mua ${item.name}. Còn $left Hạt nắng.',
              action: canUse ? SnackBarAction(label: 'Dùng ngay', onPressed: () => state.equip(item.category, item.id)) : null);
        case ShopResult.alreadyOwned:
          showMessage(messenger, 'Bạn đã có ${item.name} rồi.');
        case ShopResult.notEnough:
          showMessage(messenger, 'Chưa đủ Hạt nắng. Không có gì bị trừ.');
        case ShopResult.locked:
          showMessage(messenger, 'Món này mở khi bé lớn hơn.');
        default:
          showMessage(messenger, 'Chưa mua được món này.', error: true);
      }
    } catch (e) {
      showMessage(messenger, friendlyError('mua', e), error: true);
    }
  }
}

// ---------------------------------------------------------------------------
// Bản xem trước nhỏ gọn (Hôm nay)
// ---------------------------------------------------------------------------

/// Thẻ nhỏ trên Hôm nay: nhân vật, tiến độ, Hạt nắng. Chạm để mở Góc đồng hành.
class CompanionPreview extends StatelessWidget {
  const CompanionPreview({super.key, this.onHide});
  final VoidCallback? onHide;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (!state.cornerVisible || state.companionMode == 'later') return const SizedBox.shrink();
    final colors = context.colors;
    if (!state.companionChosen) {
      return Padding(
        padding: const EdgeInsets.only(top: Gap.md),
        child: Material(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(Radii.lg),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Gap.md, Gap.sm, Gap.xs, Gap.sm),
            child: Row(children: [
              const Mam(mood: Mood.wave, size: 44),
              const SizedBox(width: Gap.sm),
              Expanded(child: Text('Trồng cây hay nuôi gấu trúc cùng bạn?', style: context.text.bodyMedium)),
              TextButton(onPressed: () => openCompanionCorner(context), child: const Text('Chọn')),
              if (onHide != null) IconButton(tooltip: 'Ẩn khỏi Hôm nay', icon: const Icon(Icons.close_rounded), onPressed: onHide),
            ]),
          ),
        ),
      );
    }
    final pet = state.showPet ? state.pet : null;
    final plant = state.currentPlant;
    final String title;
    final String sub;
    final double ratio;
    Widget art;
    if (pet != null) {
      final p = pet.nextProgress;
      title = '${pet.name} · ${pet.stageName}';
      sub = pet.grownUp ? 'Đã trưởng thành' : '${p.have}/${p.need} điểm phát triển';
      ratio = p.ratio;
      art = CatView(pet: pet, size: 44, animate: false);
    } else if (state.showPet) {
      title = 'Một bé gấu trúc đang chờ bạn';
      sub = 'Chạm để đặt tên và đón bé về';
      ratio = 0;
      art = CatView(pet: Pet(species: 'panda', name: 'Gấu trúc', coat: 'p_classic', adoptedAt: state.now), size: 44, animate: false, semanticLabel: '');
    } else {
      final grown = plant?.grownMin ?? 0;
      final goal = plant?.goalMin ?? plantGoalMinutes;
      title = plantKind(plant?.kind ?? state.gardenKind).name;
      sub = '$grown/$goal phút tập trung';
      ratio = (grown / goal).clamp(0.0, 1.0);
      art = Plant(kind: plant?.kind ?? state.gardenKind, growth: ratio, size: 44);
    }
    return Padding(
      padding: const EdgeInsets.only(top: Gap.md),
      child: Material(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(Radii.lg),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => openCompanionCorner(context, tab: pet != null || state.showPet ? CornerTab.pet : CornerTab.garden),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Gap.md, vertical: Gap.sm),
            child: Row(children: [
              art,
              const SizedBox(width: Gap.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.titleSmall),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(value: ratio, minHeight: 6, semanticsLabel: sub),
                  ),
                  const SizedBox(height: 2),
                  Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: context.text.bodySmall?.copyWith(color: context.status.subtle)),
                ]),
              ),
              const SizedBox(width: Gap.sm),
              ExcludeSemantics(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const SeedIcon(size: 18),
                  const SizedBox(width: 2),
                  Text('${state.companion.balance}', style: context.text.titleSmall),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Câu ngắn về phần thưởng cho thông báo hoàn thành (không lặp lời giới hạn).
String? rewardNote(AppState state, RewardGrant g, RewardSource source) {
  if (g.seeds > 0) {
    final grow = g.growth > 0 && state.pet != null ? ', ${state.pet!.name} +${g.growth} điểm' : '';
    final stage = g.newStage != null && state.pet != null ? ' ${state.pet!.name} vừa lớn thêm!' : '';
    return '+${g.seeds} Hạt nắng$grow.$stage';
  }
  if (g.capped && state.noteCapOnce(source)) {
    return 'Hôm nay đã đủ Hạt nắng từ nguồn này; mọi thứ vẫn được ghi lại.';
  }
  return null;
}

/// Ảnh xem trước vật phẩm: phòng có bản 3D thật sẽ hiện ảnh thu nhỏ bo góc từ `assets/rooms_3d/`.
Widget _shopPreview(BuildContext context, ShopItem item, double size) {
  if (item.category == ItemCategory.room) {
    final asset = room3dAssetFor(item.id, hour: 10, dark: context.isDark);
    if (asset != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(Radii.sm + 2),
        child: Container(
          width: size * 1.25,
          height: size,
          decoration: BoxDecoration(
            border: Border.all(color: context.colors.outlineVariant.withValues(alpha: .45)),
          ),
          child: Image.asset(
            asset,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
            errorBuilder: (_, _, _) => ItemArt(item, size: size),
          ),
        ),
      );
    }
  }
  return ItemArt(item, size: size);
}

/// Hiệu ứng hạt đặc trưng cho từng loài khi chạm / xoa đầu / cho ăn.
List<(double, double, IconData, Color, double)> _speciesParticles(String species, Alignment origin) {
  final (i1, c1, i2, c2, i3, c3) = switch (species) {
    'panda' => (Icons.eco_rounded, const Color(0xFF6FD3B0), Icons.auto_awesome_rounded, const Color(0xFFFFCA64), Icons.favorite_rounded, const Color(0xFFFF7AA2)),
    'otter' => (Icons.bubble_chart_rounded, const Color(0xFF68C9F2), Icons.water_drop_rounded, const Color(0xFF8BE2DC), Icons.favorite_rounded, const Color(0xFFFF8BB0)),
    'rabbit' => (Icons.music_note_rounded, const Color(0xFFB9A7FF), Icons.favorite_rounded, const Color(0xFFFF8DB8), Icons.auto_awesome_rounded, const Color(0xFFFFD56B)),
    'fox' => (Icons.local_florist_rounded, const Color(0xFFFF9E7D), Icons.auto_awesome_rounded, const Color(0xFFFFD166), Icons.favorite_rounded, const Color(0xFFFF7AA2)),
    'capybara' => (Icons.wb_sunny_rounded, const Color(0xFFFFA53B), Icons.eco_rounded, const Color(0xFF72CF9A), Icons.auto_awesome_rounded, const Color(0xFFFFDE7D)),
    'owl' => (Icons.nightlight_round, const Color(0xFFFFE082), Icons.star_rounded, const Color(0xFFB9A7FF), Icons.auto_awesome_rounded, const Color(0xFF8BE2DC)),
    'dog' => (Icons.pets_rounded, const Color(0xFFFFB45C), Icons.favorite_rounded, const Color(0xFFFF7AA2), Icons.auto_awesome_rounded, const Color(0xFFFFDE7D)),
    _ => (Icons.favorite_rounded, const Color(0xFFFF7AA2), Icons.auto_awesome_rounded, const Color(0xFFFFCA64), Icons.favorite_rounded, const Color(0xFFB9A7FF)),
  };
  return [
    (origin.x - 0.19, origin.y + 0.06, i1, c1, 19.0),
    (origin.x + 0.19, origin.y, i2, c2, 17.0),
    (origin.x + 0.02, origin.y - 0.09, i3, c3, 15.5),
  ];
}
