import 'package:shared_preferences/shared_preferences.dart';

/// Hızlı harcama eklemede son kullanılan grup ve kategoriyi saklar.
class ExpensePreferencesService {
  const ExpensePreferencesService._();

  static const String _lastGroupKey = 'last_expense_group_id';
  static const String _lastCategoryKey = 'last_expense_category';

  static Future<String?> getLastGroupId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_lastGroupKey);
    } catch (_) {
      return null;
    }
  }

  static Future<String?> getLastCategory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_lastCategoryKey);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveLastSelection({
    required String groupId,
    required String category,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastGroupKey, groupId);
      await prefs.setString(_lastCategoryKey, category);
    } catch (_) {
      // Tercih kaydı başarısız olursa harcama kaydını engelleme.
    }
  }
}
