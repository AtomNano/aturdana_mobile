import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LocalAuthService {
  static const _kUserName = 'local_user_name';
  static const _kSetupDone = 'local_setup_done';
  static const _kPinHash = 'local_pin_hash';
  static const _kPinEnabled = 'local_pin_enabled';
  static const _kMonthlyLivingCost = 'monthly_living_cost';
  static const _kEmergencyMonths = 'emergency_target_months';

  static String _hashPin(String pin) {
    return sha256.convert(utf8.encode('aturdana_local_v1_$pin')).toString();
  }

  static Future<bool> isSetupDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kSetupDone) ?? false;
  }

  static Future<String> getUserName() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kUserName) ?? 'Pengguna AturDana';
  }

  static Future<void> saveProfile({
    required String name,
    String? pin,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kUserName, name.trim().isEmpty ? 'Pengguna' : name.trim());
    await prefs.setBool(_kSetupDone, true);
    if (pin != null && pin.length == 6) {
      await prefs.setString(_kPinHash, _hashPin(pin));
      await prefs.setBool(_kPinEnabled, true);
    }
  }

  static Future<bool> isPinEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kPinEnabled) ?? false;
  }

  static Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kPinHash, _hashPin(pin));
    await prefs.setBool(_kPinEnabled, true);
  }

  static Future<void> disablePin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kPinHash);
    await prefs.setBool(_kPinEnabled, false);
  }

  static Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kPinHash);
    if (saved == null) return true;
    return saved == _hashPin(pin);
  }

  static Future<int> getMonthlyLivingCost() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kMonthlyLivingCost) ?? 0;
  }

  static Future<void> setMonthlyLivingCost(int amount) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kMonthlyLivingCost, amount);
  }

  static Future<int> getEmergencyTargetMonths() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_kEmergencyMonths) ?? 6;
  }

  static Future<void> setEmergencyTargetMonths(int months) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kEmergencyMonths, months);
  }
}
