import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rive/rive.dart' as rive;

import '../data/companion_models.dart';
import 'cat.dart';
import 'theme.dart';

/// Danh sách asset 3D Plush có sẵn trong `assets/pets_3d/` (WebP nền trong suốt).
/// Loài nào chưa có tư thế riêng cho một trạng thái sẽ tự dùng tư thế `idle` kết
/// hợp chuyển động vật lý và biểu tượng cảm xúc sống động.
const _plushAssets = <String, Map<String, String>>{
  'panda': {
    'idle': 'assets/pets_3d/panda_idle.webp',
    'happy': 'assets/pets_3d/panda_happy.webp',
    'celebrate': 'assets/pets_3d/panda_done.webp',
    'sleep': 'assets/pets_3d/panda_sleep.webp',
    'focus': 'assets/pets_3d/panda_focus.webp',
  },
  'cat': {
    'idle': 'assets/pets_3d/cat_idle.webp',
    'happy': 'assets/pets_3d/cat_happy.webp',
    'sleep': 'assets/pets_3d/cat_sleep.webp',
    'focus': 'assets/pets_3d/cat_focus.webp',
  },
  'fox': {
    'idle': 'assets/pets_3d/fox_idle.webp',
    'happy': 'assets/pets_3d/fox_happy.webp',
    'sleep': 'assets/pets_3d/fox_sleep.webp',
    'focus': 'assets/pets_3d/fox_focus.webp',
  },
  'capybara': {
    'idle': 'assets/pets_3d/capybara_idle.webp',
    'happy': 'assets/pets_3d/capybara_happy.webp',
    'sleep': 'assets/pets_3d/capybara_sleep.webp',
    'focus': 'assets/pets_3d/capybara_focus.webp',
  },
  'otter': {
    'idle': 'assets/pets_3d/otter_idle.webp',
    'happy': 'assets/pets_3d/otter_happy.webp',
    'sleep': 'assets/pets_3d/otter_sleep.webp',
    'focus': 'assets/pets_3d/otter_focus.webp',
  },
  'rabbit': {
    'idle': 'assets/pets_3d/rabbit_idle.webp',
    'happy': 'assets/pets_3d/rabbit_happy.webp',
    'sleep': 'assets/pets_3d/rabbit_sleep.webp',
    'focus': 'assets/pets_3d/rabbit_focus.webp',
  },
  'dog': {
    'idle': 'assets/pets_3d/dog_idle.webp',
    'happy': 'assets/pets_3d/dog_happy.webp',
    'sleep': 'assets/pets_3d/dog_sleep.webp',
    'focus': 'assets/pets_3d/dog_focus.webp',
  },
  'owl': {
    'idle': 'assets/pets_3d/owl_idle.webp',
    'happy': 'assets/pets_3d/owl_happy.webp',
    'sleep': 'assets/pets_3d/owl_sleep.webp',
    'focus': 'assets/pets_3d/owl_focus.webp',
  },
};

/// Trả về đường dẫn ảnh 3D Plush phù hợp nhất cho [species] và [mood], hoặc null
/// nếu loài đó chưa có ảnh 3D (khi đó dùng hoạ sĩ 2.5D làm dự phòng).
String? plushAssetFor(String species, CatMood mood) {
  final map = _plushAssets[species];
  if (map == null) return null;
  if (mood == CatMood.celebrate) {
    return map['celebrate'] ?? map['happy'] ?? map['idle'];
  }
  final key = switch (mood) {
    CatMood.happy || CatMood.play || CatMood.eat => 'happy',
    CatMood.sleep => 'sleep',
    CatMood.focus => 'focus',
    CatMood.idle || CatMood.celebrate => 'idle',
  };
  return map[key] ?? map['idle'];
}

/// Kiểm tra một lần xem trong `assets/rive/` có file `.riv` người dùng xuất từ
/// Rive Desktop hay không (không gây lỗi nếu chưa có file nào).
class RiveAssetRegistry {
  static Future<Set<String>>? _pending;
  static Set<String>? _cached;

  static Set<String>? get cached => _cached;

  static Future<Set<String>> load() {
    if (_cached != null) return Future.value(_cached!);
    return _pending ??= () async {
      try {
        final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
        final hits = manifest
            .listAssets()
            .where((a) => a.startsWith('assets/rive/') && a.endsWith('.riv'))
            .toSet();
        _cached = hits;
        return hits;
      } catch (_) {
        _cached = const <String>{};
        return const <String>{};
      }
    }();
  }

  static String pathFor(String species) => 'assets/rive/$species.riv';
}

/// Tự động nạp nhân vật Rive (`.riv`) từ `assets/rive/<species>.riv` nếu tồn tại,
/// nối thẳng các Input chuẩn của State Machine (`mood`, `isPetting`, `lookX`,
/// `lookY`, `tap`).
class RivePetView extends StatefulWidget {
  const RivePetView({
    super.key,
    required this.assetPath,
    required this.mood,
    required this.size,
    this.isPetting = false,
    this.lookX = 0,
    this.lookY = 0,
    this.tapTick = 0,
    required this.fallback,
  });

  final String assetPath;
  final CatMood mood;
  final double size;
  final bool isPetting;
  final double lookX;
  final double lookY;
  final int tapTick;
  final Widget fallback;

  @override
  State<RivePetView> createState() => _RivePetViewState();
}

class _RivePetViewState extends State<RivePetView> {
  static Future<bool>? _nativeInit;
  rive.FileLoader? _loader;
  rive.NumberInput? _moodInput;
  rive.BooleanInput? _pettingInput;
  rive.NumberInput? _lookXInput;
  rive.NumberInput? _lookYInput;
  rive.TriggerInput? _tapInput;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void didUpdateWidget(RivePetView old) {
    super.didUpdateWidget(old);
    if (old.assetPath != widget.assetPath) {
      _loader?.dispose();
      _loader = null;
      _clearInputs();
      _ready = false;
      _failed = false;
      _init();
      return;
    }
    _syncInputs(firedTap: widget.tapTick != old.tapTick);
  }

  void _clearInputs() {
    _moodInput?.dispose();
    _pettingInput?.dispose();
    _lookXInput?.dispose();
    _lookYInput?.dispose();
    _tapInput?.dispose();
    _moodInput = null;
    _pettingInput = null;
    _lookXInput = null;
    _lookYInput = null;
    _tapInput = null;
  }

  Future<void> _init() async {
    try {
      final ok = await (_nativeInit ??= rive.RiveNative.init());
      if (!mounted) return;
      if (!ok) {
        setState(() => _failed = true);
        return;
      }
      setState(() {
        _loader = rive.FileLoader.fromAsset(widget.assetPath, riveFactory: rive.Factory.rive);
        _ready = true;
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onLoaded(rive.RiveLoaded state) {
    _clearInputs();
    final sm = state.controller.stateMachine;
    // Hỗ trợ đầy đủ các file State Machine xuất từ Rive Desktop & Rive Community.
    // ignore: deprecated_member_use
    _moodInput = sm.number('mood');
    // ignore: deprecated_member_use
    _pettingInput = sm.boolean('isPetting');
    // ignore: deprecated_member_use
    _lookXInput = sm.number('lookX');
    // ignore: deprecated_member_use
    _lookYInput = sm.number('lookY');
    // ignore: deprecated_member_use
    _tapInput = sm.trigger('tap');
    _syncInputs();
  }

  void _syncInputs({bool firedTap = false}) {
    _moodInput?.value = widget.mood.index.toDouble();
    _pettingInput?.value = widget.isPetting;
    _lookXInput?.value = widget.lookX.clamp(-1.0, 1.0);
    _lookYInput?.value = widget.lookY.clamp(-1.0, 1.0);
    if (firedTap) _tapInput?.fire();
  }

  @override
  void dispose() {
    _clearInputs();
    _loader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed || !_ready || _loader == null) return widget.fallback;
    return SizedBox.square(
      dimension: widget.size,
      child: rive.RiveWidgetBuilder(
        fileLoader: _loader!,
        onLoaded: _onLoaded,
        onFailed: (_, _) {
          if (mounted) setState(() => _failed = true);
        },
        builder: (context, state) => switch (state) {
          rive.RiveLoaded() => rive.RiveWidget(controller: state.controller, fit: rive.Fit.contain),
          _ => widget.fallback,
        },
      ),
    );
  }
}

/// Hiển thị nhân vật 3D Plush có nhịp thở tự nhiên, nghiêng đầu theo thao tác xoa
/// đầu ([tiltX], [tiltY]), nảy vui theo tâm trạng và phụ kiện đang đeo.
class PlushPetView extends StatelessWidget {
  const PlushPetView({
    super.key,
    required this.pet,
    required this.assetPath,
    required this.mood,
    required this.size,
    this.phase = 0,
    this.moving = false,
    this.tiltX = 0,
    this.tiltY = 0,
    this.isPetting = false,
    this.tapTick = 0,
    this.pokeX = 0.5,
    this.pokeY = 0.5,
    this.pokeStrength = 0,
    this.blush = false,
    required this.fallback,
  });

  final Pet pet;
  final String assetPath;
  final CatMood mood;
  final double size;
  final double phase; // 0..1 từ AnimationController của CatView.
  final bool moving;
  final double tiltX; // -1..1 nghiêng ngang theo ngón tay vuốt.
  final double tiltY; // -1..1 ấn nhẹ theo ngón tay.
  final bool isPetting;
  final int tapTick;
  final double pokeX; // 0..1 vị trí ngón tay chạm ngang trên bé.
  final double pokeY; // 0..1 vị trí ngón tay chạm dọc trên bé.
  final double pokeStrength; // 0..1 độ lún mềm gấu bông khi chạm / xoa.
  final bool blush; // Ửng má hồng dịu khi được xoa đầu.
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final rad = phase * 2 * math.pi;
    // Nhịp thở hai hài tự nhiên (ngủ sâu chậm hơn, lúc thường có độ rung khẽ sống động kiểu Rive).
    final breath = !moving
        ? 0.0
        : mood == CatMood.sleep
            ? math.sin(rad) * 0.72
            : math.sin(rad) * 0.85 + math.sin(rad * 2 + 0.6) * 0.18;
    final idleSway = moving && mood == CatMood.idle ? math.sin(rad + 0.4) * 0.028 : 0.0;
    final bounce = moving && (mood == CatMood.happy || mood == CatMood.celebrate || mood == CatMood.play)
        ? math.sin(rad * 2).abs()
        : 0.0;
    final chew = moving && mood == CatMood.eat ? math.sin(rad * 4) : 0.0;

    final sx = 1.0 + (isPetting ? 0.065 : breath * 0.025) + chew * 0.045 - bounce * 0.025;
    final sy = 1.0 - (isPetting ? 0.065 : breath * 0.025) - chew * 0.038 + bounce * 0.055;
    final dy = -bounce * (size * 0.055) + (isPetting ? size * 0.022 : 0.0) - (moving && mood == CatMood.idle ? math.sin(rad) * size * 0.006 : 0.0);
    final angle = tiltX * 0.12 + idleSway + (moving && mood == CatMood.play ? math.sin(rad * 2) * 0.08 : 0.0);

    // Ma trận phối cảnh 3D thật khi vuốt ve / xoa đầu nhân vật.
    final matrix = Matrix4.identity()
      ..setEntry(3, 2, 0.0018)
      ..rotateY(tiltX * 0.24)
      ..rotateX(-tiltY * 0.14)
      ..rotateZ(angle)
      ..multiply(Matrix4.diagonal3Values(sx, sy, 1.0));

    final hasDedicatedPose = _plushAssets[pet.species]?.containsKey(switch (mood) {
          CatMood.sleep => 'sleep',
          CatMood.focus => 'focus',
          CatMood.celebrate => 'celebrate',
          CatMood.happy || CatMood.play || CatMood.eat => 'happy',
          CatMood.idle => 'idle',
        }) ??
        false;
    final acc = pet.accessory.isNotEmpty && size >= 68 ? itemById(pet.accessory) : null;
    final atmo = _RoomAtmosphere.maybeOf(context);
    final animateSwitch = context.effectsOn;

    final useMesh = size >= 96 && animateSwitch && (moving || pokeStrength > 0.01);

    Widget buildImage() {
      final Widget raw = useMesh
          ? _SoftBodyPlushMesh(
              key: ValueKey('mesh-$assetPath'),
              assetPath: assetPath,
              size: size,
              breath: breath,
              sway: math.sin(rad - 0.85),
              tiltX: tiltX,
              pokeX: pokeX,
              pokeY: pokeY,
              pokeStrength: pokeStrength,
              fallback: Image.asset(
                assetPath,
                width: size,
                height: size,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                filterQuality: FilterQuality.high,
                frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : fallback,
                errorBuilder: (_, _, _) => fallback,
              ),
            )
          : Image.asset(
              assetPath,
              key: ValueKey(assetPath),
              width: size,
              height: size,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              filterQuality: FilterQuality.high,
              frameBuilder: (_, child, frame, sync) => sync || frame != null ? child : fallback,
              errorBuilder: (_, _, _) => fallback,
            );
      if (atmo == null || atmo.tintAlpha <= 0) return raw;
      return ColorFiltered(
        colorFilter: ColorFilter.mode(atmo.tint.withValues(alpha: atmo.tintAlpha), BlendMode.srcATop),
        child: raw,
      );
    }

    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          // Ánh sáng viền môi trường đồng bộ phòng 3D (hòa nhân vật vào bối cảnh).
          if (atmo != null && size >= 72)
            IgnorePointer(
              child: Container(
                width: size * 0.92,
                height: size * 0.92,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      atmo.rim.withValues(alpha: atmo.rimAlpha),
                      atmo.rim.withValues(alpha: atmo.rimAlpha * 0.35),
                      atmo.rim.withValues(alpha: 0),
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          // Bóng tiếp xúc kép mềm dưới chân nhân vật (tạo cảm giác đứng vững trên sàn 3D).
          if (size >= 64)
            Positioned(
              bottom: size * 0.035,
              child: Container(
                width: size * (0.62 - bounce * 0.09),
                height: size * 0.12,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(99),
                  gradient: RadialGradient(
                    colors: [
                      Colors.black.withValues(alpha: atmo?.isNight == true ? 0.34 : 0.24),
                      Colors.black.withValues(alpha: atmo?.isNight == true ? 0.12 : 0.08),
                      Colors.black.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.55, 1.0],
                  ),
                ),
              ),
            ),
          // Nhân vật 3D Plush + phụ kiện đeo thật đồng bộ phối cảnh 3D, đàn hồi Squash & Stretch khi chạm.
          Transform.translate(
            offset: Offset(tiltX * size * 0.032, dy + tiltY * size * 0.016),
            child: TweenAnimationBuilder<double>(
              key: ValueKey('squash-$tapTick'),
              tween: Tween(begin: tapTick > 0 && animateSwitch ? 1.0 : 0.0, end: 0.0),
              duration: context.motion(const Duration(milliseconds: 560)),
              curve: Curves.elasticOut,
              builder: (_, impulse, child) {
                // Nhún ngang & nén dọc đàn hồi kiểu hoạt hình Rive ngay khoảnh khắc chạm.
                final spX = 1.0 + impulse * 0.11;
                final spY = 1.0 - impulse * 0.10;
                final m = matrix.clone()..multiply(Matrix4.diagonal3Values(spX, spY, 1.0));
                return Transform(
                  alignment: Alignment.bottomCenter,
                  transform: m,
                  child: child,
                );
              },
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  animateSwitch
                      ? AnimatedSwitcher(
                          duration: const Duration(milliseconds: 240),
                          switchInCurve: Curves.easeOutBack,
                          switchOutCurve: Curves.easeIn,
                          transitionBuilder: (child, anim) => FadeTransition(
                            opacity: anim,
                            child: ScaleTransition(
                              scale: Tween<double>(begin: 0.94, end: 1.0).animate(anim),
                              child: child,
                            ),
                          ),
                          child: buildImage(),
                        )
                      : buildImage(),
                  // Phụ kiện đeo trực tiếp lên đầu / mắt / cổ của nhân vật 3D.
                  if (acc != null)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _WearableAccessoryPainter(
                            item: acc,
                            species: pet.species,
                            sleeping: mood == CatMood.sleep,
                          ),
                        ),
                      ),
                    ),
                  // Ửng má hồng mềm ấm khi được xoa đầu.
                  if (blush && size >= 96 && mood != CatMood.sleep)
                    Positioned(
                      top: size * 0.40,
                      child: IgnorePointer(
                        child: SizedBox(
                          width: size * 0.46,
                          height: size * 0.12,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              for (var k = 0; k < 2; k++)
                                Container(
                                  width: size * 0.13,
                                  height: size * 0.09,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: RadialGradient(
                                      colors: [
                                        const Color(0xFFFF6B95).withValues(alpha: 0.42),
                                        const Color(0xFFFF6B95).withValues(alpha: 0.0),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Biểu tượng tâm trạng nổi nhẹ khi loài dùng ảnh chung cho ngủ / học / ăn mừng.
          if (mood == CatMood.sleep && size >= 56)
            Positioned(
              right: size * 0.06,
              top: size * 0.04 - breath * 3,
              child: IgnorePointer(
                child: Text(
                  'zZ',
                  style: TextStyle(
                    fontSize: (size * 0.14).clamp(11.0, 22.0),
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF8B7AE8),
                    shadows: const [Shadow(color: Colors.white, blurRadius: 4)],
                  ),
                ),
              ),
            ),
          if (mood == CatMood.focus && !hasDedicatedPose && size >= 64)
            Positioned(
              right: size * 0.04,
              bottom: size * 0.14,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .92),
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .12), blurRadius: 6)],
                  ),
                  child: Icon(Icons.menu_book_rounded, size: (size * 0.17).clamp(14.0, 22.0), color: context.colors.primary),
                ),
              ),
            ),
          if ((mood == CatMood.celebrate || mood == CatMood.happy) && size >= 64)
            Positioned(
              right: size * 0.06,
              top: size * 0.06 - bounce * 4,
              child: IgnorePointer(
                child: Icon(
                  mood == CatMood.celebrate ? Icons.auto_awesome_rounded : Icons.favorite_rounded,
                  size: (size * 0.16).clamp(13.0, 22.0),
                  color: mood == CatMood.celebrate ? const Color(0xFFFFB74D) : const Color(0xFFFF7AA2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Dữ liệu ánh sáng môi trường của phòng 3D truyền tự động tới [PlushPetView].
class _RoomAtmosphere extends InheritedWidget {
  const _RoomAtmosphere({
    required this.rim,
    required this.rimAlpha,
    required this.tint,
    required this.tintAlpha,
    required this.isNight,
    required super.child,
  });

  final Color rim;
  final double rimAlpha;
  final Color tint;
  final double tintAlpha;
  final bool isNight;

  static _RoomAtmosphere? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_RoomAtmosphere>();

  @override
  bool updateShouldNotify(_RoomAtmosphere old) =>
      old.rim != rim ||
      old.rimAlpha != rimAlpha ||
      old.tint != tint ||
      old.tintAlpha != tintAlpha ||
      old.isNight != isNight;
}

/// Vẽ phụ kiện (mũ, nón lá, nơ, kính, khăn quàng, vòng cổ…) đeo trực tiếp lên
/// đúng vị trí đầu / mắt / cổ của thú cưng 3D với khối bóng mềm 2.5D.
class _WearableAccessoryPainter extends CustomPainter {
  const _WearableAccessoryPainter({
    required this.item,
    required this.species,
    required this.sleeping,
  });

  final ShopItem item;
  final String species;
  final bool sleeping;

  @override
  void paint(Canvas canvas, Size size) {
    if (sleeping) return; // Khi cuộn tròn ngủ, cất phụ kiện gọn để không lệch dáng.
    final w = size.width;
    final h = size.height;
    final c1 = Color(item.color);
    final c2 = Color(item.color2);
    final shadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.22)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final hi = Paint()..color = Colors.white.withValues(alpha: 0.36);

    // Chỉnh nhẹ cao độ đỉnh đầu theo tỷ lệ từng loài.
    final headY = switch (species) {
      'rabbit' => h * 0.22,
      'owl' || 'capybara' => h * 0.14,
      _ => h * 0.12,
    };
    final neckY = switch (species) {
      'capybara' => h * 0.62,
      'owl' => h * 0.59,
      _ => h * 0.57,
    };

    switch (item.id) {
      case 'acc_nonla':
        // Nón lá mini Việt Nam đội đỉnh đầu kèm bóng đổ mềm.
        final path = Path()
          ..moveTo(w * 0.50, headY - h * 0.12)
          ..quadraticBezierTo(w * 0.34, headY + h * 0.01, w * 0.22, headY + h * 0.08)
          ..quadraticBezierTo(w * 0.50, headY + h * 0.13, w * 0.78, headY + h * 0.08)
          ..quadraticBezierTo(w * 0.66, headY + h * 0.01, w * 0.50, headY - h * 0.12)
          ..close();
        canvas.drawPath(path.shift(const Offset(0, 3)), shadow);
        canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [const Color(0xFFFFEFC6), c1, c2],
            ).createShader(Rect.fromLTWH(w * 0.22, headY - h * 0.12, w * 0.56, h * 0.25)),
        );
        final rib = Paint()
          ..color = const Color(0xFFA97C42).withValues(alpha: 0.45)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (w * 0.008).clamp(0.8, 1.8);
        for (final t in const [0.35, 0.62, 0.85]) {
          canvas.drawArc(
            Rect.fromCenter(center: Offset(w * 0.50, headY - h * 0.06 + h * 0.12 * t), width: w * 0.52 * t, height: h * 0.07 * t),
            0.15,
            math.pi - 0.3,
            false,
            rib,
          );
        }
      case 'acc_beanie' || 'acc_dog_cap' || 'acc_owl_hat':
        if (item.id == 'acc_owl_hat') {
          // Mũ cử nhân nhỏ xinh có tua vàng.
          final top = Path()
            ..moveTo(w * 0.50, headY - h * 0.10)
            ..lineTo(w * 0.74, headY - h * 0.01)
            ..lineTo(w * 0.50, headY + h * 0.06)
            ..lineTo(w * 0.26, headY - h * 0.01)
            ..close();
          canvas.drawPath(top.shift(const Offset(0, 3)), shadow);
          canvas.drawPath(top, Paint()..color = c1);
          canvas.drawLine(
            Offset(w * 0.69, headY),
            Offset(w * 0.72, headY + h * 0.11),
            Paint()
              ..color = c2
              ..strokeWidth = (w * 0.016).clamp(1.6, 3.0)
              ..strokeCap = StrokeCap.round,
          );
          canvas.drawCircle(Offset(w * 0.72, headY + h * 0.11), w * 0.022, Paint()..color = c2);
        } else {
          // Mũ len / mũ lưỡi trai tròn êm.
          final dome = Rect.fromCenter(center: Offset(w * 0.50, headY + h * 0.03), width: w * 0.38, height: h * 0.20);
          canvas.drawArc(dome.shift(const Offset(0, 3)), math.pi, math.pi, true, shadow);
          canvas.drawArc(
            dome,
            math.pi,
            math.pi,
            true,
            Paint()
              ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c1, c2])
                  .createShader(dome),
          );
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(w * 0.50, headY + h * 0.04), width: w * 0.42, height: h * 0.055),
              Radius.circular(w * 0.03),
            ),
            Paint()..color = c2,
          );
          if (item.id == 'acc_beanie') {
            canvas.drawCircle(Offset(w * 0.50, headY - h * 0.08), w * 0.048, Paint()..color = Colors.white.withValues(alpha: .94));
          }
        }
      case 'acc_crown':
        // Vòng hoa pastel nhỏ trên đầu.
        final cx = w * 0.50;
        final cy = headY + h * 0.04;
        canvas.drawArc(
          Rect.fromCenter(center: Offset(cx, cy), width: w * 0.38, height: h * 0.11),
          0.1,
          math.pi - 0.2,
          false,
          Paint()
            ..color = c2
            ..style = PaintingStyle.stroke
            ..strokeWidth = (w * 0.024).clamp(2.2, 4.5)
            ..strokeCap = StrokeCap.round,
        );
        for (final (dx, dy, col) in [
          (-0.14, 0.02, c1),
          (-0.05, 0.045, const Color(0xFFFFE082)),
          (0.05, 0.045, const Color(0xFFF7A7BC)),
          (0.14, 0.02, c1),
        ]) {
          final p = Offset(cx + w * dx, cy + h * dy);
          canvas.drawCircle(p.translate(0, 1.5), w * 0.03, shadow);
          canvas.drawCircle(p, w * 0.028, Paint()..color = col);
          canvas.drawCircle(p, w * 0.011, Paint()..color = Colors.white);
        }
      case 'acc_bow' || 'acc_leaf_bow' || 'acc_rabbit_carrot':
        // Nơ xinh cài lệch trên tai phải.
        final c = Offset(w * 0.65, headY + h * 0.07);
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(0.28);
        final leftLoop = Rect.fromCenter(center: Offset(-w * 0.065, 0), width: w * 0.11, height: h * 0.075);
        final rightLoop = Rect.fromCenter(center: Offset(w * 0.065, 0), width: w * 0.11, height: h * 0.075);
        canvas.drawOval(leftLoop.shift(const Offset(0, 2.5)), shadow);
        canvas.drawOval(rightLoop.shift(const Offset(0, 2.5)), shadow);
        canvas.drawOval(leftLoop, Paint()..color = c1);
        canvas.drawOval(rightLoop, Paint()..color = c1);
        canvas.drawCircle(Offset.zero, w * 0.032, Paint()..color = c2);
        canvas.drawCircle(Offset(-w * 0.01, -w * 0.01), w * 0.012, hi);
        canvas.restore();
      case 'acc_rabbit_headphones':
        // Tai nghe pastel chụp qua đỉnh đầu & hai bên tai.
        final band = Rect.fromCenter(center: Offset(w * 0.50, headY + h * 0.14), width: w * 0.54, height: h * 0.36);
        canvas.drawArc(
          band,
          math.pi * 1.06,
          math.pi * 0.88,
          false,
          Paint()
            ..color = c1
            ..style = PaintingStyle.stroke
            ..strokeWidth = (w * 0.032).clamp(3.0, 6.0)
            ..strokeCap = StrokeCap.round,
        );
        for (final side in const [-1.0, 1.0]) {
          final cup = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(w * (0.50 + side * 0.27), headY + h * 0.22), width: w * 0.08, height: h * 0.14),
            Radius.circular(w * 0.04),
          );
          canvas.drawRRect(cup.shift(const Offset(0, 2)), shadow);
          canvas.drawRRect(cup, Paint()..color = c2);
        }
      case 'acc_capy_yuzu':
        // Quả quýt yuzu căng mọng đặt trên đỉnh đầu.
        final c = Offset(w * 0.50, headY - h * 0.01);
        canvas.drawCircle(c.translate(0, 3), w * 0.075, shadow);
        canvas.drawCircle(
          c,
          w * 0.075,
          Paint()
            ..shader = RadialGradient(
              center: const Alignment(-0.35, -0.35),
              colors: [const Color(0xFFFFCC66), c1, const Color(0xFFD96B16)],
            ).createShader(Rect.fromCircle(center: c, radius: w * 0.075)),
        );
        final leaf = Path()
          ..moveTo(c.dx, c.dy - w * 0.072)
          ..quadraticBezierTo(c.dx + w * 0.06, c.dy - w * 0.13, c.dx + w * 0.09, c.dy - w * 0.07)
          ..quadraticBezierTo(c.dx + w * 0.04, c.dy - w * 0.05, c.dx, c.dy - w * 0.072);
        canvas.drawPath(leaf, Paint()..color = c2);
      case 'acc_fox_glasses':
        // Kính tròn tri thức đeo gọn ngang mắt.
        final ey = h * 0.39;
        final r = w * 0.088;
        final frame = Paint()
          ..color = c1
          ..style = PaintingStyle.stroke
          ..strokeWidth = (w * 0.016).clamp(1.6, 3.2);
        final lens = Paint()..color = Colors.white.withValues(alpha: 0.20);
        final left = Offset(w * 0.38, ey);
        final right = Offset(w * 0.62, ey);
        canvas.drawCircle(left, r, lens);
        canvas.drawCircle(right, r, lens);
        canvas.drawCircle(left, r, frame);
        canvas.drawCircle(right, r, frame);
        canvas.drawLine(Offset(left.dx + r, ey), Offset(right.dx - r, ey), frame);
      default:
        // Khăn quàng / vòng cổ chuông / vòng xương / vòng vỏ sò ở cổ.
        final isScarf = item.id.contains('scarf');
        final rect = Rect.fromCenter(center: Offset(w * 0.50, neckY), width: w * 0.42, height: h * (isScarf ? 0.11 : 0.075));
        final band = RRect.fromRectAndRadius(rect, Radius.circular(w * 0.05));
        canvas.drawRRect(band.shift(const Offset(0, 3)), shadow);
        canvas.drawRRect(
          band,
          Paint()
            ..shader = LinearGradient(colors: [c1, c2, c1]).createShader(rect),
        );
        if (isScarf) {
          // Đuôi khăn mềm rủ nhẹ sang phải.
          final tail = RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.57, neckY + h * 0.02, w * 0.10, h * 0.16),
            Radius.circular(w * 0.035),
          );
          canvas.drawRRect(tail.shift(const Offset(0, 2.5)), shadow);
          canvas.drawRRect(tail, Paint()..color = c2);
        } else {
          // Chuông / mặt dây chuyền bóng ở chính giữa cổ.
          final p = Offset(w * 0.50, neckY + h * 0.055);
          canvas.drawCircle(p.translate(0, 2), w * 0.044, shadow);
          canvas.drawCircle(p, w * 0.042, Paint()..color = c2);
          canvas.drawCircle(p.translate(-w * 0.012, -w * 0.012), w * 0.013, hi);
        }
    }
  }

  @override
  bool shouldRepaint(_WearableAccessoryPainter old) =>
      old.item.id != item.id || old.species != species || old.sleeping != sleeping;
}

/// Trả về ảnh phòng 3D Studio tương ứng với [room], giờ thực [hour] và chế độ tối.
String? room3dAssetFor(String room, {required int hour, required bool dark}) {
  switch (room) {
    case 'room_bamboo':
      return 'assets/rooms_3d/room_bamboo.webp';
    case 'room_cozy_cafe':
      return 'assets/rooms_3d/room_cafe.webp';
    case 'room_mint':
      return 'assets/rooms_3d/room_mint.webp';
    case 'room_lavender':
      return 'assets/rooms_3d/room_lavender.webp';
    case 'room_peach':
      return 'assets/rooms_3d/room_sunset.webp';
    case 'room_starry_attic' || 'room_moon':
      return 'assets/rooms_3d/room_night.webp';
    case 'room_cream':
      if (dark || hour >= 20 || hour < 5) return 'assets/rooms_3d/room_night.webp';
      if (hour >= 17 && hour < 20) return 'assets/rooms_3d/room_sunset.webp';
      return 'assets/rooms_3d/room_morning.webp';
    default:
      return null; // room_lotus / room_spring_meadow dùng RoomPainter 2.5D riêng.
  }
}

/// Khung phòng 3D ấm áp (tự đổi cảnh Sáng / Hoàng hôn / Đêm sao) kèm chậu cây
/// trang trí; tự rơi về `RoomPainter` 2.5D nếu phòng chưa có ảnh 3D riêng.
class PetRoomBackdrop extends StatelessWidget {
  const PetRoomBackdrop({
    super.key,
    required this.room,
    required this.plant,
    required this.dark,
    required this.hour,
    required this.child,
  });

  final String room;
  final String plant;
  final bool dark;
  final int hour;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final asset = room3dAssetFor(room, hour: hour, dark: dark);
    if (asset == null) {
      return CustomPaint(
        painter: RoomPainter(room: room, plant: plant, dark: dark, hour: hour),
        child: child,
      );
    }
    final isNight = dark || hour >= 20 || hour < 5 || room == 'room_starry_attic' || room == 'room_moon';
    final isWarm = room == 'room_cozy_cafe' || room == 'room_peach' || (room == 'room_cream' && hour >= 17 && hour < 20);
    final isBamboo = room == 'room_bamboo' || room == 'room_mint';
    final deco = plant.isEmpty ? null : itemById(plant);

    // Ánh sáng studio hòa nhân vật vào đúng màu sắc của phòng 3D.
    final (rim, rimA, tint, tintA) = isNight
        ? (const Color(0xFF9FB5FF), 0.24, const Color(0xFF1A2246), 0.10)
        : isWarm
            ? (const Color(0xFFFFC982), 0.26, const Color(0xFFFFB76B), 0.06)
            : isBamboo
                ? (const Color(0xFFA7F0C4), 0.24, const Color(0xFF66C996), 0.04)
                : (const Color(0xFFD6C8FF), 0.22, const Color(0xFFE6DFFF), 0.03);

    return _RoomAtmosphere(
      rim: rim,
      rimAlpha: rimA,
      tint: tint,
      tintAlpha: tintA,
      isNight: isNight,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: context.motion(const Duration(milliseconds: 400)),
            child: SizedBox.expand(
              key: ValueKey(asset),
              child: Image.asset(
                asset,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                filterQuality: FilterQuality.high,
                frameBuilder: (_, child, frame, sync) =>
                    sync || frame != null ? child : CustomPaint(painter: RoomPainter(room: room, plant: plant, dark: dark, hour: hour)),
                errorBuilder: (_, _, _) => CustomPaint(
                  painter: RoomPainter(room: room, plant: plant, dark: dark, hour: hour),
                ),
              ),
            ),
          ),
          // Hạt nắng / đom đóm nhẹ bay lơ lửng tạo chiều sâu không gian 3D.
          IgnorePointer(
            child: _RoomAtmosphereParticles(
              isNight: isNight,
              isWarm: isWarm,
              isBamboo: isBamboo,
            ),
          ),
          // Phủ lớp dịu nhẹ cho buổi tối / nền tối để chữ & bong bóng thoại nổi bật.
          if (isNight)
            IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0xFF141B38).withValues(alpha: dark ? .30 : .14),
                      const Color(0xFF141B38).withValues(alpha: 0),
                      const Color(0xFF141B38).withValues(alpha: dark ? .24 : .10),
                    ],
                  ),
                ),
              ),
            ),
          if (deco != null)
            Positioned(
              right: 10,
              bottom: 10,
              child: IgnorePointer(
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: context.colors.surfaceContainerLowest.withValues(alpha: dark ? .55 : .72),
                    shape: BoxShape.circle,
                  ),
                  child: ItemArt(deco, size: 34),
                ),
              ),
            ),
          child,
        ],
      ),
    );
  }
}

/// Bụi nắng ấm / đom đóm sao lơ lửng trong phòng 3D (tự dừng khi tắt hiệu ứng).
class _RoomAtmosphereParticles extends StatefulWidget {
  const _RoomAtmosphereParticles({
    required this.isNight,
    required this.isWarm,
    required this.isBamboo,
  });

  final bool isNight;
  final bool isWarm;
  final bool isBamboo;

  @override
  State<_RoomAtmosphereParticles> createState() => _RoomAtmosphereParticlesState();
}

class _RoomAtmosphereParticlesState extends State<_RoomAtmosphereParticles> with SingleTickerProviderStateMixin {
  AnimationController? _c;

  void _sync() {
    final on = context.effectsOn;
    if (on && _c == null) {
      _c = AnimationController(vsync: this, duration: const Duration(seconds: 7))..repeat();
    } else if (!on && _c != null) {
      _c!.dispose();
      _c = null;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctl = _c;
    final color = widget.isNight
        ? const Color(0xFFFFE58A)
        : widget.isWarm
            ? const Color(0xFFFFD8A8)
            : widget.isBamboo
                ? const Color(0xFFD9FFE6)
                : const Color(0xFFFFF5D6);
    if (ctl == null) {
      return CustomPaint(painter: _ParticlesPainter(t: 0.25, color: color, glow: widget.isNight));
    }
    return AnimatedBuilder(
      animation: ctl,
      builder: (_, _) => CustomPaint(painter: _ParticlesPainter(t: ctl.value, color: color, glow: widget.isNight)),
    );
  }
}

class _ParticlesPainter extends CustomPainter {
  const _ParticlesPainter({required this.t, required this.color, required this.glow});
  final double t;
  final Color color;
  final bool glow;

  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(17);
    for (var i = 0; i < 12; i++) {
      final bx = r.nextDouble() * size.width;
      final by = r.nextDouble() * size.height * 0.85;
      final phase = (t + i / 12.0) * 2 * math.pi;
      final dx = bx + math.sin(phase) * (8 + i % 5 * 2);
      final dy = by - ((t + i * 0.13) % 1.0) * 22;
      final twinkle = (0.35 + 0.65 * (0.5 + 0.5 * math.sin(phase * 1.5))).clamp(0.15, 1.0);
      final rad = (1.6 + (i % 3) * 0.9) * (glow ? 1.15 : 1.0);
      if (glow) {
        canvas.drawCircle(
          Offset(dx, dy),
          rad * 2.8,
          Paint()..color = color.withValues(alpha: twinkle * 0.24),
        );
      }
      canvas.drawCircle(
        Offset(dx, dy),
        rad,
        Paint()..color = color.withValues(alpha: twinkle * (glow ? 0.82 : 0.52)),
      );
    }
  }

  @override
  bool shouldRepaint(_ParticlesPainter old) => old.t != t || old.color != color || old.glow != glow;
}

/// Bộ đệm `ui.Image` nhẹ để lưới biến dạng GPU (`Canvas.drawVertices`) vẽ trực
/// tiếp 120fps mà không giải mã lại ảnh mỗi khung hình.
class _UiImageCache {
  static final Map<String, ui.Image> _images = {};
  static final Map<String, List<VoidCallback>> _waiters = {};

  static ui.Image? get(String assetPath) => _images[assetPath];

  static void load(String assetPath, VoidCallback onReady) {
    if (_images.containsKey(assetPath)) {
      onReady();
      return;
    }
    final list = _waiters.putIfAbsent(assetPath, () => []);
    list.add(onReady);
    if (list.length > 1) return;
    final stream = AssetImage(assetPath).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        stream.removeListener(listener);
        _images[assetPath] = info.image;
        final cbs = _waiters.remove(assetPath) ?? const <VoidCallback>[];
        for (final cb in cbs) {
          cb();
        }
      },
      onError: (_, _) {
        stream.removeListener(listener);
        _waiters.remove(assetPath);
      },
    );
    stream.addListener(listener);
  }
}

/// Biến dạng lưới tam giác GPU (Soft-Body Mesh Warp kiểu Live2D/Rive) trực tiếp
/// trên ảnh 3D Plush `768×768`:
/// - Vùng bụng/ngực phồng xẹp theo nhịp thở hữu cơ, chân bám chắc sàn.
/// - Vùng đỉnh đầu / tai / lá mầm đung đưa có độ trễ quán tính.
/// - Vùng ngay dưới ngón tay xoa/chạm lún mềm đàn hồi như chạm gấu bông thật.
class _SoftBodyPlushMesh extends StatefulWidget {
  const _SoftBodyPlushMesh({
    super.key,
    required this.assetPath,
    required this.size,
    required this.breath,
    required this.sway,
    required this.tiltX,
    required this.pokeX,
    required this.pokeY,
    required this.pokeStrength,
    required this.fallback,
  });

  final String assetPath;
  final double size;
  final double breath;
  final double sway;
  final double tiltX;
  final double pokeX;
  final double pokeY;
  final double pokeStrength;
  final Widget fallback;

  @override
  State<_SoftBodyPlushMesh> createState() => _SoftBodyPlushMeshState();
}

class _SoftBodyPlushMeshState extends State<_SoftBodyPlushMesh> {
  ui.Image? _img;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(_SoftBodyPlushMesh old) {
    super.didUpdateWidget(old);
    if (old.assetPath != widget.assetPath) _resolve();
  }

  void _resolve() {
    _img = _UiImageCache.get(widget.assetPath);
    if (_img == null) {
      final path = widget.assetPath;
      _UiImageCache.load(path, () {
        if (mounted && widget.assetPath == path) {
          setState(() => _img = _UiImageCache.get(path));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final img = _img;
    if (img == null) return widget.fallback;
    return SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(
        painter: _SoftBodyMeshPainter(
          image: img,
          breath: widget.breath,
          sway: widget.sway,
          tiltX: widget.tiltX,
          pokeX: widget.pokeX,
          pokeY: widget.pokeY,
          pokeStrength: widget.pokeStrength,
        ),
      ),
    );
  }
}

class _SoftBodyMeshPainter extends CustomPainter {
  _SoftBodyMeshPainter({
    required this.image,
    required this.breath,
    required this.sway,
    required this.tiltX,
    required this.pokeX,
    required this.pokeY,
    required this.pokeStrength,
  });

  final ui.Image image;
  final double breath;
  final double sway;
  final double tiltX;
  final double pokeX;
  final double pokeY;
  final double pokeStrength;

  static const int _grid = 12;
  static final Uint16List _indices = _buildIndices();

  static Uint16List _buildIndices() {
    const n = _grid;
    const stride = n + 1;
    final out = Uint16List(n * n * 6);
    var p = 0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final i0 = y * stride + x;
        final i1 = i0 + 1;
        final i2 = i0 + stride;
        final i3 = i2 + 1;
        out[p++] = i0;
        out[p++] = i1;
        out[p++] = i2;
        out[p++] = i1;
        out[p++] = i3;
        out[p++] = i2;
      }
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const n = _grid;
    const count = (n + 1) * (n + 1);
    final pos = Float32List(count * 2);
    final tex = Float32List(count * 2);
    final iw = image.width.toDouble();
    final ih = image.height.toDouble();
    final w = size.width;
    final h = size.height;

    var idx = 0;
    for (var gy = 0; gy <= n; gy++) {
      final v = gy / n;
      // Chân bám chặt sàn (v → 1 thì hệ số dịch chuyển về 0).
      final floorPin = ((1.0 - v) / 0.14).clamp(0.0, 1.0);
      // Đỉnh đầu / tai / lá mầm: đung đưa có độ trễ quán tính.
      final crownRaw = ((0.44 - v) / 0.44).clamp(0.0, 1.0);
      final crown = crownRaw * crownRaw;
      for (var gx = 0; gx <= n; gx++) {
        final u = gx / n;
        final du = u - 0.5;
        final dvBelly = v - 0.62;
        // Bụng & ngực phồng xẹp hữu cơ theo nhịp thở.
        final belly = math.exp(-(du * du / 0.14 + dvBelly * dvBelly / 0.085));
        var dx = du * belly * breath * 0.048 * w;
        var dy = -belly * breath * 0.018 * h;

        // Lắc mềm tai / lá mầm trên đỉnh đầu.
        dx += crown * (sway * 0.024 + tiltX * 0.055) * w;
        dy += crown * tiltX.abs() * 0.012 * h;

        // Hiệu ứng ấn lõm gấu bông mềm ngay dưới vị trí ngón tay chạm/xoa.
        if (pokeStrength > 0.005) {
          final px = u - pokeX;
          final py = v - pokeY;
          final falloff = math.exp(-(px * px + py * py) / 0.048) * pokeStrength;
          dx += (-px * 0.095 + tiltX * 0.065) * falloff * w;
          dy += (0.042 - py * 0.075) * falloff * h;
        }

        dx *= floorPin;
        dy *= floorPin;

        pos[idx] = u * w + dx;
        pos[idx + 1] = v * h + dy;
        tex[idx] = u * iw;
        tex[idx + 1] = v * ih;
        idx += 2;
      }
    }

    final vertices = ui.Vertices.raw(
      VertexMode.triangles,
      pos,
      textureCoordinates: tex,
      indices: _indices,
    );
    final paint = Paint()
      ..shader = ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Float64List.fromList(const [
          1, 0, 0, 0,
          0, 1, 0, 0,
          0, 0, 1, 0,
          0, 0, 0, 1,
        ]),
      )
      ..filterQuality = FilterQuality.high;
    canvas.drawVertices(vertices, BlendMode.srcOver, paint);
  }

  @override
  bool shouldRepaint(_SoftBodyMeshPainter old) =>
      old.image != image ||
      old.breath != breath ||
      old.sway != sway ||
      old.tiltX != tiltX ||
      old.pokeX != pokeX ||
      old.pokeY != pokeY ||
      old.pokeStrength != pokeStrength;
}
