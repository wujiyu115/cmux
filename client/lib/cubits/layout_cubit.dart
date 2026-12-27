import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../models/layout_preferences.dart';
import '../theme/app_typography_scale.dart';
import '../repositories/layout_repository.dart';

class LayoutState extends Equatable {
  const LayoutState({
    this.preferences = const LayoutPreferences(),
    this.isLoading = true,
  });

  final LayoutPreferences preferences;
  final bool isLoading;

  LayoutState copyWith({LayoutPreferences? preferences, bool? isLoading}) {
    return LayoutState(
      preferences: preferences ?? this.preferences,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  @override
  List<Object?> get props => [preferences, isLoading];
}

class LayoutCubit extends Cubit<LayoutState> {
  LayoutCubit({LayoutRepository? repository})
    : _repository = repository,
      super(const LayoutState());

  final LayoutRepository? _repository;

  Future<void> load() async {
    emit(state.copyWith(isLoading: true));
    final prefs = await _repository?.load() ?? const LayoutPreferences();
    // workspaceTerminalVisible is legacy (bottom dock removed); always ignore.
    emit(
      state.copyWith(
        preferences: prefs.copyWith(workspaceTerminalVisible: false),
        isLoading: false,
      ),
    );
  }

  Future<void> _save(LayoutPreferences preferences) async {
    emit(state.copyWith(preferences: preferences));
    // Keep JSON field for compat but never persist a visible bottom dock.
    await _repository?.save(
      preferences.copyWith(workspaceTerminalVisible: false),
    );
  }

  Future<void> setPreset(LayoutPreset preset) =>
      _save(state.preferences.copyWith(preset: preset));

  Future<void> setRegionVisibility({
    required bool appRailVisible,
    required bool fileTreeVisible,
    bool? gitVisible,
    bool? searchVisible,
    bool? portsVisible,
  }) {
    return _save(
      state.preferences.copyWith(
        appRailVisible: appRailVisible,
        fileTreeVisible: fileTreeVisible,
        gitVisible: gitVisible,
        searchVisible: searchVisible,
        portsVisible: portsVisible,
      ),
    );
  }

  Future<void> setWorkspaceEntryMode(WorkspaceEntryMode mode) =>
      _save(state.preferences.copyWith(workspaceEntryMode: mode));

  Future<void> setLastOpenedWorkspaceId(String workspaceId) => _save(
    state.preferences.copyWith(lastOpenedWorkspaceId: workspaceId.trim()),
  );

  Future<void> setRightToolsWidth(double width) =>
      _save(state.preferences.copyWith(rightToolsWidth: width));

  Future<void> setRightToolsVisible(bool visible) =>
      _save(state.preferences.copyWith(rightToolsVisible: visible));

  Future<void> setSidebarVisible(bool visible) =>
      _save(state.preferences.copyWith(sidebarVisible: visible));

  Future<void> setSidebarWidth(double width) =>
      _save(state.preferences.copyWith(sidebarWidth: width));

  Future<void> setHomeSidebarWidth(double width) =>
      _save(state.preferences.copyWith(homeSidebarWidth: width));

  Future<void> setWorkspaceNavWidth(double width) =>
      _save(state.preferences.copyWith(workspaceNavWidth: width));

  Future<void> setThemeMode(String mode) =>
      _save(state.preferences.copyWith(themeMode: mode));

  /// Sets the colour theme for the light slot (VS Code
  /// `preferredLightColorTheme`).
  Future<void> setLightTheme(String themeId) =>
      _save(state.preferences.copyWith(lightThemeId: themeId));

  /// Sets the colour theme for the dark slot.
  Future<void> setDarkTheme(String themeId) =>
      _save(state.preferences.copyWith(darkThemeId: themeId));

  /// Sets the theme for whichever slot the current [LayoutPreferences.themeMode]
  /// renders from (used by compact pickers that offer one theme row).
  Future<void> setActiveColorTheme(
    String themeId, {
    required bool platformDark,
  }) {
    final slot = switch (state.preferences.themeMode) {
      'light' => false,
      'dark' => true,
      _ => platformDark,
    };
    return _save(
      state.preferences.copyWith(
        lightThemeId: slot ? null : themeId,
        darkThemeId: slot ? themeId : null,
      ),
    );
  }

  Future<void> setUiFontSize(double px) =>
      _save(state.preferences.copyWith(uiFontSize: px));

  /// Whole-UI zoom level (relative preset); independent of font sizes.
  Future<void> setUiZoomScale(String scaleId) => _save(
    state.preferences.copyWith(uiZoomScale: normalizeUiZoomScale(scaleId)),
  );

  Future<void> setUiZoomCustom(double multiplier) => _save(
    state.preferences.copyWith(
      uiZoomScale: 'custom',
      uiZoomCustomMultiplier: clampUiZoomCustomMultiplier(multiplier),
    ),
  );

  double get _currentUiZoomMultiplier => uiZoomMultiplierFor(
    scaleId: state.preferences.uiZoomScale,
    customMultiplier: state.preferences.uiZoomCustomMultiplier,
  );

  /// Steps whole-UI zoom in by [kUiZoomStep], switching to `custom`. The
  /// stored multiplier is the effective zoom (no per-display baseline).
  Future<void> zoomIn() => _stepUiZoom(kUiZoomStep);

  /// See [zoomIn].
  Future<void> zoomOut() => _stepUiZoom(-kUiZoomStep);

  Future<void> _stepUiZoom(double delta) {
    return setUiZoomCustom(clampUiZoom(_currentUiZoomMultiplier + delta));
  }

  /// Resets whole-UI zoom back to 100% (`standard`).
  Future<void> zoomReset() => setUiZoomScale(kDefaultUiZoomScaleId);

  Future<void> toggleSidebar() =>
      setSidebarVisible(!state.preferences.sidebarVisible);

  Future<void> toggleRightTools() {
    return setRightToolsVisible(!state.preferences.rightToolsVisible);
  }

  /// No-op: bottom dock removed; shell lives as center workbench tabs.
  Future<void> toggleWorkspaceTerminal() => Future.value();

  Future<void> setUseCustomTerminalColors(bool value) =>
      _save(state.preferences.copyWith(useCustomTerminalColors: value));

  /// Sets (or replaces) one slot override; [slot] must be a `kTerminalColorSlots`
  /// key and [argb] is coerced opaque by the model sanitizer.
  Future<void> setTerminalColorOverride(String slot, int argb) {
    final next = Map<String, int>.from(state.preferences.terminalColorOverrides)
      ..[slot] = argb;
    return _save(state.preferences.copyWith(terminalColorOverrides: next));
  }

  /// Clears a single slot override (falls back to the theme's value).
  Future<void> clearTerminalColorOverride(String slot) {
    if (!state.preferences.terminalColorOverrides.containsKey(slot)) {
      return Future.value();
    }
    final next = Map<String, int>.from(state.preferences.terminalColorOverrides)
      ..remove(slot);
    return _save(state.preferences.copyWith(terminalColorOverrides: next));
  }

  /// Clears every slot override.
  Future<void> clearTerminalColorOverrides() =>
      _save(state.preferences.copyWith(terminalColorOverrides: const {}));

  Future<void> setLocale(String locale) =>
      _save(state.preferences.copyWith(locale: locale));

  Future<void> setUiFontId(String id) =>
      _save(state.preferences.copyWith(uiFontId: normalizeUiFontId(id)));

  Future<void> setMonoFontId(String id) =>
      _save(state.preferences.copyWith(monoFontId: normalizeMonoFontId(id)));

  Future<void> setMonoFontSize(double px) =>
      _save(state.preferences.copyWith(monoFontSize: px));

  /// No-op: bottom dock removed; keep method for callers / prefs compat.
  Future<void> setWorkspaceTerminalVisible(bool visible) => Future.value();

  Future<void> setWorkspaceTerminalHeight(double height) =>
      _save(state.preferences.copyWith(workspaceTerminalHeight: height));

  Future<void> setMarkdownOpenMode(MarkdownOpenMode mode) =>
      _save(state.preferences.copyWith(markdownOpenMode: mode));

  Future<void> setEditorPreviewTabs(bool enabled) =>
      _save(state.preferences.copyWith(editorPreviewTabs: enabled));

  Future<void> setGitChangesViewMode(GitChangesViewMode mode) =>
      _save(state.preferences.copyWith(gitChangesViewMode: mode));

  Future<void> setEditorWordWrap(bool enabled) =>
      _save(state.preferences.copyWith(editorWordWrap: enabled));

  Future<void> setEditorShowBlameBar(bool enabled) =>
      _save(state.preferences.copyWith(editorShowBlameBar: enabled));

  Future<void> setEditorReloadOnTabActivate(bool enabled) =>
      _save(state.preferences.copyWith(editorReloadOnTabActivate: enabled));

  Future<void> setEditorAutoSave(EditorAutoSaveMode mode) =>
      _save(state.preferences.copyWith(editorAutoSave: mode));
}
