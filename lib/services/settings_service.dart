import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/chess_models.dart';

class SettingsService extends ChangeNotifier {
  static const _settingsKey = 'offline_chess_settings_v1';
  static const _historyKey = 'offline_chess_history_v1';
  static const _maxHistory = 50;

  AppSettings _settings = const AppSettings();
  List<GameRecord> _history = [];
  SharedPreferences? _prefs;

  AppSettings get settings => _settings;
  List<GameRecord> get history => List.unmodifiable(_history);

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    final rawSettings = _prefs?.getString(_settingsKey);
    if (rawSettings != null) {
      try {
        _settings = AppSettings.fromJson(
          jsonDecode(rawSettings) as Map<String, dynamic>,
        );
      } catch (_) {
        _settings = const AppSettings();
      }
    }

    final rawHistory = _prefs?.getString(_historyKey);
    if (rawHistory != null) {
      try {
        final decoded = jsonDecode(rawHistory) as List<dynamic>;
        _history = decoded
            .map((e) => GameRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {
        _history = [];
      }
    }
    notifyListeners();
  }

  Future<void> updateSettings(AppSettings next) async {
    _settings = next;
    notifyListeners();
    await _prefs?.setString(_settingsKey, jsonEncode(next.toJson()));
  }

  Future<void> saveGameRecord(GameRecord record) async {
    _history = [record, ..._history.where((r) => r.id != record.id)];
    if (_history.length > _maxHistory) {
      _history = _history.sublist(0, _maxHistory);
    }
    notifyListeners();
    await _prefs?.setString(
      _historyKey,
      jsonEncode(_history.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> deleteGameRecord(String id) async {
    _history = _history.where((r) => r.id != id).toList();
    notifyListeners();
    await _prefs?.setString(
      _historyKey,
      jsonEncode(_history.map((e) => e.toJson()).toList()),
    );
  }

  Future<void> clearHistory() async {
    _history = [];
    notifyListeners();
    await _prefs?.remove(_historyKey);
  }
}
