import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingController extends ChangeNotifier {
  OnboardingController({bool initialCompleted = false})
    : _isCompleted = initialCompleted;

  static const String prefKey = 'ortak_onboarding_completed';

  bool _isCompleted;

  bool get isCompleted => _isCompleted;
  bool get shouldShowOnboarding => !_isCompleted;

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isCompleted = prefs.getBool(prefKey) ?? false;
      notifyListeners();
    } catch (_) {
      // Tercih okunamazsa mevcut varsayılan değerle devam et.
    }
  }

  Future<void> complete() async {
    if (!_isCompleted) {
      _isCompleted = true;
      notifyListeners();
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefKey, true);
    } catch (_) {
      // Test ortamlarında SharedPreferences bulunmayabilir.
    }
  }
}
