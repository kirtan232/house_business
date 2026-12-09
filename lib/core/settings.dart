import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// The phone's saved settings. Filled in main() before the app starts.
final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError());

class AppSettings {
  const AppSettings({this.themeMode = ThemeMode.system, this.largeText = false, this.sounds = true});

  final ThemeMode themeMode;
  final bool largeText;
  final bool sounds;
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

// Reads and saves the settings on the phone, so they stay after closing the app.
class SettingsController extends Notifier<AppSettings> {
  SharedPreferences get _prefs => ref.read(sharedPrefsProvider);

  @override
  AppSettings build() => AppSettings(
        themeMode: ThemeMode.values.asNameMap()[_prefs.getString('theme')] ?? ThemeMode.system,
        largeText: _prefs.getBool('largeText') ?? false,
        sounds: _prefs.getBool('sounds') ?? true,
      );

  void setTheme(ThemeMode mode) {
    _prefs.setString('theme', mode.name);
    state = AppSettings(themeMode: mode, largeText: state.largeText, sounds: state.sounds);
  }

  void setLargeText(bool on) {
    _prefs.setBool('largeText', on);
    state = AppSettings(themeMode: state.themeMode, largeText: on, sounds: state.sounds);
  }

  void setSounds(bool on) {
    _prefs.setBool('sounds', on);
    state = AppSettings(themeMode: state.themeMode, largeText: state.largeText, sounds: on);
  }
}

// Short tap sound, only if Sounds is on. Uses the phone's own click (it follows the phone's volume).
void playTapSound(WidgetRef ref) {
  if (ref.read(settingsProvider).sounds) SystemSound.play(SystemSoundType.click);
}
