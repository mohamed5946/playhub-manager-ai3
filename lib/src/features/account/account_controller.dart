import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_constants.dart';
import '../../data/models/user.dart';
import '../../providers.dart';
import '../auth/auth_controller.dart';
import 'photo_storage.dart';

/// نتيجة عملية حفظ في صفحة الحساب.
class AccountResult {
  const AccountResult({required this.success, this.message});

  final bool success;
  final String? message;
}

/// حالة صفحة الحساب — المستخدم الحالي + صورة مُختارة لم تُحفظ بعد.
class AccountState {
  const AccountState({required this.user, this.stagedPhotoBytes});

  final User user;

  /// بايتات صورة مُختارة من المُنتقي تنتظر زر «حفظ» الرئيسي.
  final Uint8List? stagedPhotoBytes;
}

/// صفحة الحساب: الصورة والاسم وكلمة المرور ورقم الموظف.
/// ثلاث مناطق حفظ مستقلة (التصميم): حفظ رئيسي للصورة+الاسم،
/// وزر خاص بكلمة المرور، وزر خاص برقم الموظف.
class AccountController extends AsyncNotifier<AccountState> {
  @override
  Future<AccountState> build() async {
    final user = ref.watch(authControllerProvider).valueOrNull?.user;
    if (user == null) {
      throw StateError('لا يوجد حساب نشط');
    }
    return AccountState(user: user);
  }

  AccountState get _current =>
      state.valueOrNull ?? (throw StateError('لا يوجد حساب نشط'));

  /// اختيار صورة من الملفات — تُعايَن فقط حتى زر الحفظ الرئيسي.
  /// يعيد false بهدوء عند إلغاء المُنتقي، ويرمي رسالة عربية عند
  /// تعذّر قراءة الصورة.
  Future<AccountResult> stagePhoto() async {
    final file = await openFile(
      acceptedTypeGroups: <XTypeGroup>[
        const XTypeGroup(label: 'صور', extensions: <String>[
          'jpg',
          'jpeg',
          'png',
          'webp',
        ]),
      ],
    );
    if (file == null) {
      return const AccountResult(success: false);
    }
    final bytes = await file.readAsBytes();
    // تحقق مبكر من قابلية القراءة — في الذاكرة فقط، بلا كتابة على القرص.
    final prepared = PhotoStorage.preparePhoto(bytes);
    state = AsyncValue<AccountState>.data(
      AccountState(user: _current.user, stagedPhotoBytes: prepared),
    );
    return const AccountResult(success: true);
  }

  /// الحفظ الرئيسي: الصورة المُختارة (إن وُجدت) + الاسم المعروض.
  Future<AccountResult> saveProfile({required String displayName}) async {
    final user = _current.user;
    final name = displayName.trim();
    if (name.isEmpty || name.length > 40) {
      return const AccountResult(
        success: false,
        message: 'الاسم المعروض من حرف إلى 40 حرفًا',
      );
    }
    final staged = _current.stagedPhotoBytes;
    try {
      String? photoPath;
      if (staged != null) {
        photoPath =
            await PhotoStorage.writePreparedPhoto(user.id, staged);
      }
      final nameChanged = name != user.displayName;
      final photoChanged = photoPath != null;
      if (!nameChanged && !photoChanged) {
        return const AccountResult(success: true);
      }
      await ref.read(userRepositoryProvider).updateUser(
            user.id,
            displayName: nameChanged ? name : null,
            photoPath: photoChanged ? photoPath : null,
          );
      final audit = ref.read(auditServiceProvider);
      if (photoChanged) {
        await audit.record(
          action: 'تغيير الصورة',
          entityType: 'user',
          entityId: user.id,
          details: 'غيّر صورته الشخصية',
        );
      }
      if (nameChanged) {
        await audit.record(
          action: 'تغيير الاسم',
          entityType: 'user',
          entityId: user.id,
          details: 'غيّر اسمه المعروض',
          beforeJson: <String, Object?>{'display_name': user.displayName},
          afterJson: <String, Object?>{'display_name': name},
        );
      }
      await ref.read(authControllerProvider.notifier).refreshCurrentUser();
      state = AsyncValue<AccountState>.data(
        AccountState(user: (await _reloadUser()) ?? user),
      );
      return const AccountResult(success: true);
    } catch (error) {
      return AccountResult(success: false, message: 'تعذّر الحفظ: $error');
    }
  }

  /// حذف الصورة الحالية والرجوع إلى الحرف الأول.
  Future<AccountResult> deletePhoto() async {
    final user = _current.user;
    try {
      await PhotoStorage.deletePhoto(user.id);
      await ref
          .read(userRepositoryProvider)
          .updateUser(user.id, clearPhotoPath: true);
      await ref.read(auditServiceProvider).record(
            action: 'تغيير الصورة',
            entityType: 'user',
            entityId: user.id,
            details: 'حذف صورته الشخصية',
          );
      await ref.read(authControllerProvider.notifier).refreshCurrentUser();
      state = AsyncValue<AccountState>.data(
        AccountState(user: (await _reloadUser()) ?? user),
      );
      return const AccountResult(success: true);
    } catch (error) {
      return AccountResult(success: false, message: 'تعذّر حذف الصورة: $error');
    }
  }

  /// تغيير رقم الموظف أو إلغاؤه — يتطلب كلمة المرور الحالية (D3)،
  /// لا رقم الموظف القديم (قد يكون منسيًا).
  Future<AccountResult> changePin({
    required String currentPassword,
    String? newPin,
    bool clearPin = false,
  }) async {
    final user = _current.user;
    final valid = await ref
        .read(passwordServiceProvider)
        .verify(currentPassword, user.passwordHash);
    if (!valid) {
      await ref.read(userRepositoryProvider).registerFailedAttempt(user.id);
      await ref.read(auditServiceProvider).record(
            action: 'محاولة تغيير كلمة مرور فاشلة',
            actor: user.username,
            actorUserId: user.id,
            entityType: 'user',
            entityId: user.id,
            details: 'كلمة المرور الحالية غير صحيحة',
          );
      return const AccountResult(
        success: false,
        message: 'كلمة المرور الحالية غير صحيحة',
      );
    }
    if (!clearPin) {
      final pin = (newPin ?? '').trim();
      if (pin.length < AppConstants.minPinLength ||
          pin.length > AppConstants.maxPinLength ||
          int.tryParse(pin) == null) {
        return const AccountResult(
          success: false,
          message:
              'رقم الموظف من ${AppConstants.minPinLength} إلى ${AppConstants.maxPinLength} أرقام',
        );
      }
      final hash = await ref.read(passwordServiceProvider).hash(pin);
      await ref.read(userRepositoryProvider).setPinHash(user.id, hash);
      await ref.read(auditServiceProvider).record(
            action: 'تغيير رقم الموظف',
            entityType: 'user',
            entityId: user.id,
            details: 'غيّر رقم الموظف (PIN)',
          );
    } else {
      await ref.read(userRepositoryProvider).clearPinHash(user.id);
      await ref.read(auditServiceProvider).record(
            action: 'إلغاء رقم الموظف',
            entityType: 'user',
            entityId: user.id,
            details: 'ألغى رقم الموظف (PIN)',
          );
    }
    return const AccountResult(success: true);
  }

  Future<User?> _reloadUser() async {
    return ref.read(userRepositoryProvider).findById(_current.user.id);
  }
}

final accountControllerProvider =
    AsyncNotifierProvider<AccountController, AccountState>(
        AccountController.new);
