import 'permissions.dart';

/// شخصيات الأفاتار (v1.3.4): صور شخصيات، لا أيقونات.
/// 1–6 لكل المستخدمين، 7 (المدير/البوس) للأدمن فقط.
const kAvatars = <String, String>{
  'char-1': 'assets/images/avatars/char-1-hoodie.png',
  'char-2': 'assets/images/avatars/char-2-glasses.png',
  'char-3': 'assets/images/avatars/char-3-hijab.png',
  'char-4': 'assets/images/avatars/char-4-ponytail.png',
  'char-5': 'assets/images/avatars/char-5-cap.png',
  'char-6': 'assets/images/avatars/char-6-curly.png',
  'char-7': 'assets/images/avatars/char-7-boss.png',
};

const kAvatarBossKey = 'char-7';

const kAvatarLabels = <String, String>{
  'char-1': 'هودي',
  'char-2': 'نظارة',
  'char-3': 'حجاب',
  'char-4': 'ذيل حصان',
  'char-5': 'كاب',
  'char-6': 'كيرلي',
  'char-7': 'المدير',
};

/// الشخصيات المتاحة لدورٍ ما — البوس للأدمن فقط، ولا يظهر للموظفين أصلًا.
List<String> avatarKeysForRole(String role) =>
    role == Role.admin ? kAvatars.keys.toList() : kAvatars.keys.where((k) => k != kAvatarBossKey).toList();

String? avatarAsset(String? key) => key == null ? null : kAvatars[key];
