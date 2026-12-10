import '../../domain/repositories.dart';

enum ThemeChoice {
  system('Seguir o sistema'),
  light('Claro'),
  dark('Escuro');

  const ThemeChoice(this.label);
  final String label;
}

abstract interface class AppView {
  void applyTheme(ThemeChoice choice);
}

/// Preferências globais do app (tema). Dart puro.
class AppPresenter {
  AppPresenter(this._prefs);

  final PreferencesRepository _prefs;
  AppView? _view;
  ThemeChoice _theme = ThemeChoice.system;

  ThemeChoice get theme => _theme;

  Future<void> attach(AppView view) async {
    _view = view;
    _theme = ThemeChoice.values.asNameMap()[await _prefs.get(PrefKeys.theme)] ?? ThemeChoice.system;
    view.applyTheme(_theme);
  }

  void detach() => _view = null;

  Future<void> setTheme(ThemeChoice choice) async {
    _theme = choice;
    _view?.applyTheme(choice);
    await _prefs.set(PrefKeys.theme, choice.name);
  }
}
