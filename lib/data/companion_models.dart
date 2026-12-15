/// Góc đồng hành: thú cưng, vật phẩm, Hạt nắng và quy tắc phần thưởng.
///
/// Mọi con số nằm ở một chỗ ([RewardRules]) để dễ chỉnh và để giải thích
/// trong app. Dữ liệu kinh tế (số dư, vật phẩm, giao dịch) nằm trong các bảng
/// riêng của cơ sở dữ liệu, không nằm trong cài đặt giao diện.
library;

// ---------------------------------------------------------------------------
// Quy tắc phần thưởng
// ---------------------------------------------------------------------------

/// Nguồn phần thưởng. Giá trị chuỗi được lưu trong bảng reward_tx.
enum RewardSource { task, habit, focus, purchase }

extension RewardSourceKey on RewardSource {
  String get key => switch (this) {
        RewardSource.task => 'task',
        RewardSource.habit => 'habit',
        RewardSource.focus => 'focus',
        RewardSource.purchase => 'purchase',
      };
  static RewardSource? parse(String s) => switch (s) {
        'task' => RewardSource.task,
        'habit' => RewardSource.habit,
        'focus' => RewardSource.focus,
        'purchase' => RewardSource.purchase,
        _ => null,
      };
}

/// Bảng quy tắc phiên bản 1.
///
/// * Hoàn thành một việc: 1 Hạt nắng + 1 điểm phát triển. Tối đa 8 việc
///   được thưởng mỗi ngày (8 Hạt nắng).
/// * Một thói quen đạt mục tiêu trong ngày: 2 Hạt nắng + 2 điểm, một lần cho
///   mỗi thói quen mỗi ngày. Tối đa 6 Hạt nắng mỗi ngày.
/// * Phiên tập trung: 1 Hạt nắng + 1 điểm cho mỗi 5 phút thực tế (tính phút
///   đã chạy, không theo thời lượng dự kiến; dưới 5 phút không thưởng).
///   Tối đa 24 Hạt nắng mỗi ngày (khoảng 2 giờ tập trung).
/// * Phiên nghỉ, vuốt ve, chơi, cho ăn, mở màn hình: không thưởng.
///
/// Tập trung thật được thưởng nhiều hơn chia nhỏ việc: 25 phút tập trung = 5,
/// trong khi một việc = 1 và việc bị giới hạn 8 mỗi ngày.
abstract final class RewardRules {
  static const version = 1;

  static const taskSeeds = 1;
  static const taskGrowth = 1;
  static const taskDailyCap = 8;

  static const habitSeeds = 2;
  static const habitGrowth = 2;
  static const habitDailyCap = 6;

  static const focusMinutesPerSeed = 5;
  static const focusDailyCap = 24;

  /// Số dư tối đa (chặn giá trị bất thường khi khôi phục).
  static const maxBalance = 1000000;
  static const maxGrowth = 1000000;

  static int dailyCap(RewardSource s) => switch (s) {
        RewardSource.task => taskDailyCap,
        RewardSource.habit => habitDailyCap,
        RewardSource.focus => focusDailyCap,
        RewardSource.purchase => 0,
      };

  /// Hạt nắng cho một phiên tập trung [actualSec] giây (trước giới hạn ngày).
  static int focusSeeds(int actualSec) => (actualSec ~/ 60) ~/ focusMinutesPerSeed;
}

/// Kết quả cấp thưởng cho một nguồn.
class RewardGrant {
  final int seeds; // Hạt nắng đã cộng.
  final int growth; // Điểm phát triển đã cộng cho thú.
  final bool capped; // Đã chạm giới hạn ngày (cấp ít hơn hoặc 0).
  final bool duplicate; // Nguồn này đã được thưởng trước đó.
  final int? newStage; // Thú vừa lên giai đoạn này (nếu có).
  const RewardGrant({this.seeds = 0, this.growth = 0, this.capped = false, this.duplicate = false, this.newStage});
  static const none = RewardGrant();
  bool get any => seeds > 0 || growth > 0;
}

/// Lời giải thích hiển thị trong app (Cài đặt và Góc đồng hành).
const rewardExplanation = [
  ('Hoàn thành một việc', '+${RewardRules.taskSeeds} Hạt nắng, tối đa ${RewardRules.taskDailyCap} việc mỗi ngày'),
  ('Thói quen đạt mục tiêu trong ngày', '+${RewardRules.habitSeeds} Hạt nắng, một lần mỗi thói quen mỗi ngày (tối đa ${RewardRules.habitDailyCap})'),
  ('Tập trung', '+1 Hạt nắng mỗi ${RewardRules.focusMinutesPerSeed} phút thực tế, tối đa ${RewardRules.focusDailyCap} mỗi ngày'),
  ('Giờ nghỉ, vuốt ve, chơi, cho ăn', 'Không cộng Hạt nắng'),
];

const rewardFinePrint =
    'Mỗi việc, mỗi thói quen trong ngày và mỗi phiên tập trung chỉ được thưởng một lần. Bỏ đánh dấu rồi đánh dấu lại '
    'không thưởng thêm và cũng không bị trừ. Hết giới hạn trong ngày, việc và thời gian tập trung vẫn được ghi bình thường. '
    'Bé lớn lên nhờ điểm phát triển (cùng nguồn, tính riêng với Hạt nắng); mua đồ không làm giảm điểm phát triển.';

// ---------------------------------------------------------------------------
// Thú cưng
// ---------------------------------------------------------------------------

/// Loài thú. Chỉ hiện những loài đã hoàn thiện ([available]).
class PetSpecies {
  final String id;
  final String name;
  final List<String> stageNames;
  final List<int> stageGoals; // Điểm cần để lên giai đoạn 2, 3.
  final bool available;
  const PetSpecies(this.id, this.name, this.stageNames, this.stageGoals, {this.available = true});
}

const petSpecies = [
  PetSpecies('panda', 'Gấu trúc', ['Gấu con', 'Gấu đang lớn', 'Gấu trưởng thành'], [60, 200]),
  PetSpecies('cat', 'Mèo', ['Mèo con', 'Mèo đang lớn', 'Mèo trưởng thành'], [60, 200]),
  PetSpecies('dog', 'Cún', ['Cún con', 'Cún đang lớn', 'Chó trưởng thành'], [60, 200]),
  PetSpecies('rabbit', 'Thỏ', ['Thỏ con', 'Thỏ đang lớn', 'Thỏ trưởng thành'], [60, 200]),
  PetSpecies('fox', 'Cáo', ['Cáo con', 'Cáo đang lớn', 'Cáo trưởng thành'], [60, 200]),
  PetSpecies('capybara', 'Capybara', ['Capy con', 'Capy thong thả', 'Capy bậc thầy'], [60, 200]),
  PetSpecies('otter', 'Rái cá', ['Rái cá con', 'Rái cá nhanh nhẹn', 'Rái cá trưởng thành'], [60, 200]),
  PetSpecies('owl', 'Cú mèo', ['Cú con', 'Cú ham học', 'Cú tri thức'], [60, 200]),
];

PetSpecies? speciesById(String id) {
  for (final s in petSpecies) {
    if (s.id == id) return s;
  }
  return null;
}

List<PetSpecies> get availableSpecies => petSpecies.where((s) => s.available).toList();

/// Màu lông có sẵn.
class CoatColor {
  final String id;
  final String name;
  final int base;
  final int shade;
  final int? patch; // Mảng màu (tam thể, mướp).
  final int belly;
  const CoatColor(this.id, this.name, this.base, this.shade, this.belly, {this.patch});
}

const catCoats = [
  CoatColor('cam', 'Cam mướp', 0xFFFFC08A, 0xFFF2A066, 0xFFFFF1E2, patch: 0xFFEA8E4E),
  CoatColor('kem', 'Kem sữa', 0xFFFFEBD2, 0xFFF3D3AE, 0xFFFFF8EF),
  CoatColor('xam', 'Xám khói', 0xFFC9CCDD, 0xFFA9ADC6, 0xFFF1F1F7),
  CoatColor('muc', 'Mực tuxedo', 0xFF5B5675, 0xFF47425F, 0xFFF7F4FF),
  CoatColor('tam', 'Tam thể', 0xFFFFF4E6, 0xFFEBD9C3, 0xFFFFFFFF, patch: 0xFFF0A46A),
];

/// Màu lông gấu trúc: [base] là phần sáng, [patch] là phần sẫm (tai, quầng
/// mắt, tay chân). Bảng màu dịu, hợp với tím chàm + mint của app.
const pandaCoats = [
  CoatColor('p_classic', 'Đen trắng', 0xFFFFFFFF, 0xFFE9E6F2, 0xFFFFFFFF, patch: 0xFF3E3A55),
  CoatColor('p_brown', 'Nâu sô-cô-la', 0xFFFFF7F0, 0xFFEFE2D6, 0xFFFFFFFF, patch: 0xFF7A5646),
  CoatColor('p_lavender', 'Oải hương', 0xFFFFFFFF, 0xFFEDE8FB, 0xFFFFFFFF, patch: 0xFF8F7CE8),
  CoatColor('p_mint', 'Bạc hà', 0xFFFDFFFE, 0xFFE3F2EC, 0xFFFFFFFF, patch: 0xFF3FAE8A),
  CoatColor('p_peach', 'Hồng đào', 0xFFFFFCFA, 0xFFF6E6E0, 0xFFFFFFFF, patch: 0xFFE38C7E),
];

const dogCoats = [
  CoatColor('d_shiba', 'Shiba vàng mật', 0xFFF5B77B, 0xFFDC9457, 0xFFFFF4E6),
  CoatColor('d_corgi', 'Corgi kem đào', 0xFFFFCBA4, 0xFFE9A576, 0xFFFFF8F0),
  CoatColor('d_cocoa', 'Sô-cô-la sữa', 0xFFC59B82, 0xFFA47A61, 0xFFF9ECE2),
  CoatColor('d_snow', 'Trắng tuyết', 0xFFFFFBF7, 0xFFE8E2DC, 0xFFFFFFFF),
  CoatColor('d_husky', 'Xám khói', 0xFFB8BED1, 0xFF939AB3, 0xFFF5F6FA),
];

const rabbitCoats = [
  CoatColor('r_milk', 'Trắng sữa', 0xFFFFFBF7, 0xFFECE4DC, 0xFFFFFFFF),
  CoatColor('r_peach', 'Hồng đào', 0xFFFFD8D0, 0xFFF2B6AA, 0xFFFFF5F2),
  CoatColor('r_lavender', 'Oải hương', 0xFFE5DBFF, 0xFFC8B8F2, 0xFFF7F4FF),
  CoatColor('r_caramel', 'Caramel', 0xFFF2C8A0, 0xFFD9A678, 0xFFFFF4E8),
  CoatColor('r_mint', 'Bạc hà', 0xFFD8F5EA, 0xFFB2E2D0, 0xFFF4FDF9),
];

const foxCoats = [
  CoatColor('f_autumn', 'Cam mùa thu', 0xFFF39C6B, 0xFFD97848, 0xFFFFF4E8, patch: 0xFF5A4348),
  CoatColor('f_arctic', 'Cáo tuyết', 0xFFF9FAFF, 0xFFDFE3F0, 0xFFFFFFFF, patch: 0xFF8C96B8),
  CoatColor('f_sakura', 'Hoa anh đào', 0xFFF7B8C8, 0xFFDF92A6, 0xFFFFF5F8, patch: 0xFF7D4B63),
  CoatColor('f_lavender', 'Oải hương', 0xFFC5B4FA, 0xFFA28EE3, 0xFFF7F4FF, patch: 0xFF554780),
  CoatColor('f_mint', 'Bạc hà rừng', 0xFF9AE0C4, 0xFF71C2A3, 0xFFF3FCF8, patch: 0xFF396B5A),
];

const capybaraCoats = [
  CoatColor('cap_caramel', 'Nâu caramel', 0xFFD9A26F, 0xFFB8804D, 0xFFF5DEC4),
  CoatColor('cap_matcha', 'Trà xanh dịu', 0xFFB8D8BA, 0xFF91BA94, 0xFFEEF7EE),
  CoatColor('cap_cream', 'Kem yuzu', 0xFFF2D8B8, 0xFFD9BA96, 0xFFFFF6EB),
  CoatColor('cap_cocoa', 'Ca cao ấm', 0xFFA87B5E, 0xFF875E44, 0xFFEAD3C3),
];

const otterCoats = [
  CoatColor('ot_cocoa', 'Nâu hạt dẻ', 0xFFA57C5B, 0xFF845E41, 0xFFF3E2D0),
  CoatColor('ot_sea', 'Xanh biển dịu', 0xFF9AC5CE, 0xFF76A5AF, 0xFFEDF7F9),
  CoatColor('ot_cream', 'Cát biển', 0xFFE6CBAF, 0xFFC9AA8A, 0xFFFFF5EB),
  CoatColor('ot_silver', 'Bạc sương', 0xFFB9C1D1, 0xFF929CB0, 0xFFF2F4F8),
];

const owlCoats = [
  CoatColor('ow_oat', 'Kem yến mạch', 0xFFE6D7C7, 0xFFC9B49F, 0xFFFFF9F2),
  CoatColor('ow_lavender', 'Tím đêm dịu', 0xFFC8BEE8, 0xFFA396CF, 0xFFF5F2FF),
  CoatColor('ow_snow', 'Cú tuyết', 0xFFF6F7FB, 0xFFDCE0EC, 0xFFFFFFFF),
  CoatColor('ow_mocha', 'Nâu mocha', 0xFFB99A83, 0xFF967861, 0xFFF4E8DF),
];

const allCoats = [
  ...catCoats,
  ...pandaCoats,
  ...dogCoats,
  ...rabbitCoats,
  ...foxCoats,
  ...capybaraCoats,
  ...otterCoats,
  ...owlCoats,
];

/// Màu lông của một loài (màu đầu tiên là mặc định).
List<CoatColor> coatsFor(String species) => switch (species) {
      'panda' => pandaCoats,
      'dog' => dogCoats,
      'rabbit' => rabbitCoats,
      'fox' => foxCoats,
      'capybara' => capybaraCoats,
      'otter' => otterCoats,
      'owl' => owlCoats,
      _ => catCoats,
    };

CoatColor coatById(String id) => allCoats.firstWhere((c) => c.id == id, orElse: () => catCoats.first);

/// Đồ có sẵn (miễn phí) cho từng loài.
String defaultToy(String species) => switch (species) {
      'panda' || 'dog' || 'fox' => 'toy_ball',
      _ => 'toy_yarn',
    };
String defaultRoom(String species) => species == 'panda' ? 'room_bamboo' : 'room_cream';

/// Giới hạn tên thú.
const petNameMax = 20;

/// Chuẩn hoá tên: bỏ khoảng trắng đầu/cuối, gộp khoảng trắng liên tiếp.
/// Trả về null nếu rỗng hoặc dài quá [petNameMax] ký tự.
String? cleanPetName(String raw) {
  final s = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (s.isEmpty) return null;
  if (s.runes.length > petNameMax) return null;
  return s;
}

/// Một thú cưng. Không có chỉ số đói/buồn: thú không bao giờ ốm, bỏ đi hay
/// mất đồ khi người dùng vắng mặt.
class Pet {
  final int? id;
  final String species;
  final String name;
  final String coat;
  final DateTime adoptedAt;
  final int growth; // Điểm phát triển tích luỹ (chỉ tăng).
  final int stageSeen; // Giai đoạn người dùng đã xem lời chúc mừng.
  final String accessory; // '' = không đeo.
  final String toy;
  final String room;
  final String plant; // Chậu cây trang trí, '' = không đặt.

  const Pet({
    this.id,
    this.species = 'cat',
    required this.name,
    this.coat = 'cam',
    required this.adoptedAt,
    this.growth = 0,
    this.stageSeen = 0,
    this.accessory = '',
    this.toy = 'toy_yarn',
    this.room = 'room_cream',
    this.plant = '',
  });

  PetSpecies get kind => speciesById(species) ?? petSpecies.first;

  /// Giai đoạn 0, 1, 2.
  int get stage => petStage(growth, kind.stageGoals);
  String get stageName => kind.stageNames[stage];
  bool get grownUp => stage >= kind.stageGoals.length;

  /// Tiến độ tới giai đoạn kế tiếp: (đã có, cần, tỉ lệ 0…1). Trưởng thành
  /// thì tỉ lệ là 1 và không vượt giới hạn.
  ({int have, int need, double ratio}) get nextProgress {
    final goals = kind.stageGoals;
    if (grownUp) return (have: growth, need: goals.last, ratio: 1.0);
    final from = stage == 0 ? 0 : goals[stage - 1];
    final to = goals[stage];
    final have = (growth - from).clamp(0, to - from);
    return (have: have, need: to - from, ratio: (have / (to - from)).clamp(0.0, 1.0));
  }

  Pet copyWith({String? name, String? coat, int? growth, int? stageSeen, String? accessory, String? toy, String? room, String? plant, int? id}) => Pet(
        id: id ?? this.id,
        species: species,
        name: name ?? this.name,
        coat: coat ?? this.coat,
        adoptedAt: adoptedAt,
        growth: growth ?? this.growth,
        stageSeen: stageSeen ?? this.stageSeen,
        accessory: accessory ?? this.accessory,
        toy: toy ?? this.toy,
        room: room ?? this.room,
        plant: plant ?? this.plant,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'species': species,
        'name': name,
        'coat': coat,
        'adopted_at': adoptedAt.millisecondsSinceEpoch,
        'growth': growth,
        'stage_seen': stageSeen,
        'accessory': accessory,
        'toy': toy,
        'room': room,
        'plant': plant,
      };

  factory Pet.fromMap(Map<String, Object?> m) => Pet(
        id: m['id'] as int?,
        species: (m['species'] as String?) ?? 'cat',
        name: (m['name'] as String?) ?? 'Bé',
        coat: (m['coat'] as String?) ?? 'cam',
        adoptedAt: DateTime.fromMillisecondsSinceEpoch(m['adopted_at'] as int),
        growth: ((m['growth'] as int?) ?? 0).clamp(0, RewardRules.maxGrowth),
        stageSeen: (m['stage_seen'] as int?) ?? 0,
        accessory: (m['accessory'] as String?) ?? '',
        toy: (m['toy'] as String?) ?? 'toy_yarn',
        room: (m['room'] as String?) ?? 'room_cream',
        plant: (m['plant'] as String?) ?? '',
      );
}

int petStage(int growth, List<int> goals) {
  var s = 0;
  for (final g in goals) {
    if (growth >= g) s++;
  }
  return s;
}

/// Một cột mốc đáng nhớ (nhận nuôi, lên giai đoạn, vật phẩm đầu tiên…).
class PetMilestone {
  final int petId;
  final String kind;
  final DateTime at;
  const PetMilestone(this.petId, this.kind, this.at);

  String get label => labelFor(null);

  String labelFor(PetSpecies? sp) => switch (kind) {
        'adopted' => 'Ngày về nhà',
        'stage1' => 'Lớn thành ${(sp?.stageNames[1] ?? 'mèo đang lớn').toLowerCase()}',
        'stage2' => 'Trưởng thành',
        'first_item' => 'Có món đồ đầu tiên',
        'growth100' => 'Đạt 100 điểm phát triển',
        'growth500' => 'Đạt 500 điểm phát triển',
        _ => kind,
      };

  static const kinds = {'adopted', 'stage1', 'stage2', 'first_item', 'growth100', 'growth500'};
}

// ---------------------------------------------------------------------------
// Vật phẩm
// ---------------------------------------------------------------------------

enum ItemCategory { accessory, toy, treat, room, plant }

extension ItemCategoryName on ItemCategory {
  String get label => switch (this) {
        ItemCategory.accessory => 'Trang phục',
        ItemCategory.toy => 'Đồ chơi',
        ItemCategory.treat => 'Món thưởng',
        ItemCategory.room => 'Phòng',
        ItemCategory.plant => 'Chậu cây',
      };
}

/// Một vật phẩm. [id] ổn định, không phụ thuộc thứ tự danh sách.
class ShopItem {
  final String id;
  final String name;
  final ItemCategory category;
  final int price; // 0 = có sẵn.
  final int minStage; // Cần giai đoạn tối thiểu (0 = mèo con).
  final int color; // Màu chính khi vẽ.
  final int color2;
  /// Loài dùng được: '' = mọi loài; 'cat' / 'panda' = riêng loài đó (trang phục
  /// vẽ theo dáng từng loài).
  final String species;
  const ShopItem(this.id, this.name, this.category, this.price, this.color, this.color2, {this.minStage = 0, this.species = ''});

  bool fits(String petSpecies) =>
      species.isEmpty ||
      species == petSpecies ||
      (species == 'cat' &&
          (petSpecies == 'dog' ||
              petSpecies == 'rabbit' ||
              petSpecies == 'fox' ||
              petSpecies == 'capybara' ||
              petSpecies == 'otter' ||
              petSpecies == 'owl'));

  bool get consumable => category == ItemCategory.treat;
  bool get free => price == 0;
}

const shopItems = <ShopItem>[
  // Trang phục (đầu hoặc cổ).
  ShopItem('acc_bow', 'Nơ hồng', ItemCategory.accessory, 15, 0xFFF7A7BC, 0xFFE07B9A, species: 'cat'),
  ShopItem('acc_bell', 'Vòng cổ chuông', ItemCategory.accessory, 20, 0xFF7C6FE6, 0xFFFFD66B, species: 'cat'),
  ShopItem('acc_scarf', 'Khăn quàng mint', ItemCategory.accessory, 25, 0xFF6FD3B0, 0xFF3FAE8A, species: 'cat'),
  ShopItem('acc_beanie', 'Mũ len oải hương', ItemCategory.accessory, 30, 0xFFB9A7FF, 0xFF8F7CE8, minStage: 1, species: 'cat'),
  ShopItem('acc_crown', 'Vòng hoa nhỏ', ItemCategory.accessory, 40, 0xFFFFB48A, 0xFF6FD3B0, minStage: 2, species: 'cat'),
  // Trang phục gấu trúc (bản 5.0).
  ShopItem('acc_nonla', 'Nón lá mini', ItemCategory.accessory, 25, 0xFFF3D9A4, 0xFFD9B56E, species: 'panda'),
  ShopItem('acc_panda_scarf', 'Khăn quàng đào', ItemCategory.accessory, 20, 0xFFFFB48A, 0xFFF7A7BC, species: 'panda'),
  ShopItem('acc_leaf_bow', 'Nơ lá tre', ItemCategory.accessory, 15, 0xFF8FDCB9, 0xFF3FAE8A, species: 'panda'),
  // Trang phục riêng cho Cún, Thỏ, Cáo.
  ShopItem('acc_dog_bone', 'Vòng cổ xương', ItemCategory.accessory, 20, 0xFFE8772E, 0xFFFFF4E6, species: 'dog'),
  ShopItem('acc_dog_cap', 'Mũ lưỡi trai', ItemCategory.accessory, 25, 0xFF5B4BDB, 0xFFFFD166, minStage: 1, species: 'dog'),
  ShopItem('acc_rabbit_headphones', 'Tai nghe pastel', ItemCategory.accessory, 25, 0xFFB9A7FF, 0xFFF7A7BC, species: 'rabbit'),
  ShopItem('acc_rabbit_carrot', 'Nơ cà rốt', ItemCategory.accessory, 18, 0xFFFF9654, 0xFF6FD3B0, species: 'rabbit'),
  ShopItem('acc_fox_scarf', 'Khăn mùa thu', ItemCategory.accessory, 22, 0xFFD8643C, 0xFFFFD166, species: 'fox'),
  ShopItem('acc_fox_glasses', 'Kính tròn tri thức', ItemCategory.accessory, 28, 0xFF3E3266, 0xFFB9A7FF, minStage: 1, species: 'fox'),
  ShopItem('acc_capy_yuzu', 'Quả quýt đội đầu', ItemCategory.accessory, 18, 0xFFFF9633, 0xFF56B870, species: 'capybara'),
  ShopItem('acc_otter_shell', 'Vòng vỏ sò', ItemCategory.accessory, 20, 0xFF6AD0C4, 0xFFFFE199, species: 'otter'),
  ShopItem('acc_owl_hat', 'Mũ cử nhân', ItemCategory.accessory, 25, 0xFF423B6E, 0xFFFFD166, minStage: 1, species: 'owl'),
  // Đồ chơi.
  ShopItem('toy_yarn', 'Cuộn len', ItemCategory.toy, 0, 0xFFB9A7FF, 0xFF8F7CE8),
  ShopItem('toy_mouse', 'Chuột bông', ItemCategory.toy, 10, 0xFFC9CCDD, 0xFFF7A7BC),
  ShopItem('toy_feather', 'Cần câu lông vũ', ItemCategory.toy, 12, 0xFFFFB48A, 0xFF6FD3B0),
  ShopItem('toy_ball', 'Bóng tre đan', ItemCategory.toy, 0, 0xFFF3D9A4, 0xFF6FD3B0),
  ShopItem('toy_swing', 'Dây đu tre', ItemCategory.toy, 12, 0xFF8FDCB9, 0xFFD9B56E),
  ShopItem('toy_pinwheel', 'Chong chóng', ItemCategory.toy, 10, 0xFFB9A7FF, 0xFFFFB48A),
  // Món thưởng (dùng một lần).
  ShopItem('treat_fish', 'Bánh cá', ItemCategory.treat, 3, 0xFFFFC08A, 0xFFEA8E4E),
  ShopItem('treat_milk', 'Sữa ấm', ItemCategory.treat, 4, 0xFFFFFFFF, 0xFFB9A7FF),
  // Phòng (nền và thảm).
  ShopItem('room_cream', 'Phòng kem', ItemCategory.room, 0, 0xFFFFF4E8, 0xFFFFD9BF),
  ShopItem('room_mint', 'Phòng bạc hà', ItemCategory.room, 25, 0xFFE3F7EF, 0xFFA8E6CF),
  ShopItem('room_lavender', 'Phòng oải hương', ItemCategory.room, 25, 0xFFEFEAFF, 0xFFCFC3FF),
  ShopItem('room_peach', 'Phòng hoàng hôn', ItemCategory.room, 35, 0xFFFFE9DD, 0xFFFFB48A, minStage: 1),
  ShopItem('room_bamboo', 'Rừng tre', ItemCategory.room, 0, 0xFFE6F6EE, 0xFF9ED9BE),
  ShopItem('room_lotus', 'Hồ sen', ItemCategory.room, 25, 0xFFE8F1FF, 0xFFF7B8CB),
  ShopItem('room_moon', 'Đồi trăng', ItemCategory.room, 35, 0xFFEDEAFF, 0xFFFFE8A8, minStage: 1),
  ShopItem('room_starry_attic', 'Gác mái ngắm sao', ItemCategory.room, 30, 0xFF282E54, 0xFF3E4574, minStage: 1),
  ShopItem('room_cozy_cafe', 'Góc cà phê ấm áp', ItemCategory.room, 28, 0xFFFBE9D7, 0xFFD9A679),
  ShopItem('room_spring_meadow', 'Bãi cỏ mùa xuân', ItemCategory.room, 24, 0xFFE3F5FF, 0xFF9EE0B5),
  // Chậu cây trang trí.
  ShopItem('plant_cactus', 'Chậu xương rồng', ItemCategory.plant, 10, 0xFF4FB59A, 0xFFF7A7BC),
  ShopItem('plant_monstera', 'Chậu trầu bà', ItemCategory.plant, 18, 0xFF3FAE8A, 0xFF6FD3B0),
  ShopItem('plant_sunflower', 'Chậu hướng dương', ItemCategory.plant, 22, 0xFFFFD66B, 0xFF6AAE84),
  ShopItem('plant_bamboo', 'Chậu tre nhỏ', ItemCategory.plant, 10, 0xFF6FD3B0, 0xFFB9A7FF),
  ShopItem('plant_lucky', 'Tre phát lộc', ItemCategory.plant, 18, 0xFF4FB59A, 0xFFFFD66B),
  ShopItem('plant_grove', 'Khóm tre cao', ItemCategory.plant, 24, 0xFF3FAE8A, 0xFFFFB48A),
];

ShopItem? itemById(String id) {
  for (final i in shopItems) {
    if (i.id == id) return i;
  }
  return null;
}

/// Món ăn miễn phí theo loài (không tiêu hao, không cộng gì).
const pandaFoods = [
  ('food_shoot', 'Tre non'),
  ('food_cake', 'Bánh tre'),
  ('food_apple', 'Táo'),
];

List<(String, String)> freeFoodsFor(String species) => switch (species) {
      'cat' => const [('food_fish', 'Cá nhỏ'), ('food_milk', 'Sữa ấm'), ('food_snack', 'Bánh cá')],
      'dog' => const [('food_bone', 'Bánh quy xương'), ('food_cake', 'Bánh sữa'), ('food_apple', 'Táo giòn')],
      'rabbit' => const [('food_carrot', 'Cà rốt tươi'), ('food_leaf', 'Xà lách giòn'), ('food_berry', 'Dâu tây')],
      'fox' => const [('food_berry', 'Quả mọng rừng'), ('food_cake', 'Bánh mật ong'), ('food_apple', 'Táo đỏ')],
      'capybara' => const [('food_yuzu', 'Quả quýt tươi'), ('food_melon', 'Dưa hấu mát'), ('food_leaf', 'Cỏ non')],
      'otter' => const [('food_fish', 'Cá hồi nhỏ'), ('food_shrimp', 'Tôm ngọt'), ('food_berry', 'Quả mọng')],
      'owl' => const [('food_nut', 'Hạt dẻ nướng'), ('food_berry', 'Quả mọng đêm'), ('food_tea', 'Trà hoa cúc')],
      _ => pandaFoods,
    };

/// Bưu thiếp lời nhắn hôm nay theo đúng tính cách từng loài và đúng buổi trong ngày.
String dailyPostcardLine(Pet pet, {required int done, required int focusMin, int? hour}) {
  final who = pet.name;
  final h = hour ?? 21;
  final isMorning = h >= 5 && h < 11;
  final isDay = h >= 11 && h < 18;
  final isEvening = h >= 18 && h < 21;
  final closing = isMorning
      ? 'Chúc bạn một ngày mới thật êm!'
      : isDay
          ? 'Giữ nhịp nhẹ nhàng cho buổi chiều nhé!'
          : isEvening
              ? 'Chúc bạn buổi tối thư giãn thật ấm áp!'
              : 'Nghỉ ngơi ngon giấc nhé!';
  final effort = done > 0
      ? 'đã hoàn thành $done việc${focusMin > 0 ? ' và tập trung $focusMin phút' : ''}'
      : (focusMin > 0 ? 'đã tập trung $focusMin phút thật trọn vẹn' : 'đang giữ một nhịp ngày thật thong thả');
  return switch (pet.species) {
    'capybara' => '$who gửi bạn một quả quýt ngọt: Hôm nay bạn $effort mà vẫn rất bình tĩnh. $closing',
    'otter' => '$who tặng bạn viên sỏi may mắn: Hôm nay bạn $effort. Mình rất vui khi được trôi cùng bạn! $closing',
    'owl' => 'Lời nhắn từ $who: Hôm nay bạn $effort. $closing',
    'dog' => '$who vẫy đuôi gửi thư: Hôm nay bạn $effort, tuyệt vời lắm luôn! $closing',
    'rabbit' => '$who nhún tai nhắn bạn: Hôm nay bạn $effort. Cảm ơn bạn đã dịu dàng với chính mình! $closing',
    'fox' => 'Ghi chép của $who: Hôm nay bạn $effort. Từng bước nhỏ đều rất đáng quý. $closing',
    'panda' => '$who chia bạn một đốt tre non: Hôm nay bạn $effort. $closing',
    _ => '$who cuộn tròn gửi lời nhắn: Meo~ Hôm nay bạn $effort. $closing',
  };
}

/// Món thưởng tặng kèm khi nhận nuôi (để thử cho ăn ngay).
const adoptionGift = ('treat_fish', 3);

/// Kết quả mua / dùng vật phẩm.
enum ShopResult { ok, alreadyOwned, notEnough, locked, unknown, noneLeft, notOwned }
