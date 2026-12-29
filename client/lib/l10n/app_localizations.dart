import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_zh.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('zh'),
  ];

  /// No description provided for @copy.
  ///
  /// In en, this message translates to:
  /// **'copy'**
  String get copy;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @appBrandName.
  ///
  /// In en, this message translates to:
  /// **'KiteTerm'**
  String get appBrandName;

  /// No description provided for @settingsPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Manage KiteTerm appearance, sessions and connections.'**
  String get settingsPageSubtitle;

  /// No description provided for @layout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get layout;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @layoutPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Structure controls are global and apply across teams.'**
  String get layoutPageSubtitle;

  /// No description provided for @right.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get right;

  /// No description provided for @bottom.
  ///
  /// In en, this message translates to:
  /// **'Bottom'**
  String get bottom;

  /// No description provided for @rightTools.
  ///
  /// In en, this message translates to:
  /// **'Right Tools'**
  String get rightTools;

  /// No description provided for @rightToolsPanelVisible.
  ///
  /// In en, this message translates to:
  /// **'Show tools panel'**
  String get rightToolsPanelVisible;

  /// No description provided for @rightToolsPanelHidden.
  ///
  /// In en, this message translates to:
  /// **'Hide tools panel'**
  String get rightToolsPanelHidden;

  /// No description provided for @sidebarPanelVisible.
  ///
  /// In en, this message translates to:
  /// **'Show sidebar'**
  String get sidebarPanelVisible;

  /// No description provided for @sidebarPanelHidden.
  ///
  /// In en, this message translates to:
  /// **'Hide sidebar'**
  String get sidebarPanelHidden;

  /// No description provided for @stacked.
  ///
  /// In en, this message translates to:
  /// **'Stacked'**
  String get stacked;

  /// No description provided for @tabs.
  ///
  /// In en, this message translates to:
  /// **'Tabs'**
  String get tabs;

  /// No description provided for @regionVisibility.
  ///
  /// In en, this message translates to:
  /// **'Region Visibility'**
  String get regionVisibility;

  /// No description provided for @visibilityFileTreeHint.
  ///
  /// In en, this message translates to:
  /// **'Show the workspace file tree for quick navigation.'**
  String get visibilityFileTreeHint;

  /// No description provided for @visibilityGitHint.
  ///
  /// In en, this message translates to:
  /// **'Show the source control panel for the current repository.'**
  String get visibilityGitHint;

  /// No description provided for @visibilitySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Show the search tool in the right tools panel.'**
  String get visibilitySearchHint;

  /// No description provided for @searchInFilesLabel.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchInFilesLabel;

  /// No description provided for @searchQueryPlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchQueryPlaceholder;

  /// No description provided for @searchCollapseAllTooltip.
  ///
  /// In en, this message translates to:
  /// **'Collapse all'**
  String get searchCollapseAllTooltip;

  /// No description provided for @searchExpandAllTooltip.
  ///
  /// In en, this message translates to:
  /// **'Expand all'**
  String get searchExpandAllTooltip;

  /// No description provided for @searchRerunTooltip.
  ///
  /// In en, this message translates to:
  /// **'Search again'**
  String get searchRerunTooltip;

  /// No description provided for @searchCaseSensitiveTooltip.
  ///
  /// In en, this message translates to:
  /// **'Match Case'**
  String get searchCaseSensitiveTooltip;

  /// No description provided for @searchWholeWordTooltip.
  ///
  /// In en, this message translates to:
  /// **'Match Whole Word'**
  String get searchWholeWordTooltip;

  /// No description provided for @searchUseRegexTooltip.
  ///
  /// In en, this message translates to:
  /// **'Use Regular Expression'**
  String get searchUseRegexTooltip;

  /// No description provided for @searchIncludePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Include (glob, e.g. *.dart)'**
  String get searchIncludePlaceholder;

  /// No description provided for @searchExcludePlaceholder.
  ///
  /// In en, this message translates to:
  /// **'Exclude (glob, e.g. build/**)'**
  String get searchExcludePlaceholder;

  /// No description provided for @searchResultsSummary.
  ///
  /// In en, this message translates to:
  /// **'{count} results in {files} files'**
  String searchResultsSummary(int count, int files);

  /// No description provided for @searchTruncated.
  ///
  /// In en, this message translates to:
  /// **'Results truncated — refine the query'**
  String get searchTruncated;

  /// No description provided for @searchNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get searchNoResults;

  /// No description provided for @searchScanning.
  ///
  /// In en, this message translates to:
  /// **'Searching…'**
  String get searchScanning;

  /// No description provided for @searchCancelButton.
  ///
  /// In en, this message translates to:
  /// **'Cancel search'**
  String get searchCancelButton;

  /// No description provided for @searchInvalidRegex.
  ///
  /// In en, this message translates to:
  /// **'Invalid regular expression'**
  String get searchInvalidRegex;

  /// No description provided for @searchBuiltinEngineNotice.
  ///
  /// In en, this message translates to:
  /// **'ripgrep not found — using the built-in scan (slower)'**
  String get searchBuiltinEngineNotice;

  /// No description provided for @themeModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Theme mode'**
  String get themeModeTitle;

  /// No description provided for @themeModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Light, dark, or match the operating system appearance.'**
  String get themeModeDescription;

  /// No description provided for @lightThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Light theme'**
  String get lightThemeTitle;

  /// No description provided for @lightThemeDescription.
  ///
  /// In en, this message translates to:
  /// **'Color theme used in light mode — interface, terminal, and file browser all follow it.'**
  String get lightThemeDescription;

  /// No description provided for @darkThemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Dark theme'**
  String get darkThemeTitle;

  /// No description provided for @darkThemeDescription.
  ///
  /// In en, this message translates to:
  /// **'Color theme used in dark mode — interface, terminal, and file browser all follow it.'**
  String get darkThemeDescription;

  /// No description provided for @colorThemeDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Color theme'**
  String get colorThemeDialogTitle;

  /// No description provided for @colorThemeGroupLight.
  ///
  /// In en, this message translates to:
  /// **'Light themes'**
  String get colorThemeGroupLight;

  /// No description provided for @colorThemeGroupDark.
  ///
  /// In en, this message translates to:
  /// **'Dark themes'**
  String get colorThemeGroupDark;

  /// No description provided for @colorThemeGroupImported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get colorThemeGroupImported;

  /// No description provided for @themeVariantLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeVariantLight;

  /// No description provided for @themeVariantDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeVariantDark;

  /// No description provided for @uiFontSizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Interface font size'**
  String get uiFontSizeTitle;

  /// No description provided for @uiFontSizeDescription.
  ///
  /// In en, this message translates to:
  /// **'UI text size in pixels. Icons and controls follow; spacing and the whole-UI zoom are separate.'**
  String get uiFontSizeDescription;

  /// No description provided for @fontUiTitle.
  ///
  /// In en, this message translates to:
  /// **'Interface font'**
  String get fontUiTitle;

  /// No description provided for @fontSizePxSuffix.
  ///
  /// In en, this message translates to:
  /// **'px'**
  String get fontSizePxSuffix;

  /// No description provided for @fontUiDescription.
  ///
  /// In en, this message translates to:
  /// **'UI text. System follows the OS default. Takes effect after restart.'**
  String get fontUiDescription;

  /// No description provided for @fontMonoTitle.
  ///
  /// In en, this message translates to:
  /// **'Monospace font'**
  String get fontMonoTitle;

  /// No description provided for @fontMonoDescription.
  ///
  /// In en, this message translates to:
  /// **'Terminal, editor, and diffs. Takes effect after restart.'**
  String get fontMonoDescription;

  /// No description provided for @monoFontSizeTitle.
  ///
  /// In en, this message translates to:
  /// **'Monospace font size'**
  String get monoFontSizeTitle;

  /// No description provided for @monoFontSizeDescription.
  ///
  /// In en, this message translates to:
  /// **'Font size in pixels for terminal, editor, and diffs.'**
  String get monoFontSizeDescription;

  /// No description provided for @fontChangeAppliesOnRestart.
  ///
  /// In en, this message translates to:
  /// **'Font saved. Restart KiteTerm to apply.'**
  String get fontChangeAppliesOnRestart;

  /// No description provided for @fontOptionSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get fontOptionSystem;

  /// No description provided for @fontOptionNotoSansSc.
  ///
  /// In en, this message translates to:
  /// **'Noto Sans SC'**
  String get fontOptionNotoSansSc;

  /// No description provided for @fontOptionJetbrainsMono.
  ///
  /// In en, this message translates to:
  /// **'JetBrains Mono'**
  String get fontOptionJetbrainsMono;

  /// No description provided for @fontOptionUbuntuSansMono.
  ///
  /// In en, this message translates to:
  /// **'Ubuntu Sans Mono'**
  String get fontOptionUbuntuSansMono;

  /// No description provided for @fontSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search fonts'**
  String get fontSearchHint;

  /// No description provided for @uiZoomTitle.
  ///
  /// In en, this message translates to:
  /// **'Interface zoom'**
  String get uiZoomTitle;

  /// No description provided for @uiZoomDescription.
  ///
  /// In en, this message translates to:
  /// **'Zoom the whole UI together — text, icons, and spacing. Standard is 100%.'**
  String get uiZoomDescription;

  /// No description provided for @uiZoomCompact.
  ///
  /// In en, this message translates to:
  /// **'Small'**
  String get uiZoomCompact;

  /// No description provided for @uiZoomStandard.
  ///
  /// In en, this message translates to:
  /// **'Standard'**
  String get uiZoomStandard;

  /// No description provided for @uiZoomComfortable.
  ///
  /// In en, this message translates to:
  /// **'Large'**
  String get uiZoomComfortable;

  /// No description provided for @uiZoomCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get uiZoomCustom;

  /// No description provided for @uiZoomCustomHint.
  ///
  /// In en, this message translates to:
  /// **'50–200'**
  String get uiZoomCustomHint;

  /// No description provided for @markdownOpenModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Open Markdown as'**
  String get markdownOpenModeTitle;

  /// No description provided for @markdownOpenModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Default view when opening .md files in the editor. Remember lasts for this app session only.'**
  String get markdownOpenModeDescription;

  /// No description provided for @markdownOpenModePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get markdownOpenModePreview;

  /// No description provided for @markdownOpenModeSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get markdownOpenModeSource;

  /// No description provided for @markdownOpenModeRemember.
  ///
  /// In en, this message translates to:
  /// **'Remember last'**
  String get markdownOpenModeRemember;

  /// No description provided for @markdownViewToggleSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get markdownViewToggleSource;

  /// No description provided for @markdownViewTogglePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get markdownViewTogglePreview;

  /// No description provided for @editorPreviewTabsTitle.
  ///
  /// In en, this message translates to:
  /// **'Editor preview tabs'**
  String get editorPreviewTabsTitle;

  /// No description provided for @editorPreviewTabsDescription.
  ///
  /// In en, this message translates to:
  /// **'On: single-click opens reuse one preview tab. Off: every open gets its own tab.'**
  String get editorPreviewTabsDescription;

  /// No description provided for @editorWordWrap.
  ///
  /// In en, this message translates to:
  /// **'Word Wrap'**
  String get editorWordWrap;

  /// No description provided for @editorWordWrapTitle.
  ///
  /// In en, this message translates to:
  /// **'Word wrap'**
  String get editorWordWrapTitle;

  /// No description provided for @editorWordWrapDescription.
  ///
  /// In en, this message translates to:
  /// **'Soft-wrap long lines instead of horizontal scrolling.'**
  String get editorWordWrapDescription;

  /// No description provided for @editorAutoSaveTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto save'**
  String get editorAutoSaveTitle;

  /// No description provided for @editorAutoSaveDescription.
  ///
  /// In en, this message translates to:
  /// **'When dirty editor buffers save automatically.'**
  String get editorAutoSaveDescription;

  /// No description provided for @editorAutoSaveOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get editorAutoSaveOff;

  /// No description provided for @editorAutoSaveAfterDelay.
  ///
  /// In en, this message translates to:
  /// **'After delay'**
  String get editorAutoSaveAfterDelay;

  /// No description provided for @editorAutoSaveFocusChange.
  ///
  /// In en, this message translates to:
  /// **'On tab switch'**
  String get editorAutoSaveFocusChange;

  /// No description provided for @themePresetGraphite.
  ///
  /// In en, this message translates to:
  /// **'Graphite'**
  String get themePresetGraphite;

  /// No description provided for @themePresetOcean.
  ///
  /// In en, this message translates to:
  /// **'Ocean'**
  String get themePresetOcean;

  /// No description provided for @themePresetViolet.
  ///
  /// In en, this message translates to:
  /// **'Violet'**
  String get themePresetViolet;

  /// No description provided for @themePresetAmber.
  ///
  /// In en, this message translates to:
  /// **'Amber'**
  String get themePresetAmber;

  /// No description provided for @themePresetForest.
  ///
  /// In en, this message translates to:
  /// **'Forest'**
  String get themePresetForest;

  /// Colour preset that derives the whole UI scheme from the active terminal theme.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get themePresetTerminal;

  /// No description provided for @languageDescription.
  ///
  /// In en, this message translates to:
  /// **'Language used for menus, buttons, and labels.'**
  String get languageDescription;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @appearanceGroupFonts.
  ///
  /// In en, this message translates to:
  /// **'Fonts and sizes'**
  String get appearanceGroupFonts;

  /// No description provided for @appearanceGroupZoom.
  ///
  /// In en, this message translates to:
  /// **'Display zoom'**
  String get appearanceGroupZoom;

  /// No description provided for @appearanceGroupLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language and region'**
  String get appearanceGroupLanguage;

  /// No description provided for @appearanceGroupEditor.
  ///
  /// In en, this message translates to:
  /// **'Editor behavior'**
  String get appearanceGroupEditor;

  /// No description provided for @workspaceEntryModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Startup view'**
  String get workspaceEntryModeTitle;

  /// No description provided for @workspaceEntryModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Where the app opens after launch.'**
  String get workspaceEntryModeDescription;

  /// No description provided for @workspaceEntryModeHome.
  ///
  /// In en, this message translates to:
  /// **'Home'**
  String get workspaceEntryModeHome;

  /// No description provided for @workspaceEntryModeLastWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Last workspace'**
  String get workspaceEntryModeLastWorkspace;

  /// No description provided for @theme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get theme;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get languageSystem;

  /// No description provided for @languageEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @languageChinese.
  ///
  /// In en, this message translates to:
  /// **'中文'**
  String get languageChinese;

  /// No description provided for @fileTree.
  ///
  /// In en, this message translates to:
  /// **'File Tree'**
  String get fileTree;

  /// No description provided for @sourceControl.
  ///
  /// In en, this message translates to:
  /// **'Source Control'**
  String get sourceControl;

  /// No description provided for @gitStagedChanges.
  ///
  /// In en, this message translates to:
  /// **'Staged Changes'**
  String get gitStagedChanges;

  /// No description provided for @gitChanges.
  ///
  /// In en, this message translates to:
  /// **'Changes'**
  String get gitChanges;

  /// No description provided for @gitNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes'**
  String get gitNoChanges;

  /// No description provided for @gitNotARepository.
  ///
  /// In en, this message translates to:
  /// **'This folder is not a Git repository'**
  String get gitNotARepository;

  /// No description provided for @gitDiff.
  ///
  /// In en, this message translates to:
  /// **'Git diff'**
  String get gitDiff;

  /// No description provided for @mirrorActionsTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal actions'**
  String get mirrorActionsTitle;

  /// No description provided for @mirrorScrollToLatest.
  ///
  /// In en, this message translates to:
  /// **'Scroll to latest'**
  String get mirrorScrollToLatest;

  /// No description provided for @mirrorActionChangedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changed'**
  String mirrorActionChangedCount(int count);

  /// No description provided for @gitNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'Git was not found. Install Git to use source control.'**
  String get gitNotInstalled;

  /// No description provided for @gitCommit.
  ///
  /// In en, this message translates to:
  /// **'Commit'**
  String get gitCommit;

  /// No description provided for @gitCommitMessageHint.
  ///
  /// In en, this message translates to:
  /// **'Message (commit to \"{branch}\")'**
  String gitCommitMessageHint(String branch);

  /// No description provided for @gitStage.
  ///
  /// In en, this message translates to:
  /// **'Stage changes'**
  String get gitStage;

  /// No description provided for @gitUnstage.
  ///
  /// In en, this message translates to:
  /// **'Unstage changes'**
  String get gitUnstage;

  /// No description provided for @gitStageAll.
  ///
  /// In en, this message translates to:
  /// **'Stage all changes'**
  String get gitStageAll;

  /// No description provided for @gitUnstageAll.
  ///
  /// In en, this message translates to:
  /// **'Unstage all changes'**
  String get gitUnstageAll;

  /// No description provided for @gitStageFolder.
  ///
  /// In en, this message translates to:
  /// **'Stage changes in folder'**
  String get gitStageFolder;

  /// No description provided for @gitUnstageFolder.
  ///
  /// In en, this message translates to:
  /// **'Unstage changes in folder'**
  String get gitUnstageFolder;

  /// No description provided for @gitChangesViewModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Changes view'**
  String get gitChangesViewModeTitle;

  /// No description provided for @gitChangesViewModeDescription.
  ///
  /// In en, this message translates to:
  /// **'How the Source Control panel lists changed files.'**
  String get gitChangesViewModeDescription;

  /// No description provided for @gitChangesViewModeTree.
  ///
  /// In en, this message translates to:
  /// **'Tree'**
  String get gitChangesViewModeTree;

  /// No description provided for @gitChangesViewModeFlat.
  ///
  /// In en, this message translates to:
  /// **'Flat'**
  String get gitChangesViewModeFlat;

  /// No description provided for @gitViewModeTreeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Tree view'**
  String get gitViewModeTreeTooltip;

  /// No description provided for @gitViewModeFlatTooltip.
  ///
  /// In en, this message translates to:
  /// **'Flat list'**
  String get gitViewModeFlatTooltip;

  /// No description provided for @scmGitTabTooltip.
  ///
  /// In en, this message translates to:
  /// **'Git'**
  String get scmGitTabTooltip;

  /// No description provided for @scmSvnTabTooltip.
  ///
  /// In en, this message translates to:
  /// **'SVN'**
  String get scmSvnTabTooltip;

  /// No description provided for @treeExpandAllFolders.
  ///
  /// In en, this message translates to:
  /// **'Expand all folders'**
  String get treeExpandAllFolders;

  /// No description provided for @treeCollapseAllFolders.
  ///
  /// In en, this message translates to:
  /// **'Collapse all folders'**
  String get treeCollapseAllFolders;

  /// No description provided for @gitDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard changes'**
  String get gitDiscard;

  /// No description provided for @gitDiscardConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get gitDiscardConfirmTitle;

  /// No description provided for @gitDiscardConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Discard all changes in {path}? This cannot be undone.'**
  String gitDiscardConfirmBody(String path);

  /// No description provided for @gitPush.
  ///
  /// In en, this message translates to:
  /// **'Push'**
  String get gitPush;

  /// No description provided for @gitPull.
  ///
  /// In en, this message translates to:
  /// **'Pull'**
  String get gitPull;

  /// No description provided for @gitRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get gitRefresh;

  /// No description provided for @gitSwitchBranch.
  ///
  /// In en, this message translates to:
  /// **'Switch branch'**
  String get gitSwitchBranch;

  /// No description provided for @gitCreateBranch.
  ///
  /// In en, this message translates to:
  /// **'Create branch'**
  String get gitCreateBranch;

  /// No description provided for @gitNewBranchHint.
  ///
  /// In en, this message translates to:
  /// **'New branch name'**
  String get gitNewBranchHint;

  /// No description provided for @gitError.
  ///
  /// In en, this message translates to:
  /// **'Git: {message}'**
  String gitError(String message);

  /// No description provided for @svnNotInstalled.
  ///
  /// In en, this message translates to:
  /// **'SVN was not found. Install a Subversion client to manage this working copy.'**
  String get svnNotInstalled;

  /// No description provided for @svnUpdate.
  ///
  /// In en, this message translates to:
  /// **'Update from repository'**
  String get svnUpdate;

  /// No description provided for @svnRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get svnRefresh;

  /// No description provided for @svnCommit.
  ///
  /// In en, this message translates to:
  /// **'Commit'**
  String get svnCommit;

  /// No description provided for @svnCommitHint.
  ///
  /// In en, this message translates to:
  /// **'Commit message'**
  String get svnCommitHint;

  /// No description provided for @svnCommitNothingSelected.
  ///
  /// In en, this message translates to:
  /// **'Nothing selected to commit'**
  String get svnCommitNothingSelected;

  /// No description provided for @svnSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String svnSelectedCount(int count);

  /// No description provided for @svnSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all changes'**
  String get svnSelectAll;

  /// No description provided for @svnClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get svnClearSelection;

  /// No description provided for @svnNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes'**
  String get svnNoChanges;

  /// No description provided for @svnOpenDiff.
  ///
  /// In en, this message translates to:
  /// **'Open diff'**
  String get svnOpenDiff;

  /// No description provided for @svnRevertTitle.
  ///
  /// In en, this message translates to:
  /// **'Revert changes?'**
  String get svnRevertTitle;

  /// No description provided for @svnRevertAction.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get svnRevertAction;

  /// No description provided for @svnRevertBody.
  ///
  /// In en, this message translates to:
  /// **'Revert local changes in {count} file(s)? This cannot be undone.'**
  String svnRevertBody(int count);

  /// No description provided for @svnAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to version control'**
  String get svnAdd;

  /// No description provided for @svnExternals.
  ///
  /// In en, this message translates to:
  /// **'Externals ({count})'**
  String svnExternals(int count);

  /// No description provided for @gitAheadBehind.
  ///
  /// In en, this message translates to:
  /// **'↑{ahead} ↓{behind}'**
  String gitAheadBehind(int ahead, int behind);

  /// No description provided for @filterFiles.
  ///
  /// In en, this message translates to:
  /// **'Filter files'**
  String get filterFiles;

  /// No description provided for @workspaces.
  ///
  /// In en, this message translates to:
  /// **'Workspaces'**
  String get workspaces;

  /// No description provided for @newWorkspace.
  ///
  /// In en, this message translates to:
  /// **'New Workspace'**
  String get newWorkspace;

  /// No description provided for @homeWorkspaceMainWindow.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get homeWorkspaceMainWindow;

  /// No description provided for @windowControlMinimize.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get windowControlMinimize;

  /// No description provided for @windowControlMaximize.
  ///
  /// In en, this message translates to:
  /// **'Maximize'**
  String get windowControlMaximize;

  /// No description provided for @windowControlRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore'**
  String get windowControlRestore;

  /// No description provided for @windowControlClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get windowControlClose;

  /// No description provided for @windowControlAlwaysOnTop.
  ///
  /// In en, this message translates to:
  /// **'Always on top'**
  String get windowControlAlwaysOnTop;

  /// No description provided for @homeWorkspaceMyFavorites.
  ///
  /// In en, this message translates to:
  /// **'My favorites'**
  String get homeWorkspaceMyFavorites;

  /// No description provided for @homeWorkspaceRecentVisits.
  ///
  /// In en, this message translates to:
  /// **'Recent'**
  String get homeWorkspaceRecentVisits;

  /// No description provided for @homeWorkspaceAllWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'All workspaces'**
  String get homeWorkspaceAllWorkspaces;

  /// No description provided for @homeWorkspaceNoData.
  ///
  /// In en, this message translates to:
  /// **'No data yet'**
  String get homeWorkspaceNoData;

  /// No description provided for @homeWorkspaceRecentlyClosed.
  ///
  /// In en, this message translates to:
  /// **'Recently closed'**
  String get homeWorkspaceRecentlyClosed;

  /// No description provided for @homeWorkspaceRecentlyClosedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recently closed workspaces'**
  String get homeWorkspaceRecentlyClosedEmpty;

  /// No description provided for @homeWorkspaceSessionsLabel.
  ///
  /// In en, this message translates to:
  /// **'sessions'**
  String get homeWorkspaceSessionsLabel;

  /// No description provided for @homeWorkspaceEmptyWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'No workspaces in this team yet'**
  String get homeWorkspaceEmptyWorkspaces;

  /// No description provided for @homeWorkspaceEmptyWorkspacesHint.
  ///
  /// In en, this message translates to:
  /// **'Create or import a workspace to get started'**
  String get homeWorkspaceEmptyWorkspacesHint;

  /// No description provided for @homeWorkspaceWorkspaceSort.
  ///
  /// In en, this message translates to:
  /// **'Sort workspaces'**
  String get homeWorkspaceWorkspaceSort;

  /// No description provided for @homeWorkspaceWorkspaceSortRecentlyUpdated.
  ///
  /// In en, this message translates to:
  /// **'Recently updated'**
  String get homeWorkspaceWorkspaceSortRecentlyUpdated;

  /// No description provided for @homeWorkspaceWorkspaceSortNameAsc.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get homeWorkspaceWorkspaceSortNameAsc;

  /// No description provided for @homeWorkspaceWorkspaceSortNameDesc.
  ///
  /// In en, this message translates to:
  /// **'Name (Z–A)'**
  String get homeWorkspaceWorkspaceSortNameDesc;

  /// No description provided for @homeWorkspaceWorkspaceSortCreatedDesc.
  ///
  /// In en, this message translates to:
  /// **'Date created'**
  String get homeWorkspaceWorkspaceSortCreatedDesc;

  /// No description provided for @homeWorkspaceWorkspaceSortSessionCountDesc.
  ///
  /// In en, this message translates to:
  /// **'Session count'**
  String get homeWorkspaceWorkspaceSortSessionCountDesc;

  /// No description provided for @homeWorkspaceNewWorkspaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a working directory and name your workspace.'**
  String get homeWorkspaceNewWorkspaceSubtitle;

  /// No description provided for @homeWorkspaceNewWorkspaceDirectoryLabel.
  ///
  /// In en, this message translates to:
  /// **'Workspace directory'**
  String get homeWorkspaceNewWorkspaceDirectoryLabel;

  /// No description provided for @homeWorkspaceNewWorkspaceChooseDirectory.
  ///
  /// In en, this message translates to:
  /// **'Choose folder'**
  String get homeWorkspaceNewWorkspaceChooseDirectory;

  /// No description provided for @homeWorkspaceNewWorkspaceDirectoryHint.
  ///
  /// In en, this message translates to:
  /// **'No directory selected yet'**
  String get homeWorkspaceNewWorkspaceDirectoryHint;

  /// No description provided for @homeWorkspaceNewWorkspaceNameHint.
  ///
  /// In en, this message translates to:
  /// **'Defaults to the folder name'**
  String get homeWorkspaceNewWorkspaceNameHint;

  /// No description provided for @homeWorkspaceCreateWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Create workspace'**
  String get homeWorkspaceCreateWorkspace;

  /// No description provided for @homeWorkspaceCloseWorkspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Close workspace?'**
  String get homeWorkspaceCloseWorkspaceTitle;

  /// No description provided for @homeWorkspaceCloseWorkspaceMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Closing this tab will end 1 running session in this workspace.} other{Closing this tab will end {count} running sessions in this workspace.}}'**
  String homeWorkspaceCloseWorkspaceMessage(int count);

  /// No description provided for @homeWorkspaceCloseWorkspaceConfirm.
  ///
  /// In en, this message translates to:
  /// **'Close & end sessions'**
  String get homeWorkspaceCloseWorkspaceConfirm;

  /// No description provided for @homeWorkspaceWorkspaceManagement.
  ///
  /// In en, this message translates to:
  /// **'Workspace management'**
  String get homeWorkspaceWorkspaceManagement;

  /// No description provided for @homeWorkspaceConversationsSection.
  ///
  /// In en, this message translates to:
  /// **'Conversations'**
  String get homeWorkspaceConversationsSection;

  /// No description provided for @homeWorkspaceWorkspaceSettings.
  ///
  /// In en, this message translates to:
  /// **'Workspace settings'**
  String get homeWorkspaceWorkspaceSettings;

  /// No description provided for @homeWorkspaceWorkspaceSettingsBasicInfo.
  ///
  /// In en, this message translates to:
  /// **'Basic information'**
  String get homeWorkspaceWorkspaceSettingsBasicInfo;

  /// No description provided for @homeWorkspaceWorkspaceId.
  ///
  /// In en, this message translates to:
  /// **'Workspace ID'**
  String get homeWorkspaceWorkspaceId;

  /// No description provided for @deleteWorkspaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Deletes this workspace and all conversations in it. This cannot be undone.'**
  String get deleteWorkspaceSubtitle;

  /// No description provided for @homeWorkspaceNewConversation.
  ///
  /// In en, this message translates to:
  /// **'New Conversation'**
  String get homeWorkspaceNewConversation;

  /// No description provided for @workbenchStripNewMenuTooltip.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get workbenchStripNewMenuTooltip;

  /// No description provided for @newTabTitle.
  ///
  /// In en, this message translates to:
  /// **'New tab'**
  String get newTabTitle;

  /// No description provided for @newTabSearch.
  ///
  /// In en, this message translates to:
  /// **'Search agents or terminal'**
  String get newTabSearch;

  /// No description provided for @newTabPlainShell.
  ///
  /// In en, this message translates to:
  /// **'Plain terminal'**
  String get newTabPlainShell;

  /// No description provided for @newTabNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching options'**
  String get newTabNoMatches;

  /// No description provided for @newTabSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the new tab preference. Your choice still applies this time.'**
  String get newTabSaveFailed;

  /// No description provided for @homeWorkspaceOpenWorkspaceInNewTab.
  ///
  /// In en, this message translates to:
  /// **'Open in new tab'**
  String get homeWorkspaceOpenWorkspaceInNewTab;

  /// No description provided for @homeWorkspaceFavoriteWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Favorite workspace'**
  String get homeWorkspaceFavoriteWorkspace;

  /// No description provided for @homeWorkspaceUnfavoriteWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorites'**
  String get homeWorkspaceUnfavoriteWorkspace;

  /// No description provided for @homeWorkspaceRenameWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Rename workspace'**
  String get homeWorkspaceRenameWorkspace;

  /// No description provided for @homeWorkspaceCloneWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Clone workspace'**
  String get homeWorkspaceCloneWorkspace;

  /// No description provided for @homeWorkspaceCloneWorkspaceDisplayName.
  ///
  /// In en, this message translates to:
  /// **'{name} (copy)'**
  String homeWorkspaceCloneWorkspaceDisplayName(Object name);

  /// No description provided for @homeWorkspaceCloneWorkspaceSuccess.
  ///
  /// In en, this message translates to:
  /// **'Cloned \"{name}\".'**
  String homeWorkspaceCloneWorkspaceSuccess(Object name);

  /// No description provided for @homeWorkspaceCloneWorkspaceFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not clone workspace'**
  String get homeWorkspaceCloneWorkspaceFailed;

  /// No description provided for @create.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get create;

  /// No description provided for @workspacePrimaryPathNotSelected.
  ///
  /// In en, this message translates to:
  /// **'No primary directory selected'**
  String get workspacePrimaryPathNotSelected;

  /// No description provided for @defaultNewChatSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'New Chat'**
  String get defaultNewChatSessionTitle;

  /// No description provided for @sessionStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting session…'**
  String get sessionStarting;

  /// No description provided for @sessionRetryButton.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get sessionRetryButton;

  /// No description provided for @copyFolderPath.
  ///
  /// In en, this message translates to:
  /// **'Copy Folder Path'**
  String get copyFolderPath;

  /// No description provided for @pathCopied.
  ///
  /// In en, this message translates to:
  /// **'Path copied: {path}'**
  String pathCopied(String path);

  /// No description provided for @addWorkspaceDirectory.
  ///
  /// In en, this message translates to:
  /// **'Add directory'**
  String get addWorkspaceDirectory;

  /// No description provided for @workspaceDisplayName.
  ///
  /// In en, this message translates to:
  /// **'Display name'**
  String get workspaceDisplayName;

  /// No description provided for @workspaceIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get workspaceIcon;

  /// No description provided for @workspaceNavUngrouped.
  ///
  /// In en, this message translates to:
  /// **'Ungrouped'**
  String get workspaceNavUngrouped;

  /// No description provided for @workspaceNavNewGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get workspaceNavNewGroup;

  /// No description provided for @workspaceNavAgentWorking.
  ///
  /// In en, this message translates to:
  /// **'Agent working'**
  String get workspaceNavAgentWorking;

  /// No description provided for @workspaceNavAgentWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your approval'**
  String get workspaceNavAgentWaiting;

  /// No description provided for @workspaceNavAgentInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Turn interrupted'**
  String get workspaceNavAgentInterrupted;

  /// No description provided for @workspaceNavAgentDone.
  ///
  /// In en, this message translates to:
  /// **'Turn finished'**
  String get workspaceNavAgentDone;

  /// No description provided for @workspaceNavGroupNameHint.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get workspaceNavGroupNameHint;

  /// No description provided for @workspaceGroupRename.
  ///
  /// In en, this message translates to:
  /// **'Rename group'**
  String get workspaceGroupRename;

  /// No description provided for @workspaceGroupDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete group'**
  String get workspaceGroupDelete;

  /// No description provided for @workspaceGroupAccentColor.
  ///
  /// In en, this message translates to:
  /// **'Group color'**
  String get workspaceGroupAccentColor;

  /// No description provided for @workspaceMoveToGroup.
  ///
  /// In en, this message translates to:
  /// **'Move to group'**
  String get workspaceMoveToGroup;

  /// No description provided for @workspaceRemoveFromGroup.
  ///
  /// In en, this message translates to:
  /// **'Remove from group'**
  String get workspaceRemoveFromGroup;

  /// No description provided for @workspaceDefaultTerminal.
  ///
  /// In en, this message translates to:
  /// **'Default terminal'**
  String get workspaceDefaultTerminal;

  /// No description provided for @workspaceDefaultTerminalGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global default'**
  String get workspaceDefaultTerminalGlobal;

  /// No description provided for @workspaceAccentColor.
  ///
  /// In en, this message translates to:
  /// **'Accent color'**
  String get workspaceAccentColor;

  /// No description provided for @workspaceMoveUp.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get workspaceMoveUp;

  /// No description provided for @workspaceMoveDown.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get workspaceMoveDown;

  /// No description provided for @workspaceIconPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose workspace icon'**
  String get workspaceIconPickerTitle;

  /// No description provided for @workspaceIconUseDefault.
  ///
  /// In en, this message translates to:
  /// **'Use default'**
  String get workspaceIconUseDefault;

  /// No description provided for @workspaceIconUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload icon'**
  String get workspaceIconUpload;

  /// No description provided for @workspaceSessionCount.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get workspaceSessionCount;

  /// No description provided for @workspaceCreatedAt.
  ///
  /// In en, this message translates to:
  /// **'Created'**
  String get workspaceCreatedAt;

  /// No description provided for @workspaceUpdatedAt.
  ///
  /// In en, this message translates to:
  /// **'Updated'**
  String get workspaceUpdatedAt;

  /// No description provided for @workspaceDirectoryAlreadyAdded.
  ///
  /// In en, this message translates to:
  /// **'This directory is already in the workspace.'**
  String get workspaceDirectoryAlreadyAdded;

  /// No description provided for @workspaceQuickOpenScope.
  ///
  /// In en, this message translates to:
  /// **'Quick-open search scope'**
  String get workspaceQuickOpenScope;

  /// No description provided for @workspaceQuickOpenScopeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ctrl+P indexes the workspace folders. Exclude large directories from the index, or restore subdirectories under an excluded one. Paths are relative to the workspace folder.'**
  String get workspaceQuickOpenScopeSubtitle;

  /// No description provided for @workspaceQuickOpenScopeExcludedTitle.
  ///
  /// In en, this message translates to:
  /// **'Excluded directories'**
  String get workspaceQuickOpenScopeExcludedTitle;

  /// No description provided for @workspaceQuickOpenScopeExcludedHint.
  ///
  /// In en, this message translates to:
  /// **'These directories never enter the quick-open index.'**
  String get workspaceQuickOpenScopeExcludedHint;

  /// No description provided for @workspaceQuickOpenScopeIncludedTitle.
  ///
  /// In en, this message translates to:
  /// **'Restored directories'**
  String get workspaceQuickOpenScopeIncludedTitle;

  /// No description provided for @workspaceQuickOpenScopeIncludedHint.
  ///
  /// In en, this message translates to:
  /// **'Subdirectories under an excluded directory that stay searchable.'**
  String get workspaceQuickOpenScopeIncludedHint;

  /// No description provided for @workspaceQuickOpenScopeEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing configured yet.'**
  String get workspaceQuickOpenScopeEmpty;

  /// No description provided for @workspaceQuickOpenScopeAddPathHint.
  ///
  /// In en, this message translates to:
  /// **'Relative path, e.g. common/convertor'**
  String get workspaceQuickOpenScopeAddPathHint;

  /// No description provided for @workspaceQuickOpenScopeBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get workspaceQuickOpenScopeBrowse;

  /// No description provided for @workspaceQuickOpenScopeDuplicate.
  ///
  /// In en, this message translates to:
  /// **'This directory is already in the list.'**
  String get workspaceQuickOpenScopeDuplicate;

  /// No description provided for @workspaceQuickOpenScopeOrphanInclude.
  ///
  /// In en, this message translates to:
  /// **'Not under any excluded directory — this rule has no effect.'**
  String get workspaceQuickOpenScopeOrphanInclude;

  /// No description provided for @workspaceQuickOpenScopeIncludeMatchesExclude.
  ///
  /// In en, this message translates to:
  /// **'Identical to an excluded directory — it stays excluded.'**
  String get workspaceQuickOpenScopeIncludeMatchesExclude;

  /// No description provided for @workspaceQuickOpenScopeOutsideRoot.
  ///
  /// In en, this message translates to:
  /// **'The picked directory is outside the workspace folder.'**
  String get workspaceQuickOpenScopeOutsideRoot;

  /// No description provided for @workspaceQuickOpenScopeNoFolder.
  ///
  /// In en, this message translates to:
  /// **'The workspace has no folder to browse.'**
  String get workspaceQuickOpenScopeNoFolder;

  /// No description provided for @workspaceQuickOpenScopeAutoSave.
  ///
  /// In en, this message translates to:
  /// **'Changes save immediately.'**
  String get workspaceQuickOpenScopeAutoSave;

  /// No description provided for @workspaceQuickOpenScopeExport.
  ///
  /// In en, this message translates to:
  /// **'Export'**
  String get workspaceQuickOpenScopeExport;

  /// No description provided for @workspaceQuickOpenScopeImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get workspaceQuickOpenScopeImport;

  /// No description provided for @workspaceQuickOpenScopeExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Search scope exported.'**
  String get workspaceQuickOpenScopeExportSuccess;

  /// No description provided for @workspaceQuickOpenScopeExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export the search scope.'**
  String get workspaceQuickOpenScopeExportFailed;

  /// No description provided for @workspaceQuickOpenScopeImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Search scope imported.'**
  String get workspaceQuickOpenScopeImportSuccess;

  /// No description provided for @workspaceQuickOpenScopeImportInvalid.
  ///
  /// In en, this message translates to:
  /// **'Not a valid search-scope file.'**
  String get workspaceQuickOpenScopeImportInvalid;

  /// No description provided for @workspaceQuickOpenScopeSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the search scope: {error}'**
  String workspaceQuickOpenScopeSaveFailed(String error);

  /// No description provided for @remoteDirectoryBrowserTitle.
  ///
  /// In en, this message translates to:
  /// **'Browse remote directory'**
  String get remoteDirectoryBrowserTitle;

  /// No description provided for @remoteDirectoryBrowserUpOneLevel.
  ///
  /// In en, this message translates to:
  /// **'Up one level'**
  String get remoteDirectoryBrowserUpOneLevel;

  /// No description provided for @remoteDirectoryBrowserUseThisDirectory.
  ///
  /// In en, this message translates to:
  /// **'Use this directory'**
  String get remoteDirectoryBrowserUseThisDirectory;

  /// No description provided for @remoteDirectoryBrowserTypePathLabel.
  ///
  /// In en, this message translates to:
  /// **'Or type a path'**
  String get remoteDirectoryBrowserTypePathLabel;

  /// No description provided for @remoteDirectoryBrowserTypePathHint.
  ///
  /// In en, this message translates to:
  /// **'~/work/workspace'**
  String get remoteDirectoryBrowserTypePathHint;

  /// No description provided for @remoteDirectoryBrowserUseTypedPath.
  ///
  /// In en, this message translates to:
  /// **'Use path'**
  String get remoteDirectoryBrowserUseTypedPath;

  /// No description provided for @remoteDirectoryBrowserError.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t open the remote directory. You can still type a path below.'**
  String get remoteDirectoryBrowserError;

  /// No description provided for @remoteDirectoryBrowserEmpty.
  ///
  /// In en, this message translates to:
  /// **'No subdirectories here'**
  String get remoteDirectoryBrowserEmpty;

  /// No description provided for @fuzzyDirectoryPickerTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a directory'**
  String get fuzzyDirectoryPickerTitle;

  /// No description provided for @fuzzyDirectoryPickerFilterHint.
  ///
  /// In en, this message translates to:
  /// **'Fuzzy-search folders here'**
  String get fuzzyDirectoryPickerFilterHint;

  /// No description provided for @fuzzyDirectoryPickerNoMatch.
  ///
  /// In en, this message translates to:
  /// **'No folders match'**
  String get fuzzyDirectoryPickerNoMatch;

  /// No description provided for @fuzzyDirectoryPickerError.
  ///
  /// In en, this message translates to:
  /// **'Failed to list this directory'**
  String get fuzzyDirectoryPickerError;

  /// No description provided for @deleteWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Delete Workspace'**
  String get deleteWorkspace;

  /// No description provided for @deleteWorkspaceConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete workspace \"{name}\" and all its sessions? This cannot be undone.'**
  String deleteWorkspaceConfirm(String name);

  /// No description provided for @renameConversation.
  ///
  /// In en, this message translates to:
  /// **'Rename conversation'**
  String get renameConversation;

  /// No description provided for @deleteConversation.
  ///
  /// In en, this message translates to:
  /// **'Delete conversation'**
  String get deleteConversation;

  /// No description provided for @pinConversation.
  ///
  /// In en, this message translates to:
  /// **'Pin conversation'**
  String get pinConversation;

  /// No description provided for @unpinConversation.
  ///
  /// In en, this message translates to:
  /// **'Unpin conversation'**
  String get unpinConversation;

  /// No description provided for @renameConversationTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename Conversation'**
  String get renameConversationTitle;

  /// No description provided for @conversationName.
  ///
  /// In en, this message translates to:
  /// **'Conversation name'**
  String get conversationName;

  /// No description provided for @renameTerminalTab.
  ///
  /// In en, this message translates to:
  /// **'Rename terminal'**
  String get renameTerminalTab;

  /// No description provided for @renameTerminalTabTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename Terminal'**
  String get renameTerminalTabTitle;

  /// No description provided for @terminalName.
  ///
  /// In en, this message translates to:
  /// **'Terminal name'**
  String get terminalName;

  /// No description provided for @closeTab.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get closeTab;

  /// No description provided for @closeOtherTabs.
  ///
  /// In en, this message translates to:
  /// **'Close Others'**
  String get closeOtherTabs;

  /// No description provided for @closeRightTabs.
  ///
  /// In en, this message translates to:
  /// **'Close to the Right'**
  String get closeRightTabs;

  /// No description provided for @session.
  ///
  /// In en, this message translates to:
  /// **'Session'**
  String get session;

  /// No description provided for @sessionPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Configure shell session launch, terminal behavior, and storage backend.'**
  String get sessionPageSubtitle;

  /// No description provided for @sshProfilesSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH servers'**
  String get sshProfilesSettingsTitle;

  /// No description provided for @sshProfilesPageTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH remote hosts'**
  String get sshProfilesPageTitle;

  /// No description provided for @sshProfilesPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Connect to existing machines over SSH for files, terminals, Git, and workspaces.'**
  String get sshProfilesPageSubtitle;

  /// No description provided for @sshProfilesTargetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Targets'**
  String get sshProfilesTargetsTitle;

  /// No description provided for @sshProfilesTargetsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Add a remote host to connect from KiteTerm.'**
  String get sshProfilesTargetsSubtitle;

  /// No description provided for @sshProfilesImport.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get sshProfilesImport;

  /// No description provided for @sshProfilesImportUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Import from ~/.ssh/config is not available yet.'**
  String get sshProfilesImportUnavailable;

  /// No description provided for @sshProfilesAddTarget.
  ///
  /// In en, this message translates to:
  /// **'Add target'**
  String get sshProfilesAddTarget;

  /// No description provided for @sshProfilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No SSH targets configured.'**
  String get sshProfilesEmpty;

  /// No description provided for @sshProfileStatusDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Disconnected'**
  String get sshProfileStatusDisconnected;

  /// No description provided for @sshProfileStatusConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get sshProfileStatusConnecting;

  /// No description provided for @sshProfileStatusConnected.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get sshProfileStatusConnected;

  /// No description provided for @sshProfileStatusError.
  ///
  /// In en, this message translates to:
  /// **'Error'**
  String get sshProfileStatusError;

  /// No description provided for @sshProfileStatusReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get sshProfileStatusReconnecting;

  /// No description provided for @sshProfileStatusAuthFailed.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get sshProfileStatusAuthFailed;

  /// No description provided for @sshProfileTest.
  ///
  /// In en, this message translates to:
  /// **'Test'**
  String get sshProfileTest;

  /// No description provided for @sshProfileConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get sshProfileConnect;

  /// No description provided for @sshProfileDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get sshProfileDisconnect;

  /// No description provided for @sshProfileEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get sshProfileEdit;

  /// No description provided for @sshProfileDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get sshProfileDelete;

  /// No description provided for @sshProfileRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get sshProfileRefresh;

  /// No description provided for @sshProfileTestSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get sshProfileTestSuccess;

  /// No description provided for @sshProfileTestFailedHostKey.
  ///
  /// In en, this message translates to:
  /// **'Host key was not trusted'**
  String get sshProfileTestFailedHostKey;

  /// No description provided for @sshProfileTestFailedAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication failed'**
  String get sshProfileTestFailedAuth;

  /// No description provided for @sshProfileTestFailedAborted.
  ///
  /// In en, this message translates to:
  /// **'Connection closed before login: {detail}'**
  String sshProfileTestFailedAborted(String detail);

  /// No description provided for @sshProfileTestFailedDetail.
  ///
  /// In en, this message translates to:
  /// **'Connection test failed: {detail}'**
  String sshProfileTestFailedDetail(String detail);

  /// No description provided for @sshProfileConnectSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connected to {host}'**
  String sshProfileConnectSuccess(String host);

  /// No description provided for @sshHostKeyUnknownTitle.
  ///
  /// In en, this message translates to:
  /// **'Verify SSH host key'**
  String get sshHostKeyUnknownTitle;

  /// No description provided for @sshHostKeyUnknownBody.
  ///
  /// In en, this message translates to:
  /// **'KiteTerm has not seen {host} before. Confirm the fingerprint matches this machine before trusting it.'**
  String sshHostKeyUnknownBody(String host);

  /// No description provided for @sshHostKeyMismatchTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH host key changed'**
  String get sshHostKeyMismatchTitle;

  /// No description provided for @sshHostKeyMismatchBody.
  ///
  /// In en, this message translates to:
  /// **'The host key for {host} does not match the one KiteTerm saved earlier. This can happen after a reinstall — or if someone is intercepting the connection.'**
  String sshHostKeyMismatchBody(String host);

  /// No description provided for @sshHostKeyFingerprintLabel.
  ///
  /// In en, this message translates to:
  /// **'Fingerprint'**
  String get sshHostKeyFingerprintLabel;

  /// No description provided for @sshHostKeyPreviousFingerprintLabel.
  ///
  /// In en, this message translates to:
  /// **'Previously trusted'**
  String get sshHostKeyPreviousFingerprintLabel;

  /// No description provided for @sshHostKeyKeyTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Key type: {keyType}'**
  String sshHostKeyKeyTypeLabel(String keyType);

  /// No description provided for @sshHostKeyTrust.
  ///
  /// In en, this message translates to:
  /// **'Trust and continue'**
  String get sshHostKeyTrust;

  /// No description provided for @sshHostKeyReplaceTrust.
  ///
  /// In en, this message translates to:
  /// **'Replace and trust'**
  String get sshHostKeyReplaceTrust;

  /// No description provided for @sshProfileFormTitleNew.
  ///
  /// In en, this message translates to:
  /// **'New SSH target'**
  String get sshProfileFormTitleNew;

  /// No description provided for @sshProfileFormTitleEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit SSH target'**
  String get sshProfileFormTitleEdit;

  /// No description provided for @sshProfileFormLabel.
  ///
  /// In en, this message translates to:
  /// **'Label'**
  String get sshProfileFormLabel;

  /// No description provided for @sshProfileFormLabelHint.
  ///
  /// In en, this message translates to:
  /// **'My server'**
  String get sshProfileFormLabelHint;

  /// No description provided for @sshProfileFormHost.
  ///
  /// In en, this message translates to:
  /// **'Host or alias'**
  String get sshProfileFormHost;

  /// No description provided for @sshProfileFormHostHint.
  ///
  /// In en, this message translates to:
  /// **'server, deploy@server:2222'**
  String get sshProfileFormHostHint;

  /// No description provided for @sshProfileFormUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get sshProfileFormUsername;

  /// No description provided for @sshProfileFormUsernameHint.
  ///
  /// In en, this message translates to:
  /// **'deploy'**
  String get sshProfileFormUsernameHint;

  /// No description provided for @sshProfileFormPort.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get sshProfileFormPort;

  /// No description provided for @sshProfileFormPortInvalid.
  ///
  /// In en, this message translates to:
  /// **'Port must be between 1 and 65535'**
  String get sshProfileFormPortInvalid;

  /// No description provided for @sshProfileFormIdentityFile.
  ///
  /// In en, this message translates to:
  /// **'Identity file'**
  String get sshProfileFormIdentityFile;

  /// No description provided for @sshProfileFormIdentityFileHint.
  ///
  /// In en, this message translates to:
  /// **'~/.ssh/id_ed25519'**
  String get sshProfileFormIdentityFileHint;

  /// No description provided for @sshProfileFormIdentityFileHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional. Reads the private key from disk when set.'**
  String get sshProfileFormIdentityFileHelper;

  /// No description provided for @sshProfileFormIdentityFileBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse…'**
  String get sshProfileFormIdentityFileBrowse;

  /// No description provided for @sshProfileFormIdentityFileMissing.
  ///
  /// In en, this message translates to:
  /// **'Identity file not found'**
  String get sshProfileFormIdentityFileMissing;

  /// No description provided for @sshProfileFormPassphrase.
  ///
  /// In en, this message translates to:
  /// **'Key passphrase'**
  String get sshProfileFormPassphrase;

  /// No description provided for @sshProfileFormPassphraseHint.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get sshProfileFormPassphraseHint;

  /// No description provided for @sshProfileFormPassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get sshProfileFormPassword;

  /// No description provided for @sshProfileFormPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Use when no identity file is set'**
  String get sshProfileFormPasswordHint;

  /// No description provided for @sshProfileFormPasswordHintEdit.
  ///
  /// In en, this message translates to:
  /// **'Leave empty to keep saved password'**
  String get sshProfileFormPasswordHintEdit;

  /// No description provided for @sshProfileFormPasswordHelper.
  ///
  /// In en, this message translates to:
  /// **'Optional if an identity file is provided.'**
  String get sshProfileFormPasswordHelper;

  /// No description provided for @sshProfileFormCredentialRequired.
  ///
  /// In en, this message translates to:
  /// **'Provide an identity file or password.'**
  String get sshProfileFormCredentialRequired;

  /// No description provided for @sshProfileFormFieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get sshProfileFormFieldRequired;

  /// No description provided for @sshProfileSelectorManage.
  ///
  /// In en, this message translates to:
  /// **'Manage SSH servers…'**
  String get sshProfileSelectorManage;

  /// No description provided for @sshDefaultWorkingDirectoryTitle.
  ///
  /// In en, this message translates to:
  /// **'SSH default working directory'**
  String get sshDefaultWorkingDirectoryTitle;

  /// No description provided for @sshDefaultWorkingDirectorySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Remote working directory used when the SSH launch has no workspace path; leave empty to skip changing directory.'**
  String get sshDefaultWorkingDirectorySubtitle;

  /// No description provided for @cliExecutablePathReset.
  ///
  /// In en, this message translates to:
  /// **'Reset'**
  String get cliExecutablePathReset;

  /// No description provided for @terminalFind.
  ///
  /// In en, this message translates to:
  /// **'Find in terminal'**
  String get terminalFind;

  /// No description provided for @terminalFindNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get terminalFindNoResults;

  /// Shown when a dragged file lives on a different machine than the terminal it was dropped on.
  ///
  /// In en, this message translates to:
  /// **'Can\'t drop a local file onto a remote terminal'**
  String get terminalDropCrossMachineRejected;

  /// No description provided for @editorSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get editorSave;

  /// No description provided for @editorCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get editorCut;

  /// No description provided for @editorCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get editorCopy;

  /// No description provided for @editorCopyAsAiContext.
  ///
  /// In en, this message translates to:
  /// **'Copy as AI context'**
  String get editorCopyAsAiContext;

  /// No description provided for @editorPaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get editorPaste;

  /// No description provided for @editorSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get editorSelectAll;

  /// No description provided for @editorUndoEdit.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get editorUndoEdit;

  /// No description provided for @editorRedoEdit.
  ///
  /// In en, this message translates to:
  /// **'Redo'**
  String get editorRedoEdit;

  /// No description provided for @editorSendToAgent.
  ///
  /// In en, this message translates to:
  /// **'Send to agent'**
  String get editorSendToAgent;

  /// No description provided for @editorCopyPathWithLines.
  ///
  /// In en, this message translates to:
  /// **'Copy path with line numbers'**
  String get editorCopyPathWithLines;

  /// No description provided for @agentReferenceSent.
  ///
  /// In en, this message translates to:
  /// **'Reference sent to the active terminal'**
  String get agentReferenceSent;

  /// No description provided for @agentReferenceNoSession.
  ///
  /// In en, this message translates to:
  /// **'No running session terminal in this workspace'**
  String get agentReferenceNoSession;

  /// No description provided for @agentReferenceNoRoot.
  ///
  /// In en, this message translates to:
  /// **'This file is outside the workspace folders'**
  String get agentReferenceNoRoot;

  /// No description provided for @agentReferenceCrossMachine.
  ///
  /// In en, this message translates to:
  /// **'This file lives on a different machine than the terminal'**
  String get agentReferenceCrossMachine;

  /// No description provided for @editorRevertChanges.
  ///
  /// In en, this message translates to:
  /// **'Revert changes'**
  String get editorRevertChanges;

  /// No description provided for @editorUnsavedChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get editorUnsavedChangesTitle;

  /// No description provided for @editorUnsavedChangesDiscardMultiple.
  ///
  /// In en, this message translates to:
  /// **'Discard unsaved changes in {count} file(s)?'**
  String editorUnsavedChangesDiscardMultiple(int count);

  /// No description provided for @editorDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get editorDiscard;

  /// No description provided for @editorNotReady.
  ///
  /// In en, this message translates to:
  /// **'Editor not ready'**
  String get editorNotReady;

  /// No description provided for @editorGotoLineTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to Line'**
  String get editorGotoLineTitle;

  /// No description provided for @editorGotoSymbolTitle.
  ///
  /// In en, this message translates to:
  /// **'Go to Symbol'**
  String get editorGotoSymbolTitle;

  /// No description provided for @editorGotoSymbolHint.
  ///
  /// In en, this message translates to:
  /// **'Filter symbols…'**
  String get editorGotoSymbolHint;

  /// No description provided for @editorGotoSymbolNone.
  ///
  /// In en, this message translates to:
  /// **'No symbols found in this file.'**
  String get editorGotoSymbolNone;

  /// No description provided for @editorGotoLineRangeHint.
  ///
  /// In en, this message translates to:
  /// **'Enter a line number between 1 and {total}'**
  String editorGotoLineRangeHint(int total);

  /// No description provided for @editorGotoLineSubmit.
  ///
  /// In en, this message translates to:
  /// **'Go'**
  String get editorGotoLineSubmit;

  /// No description provided for @editorBinaryFileHint.
  ///
  /// In en, this message translates to:
  /// **'Binary files open with the system default app.'**
  String get editorBinaryFileHint;

  /// No description provided for @editorFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'File not found'**
  String get editorFileNotFound;

  /// No description provided for @editorFileTooLarge.
  ///
  /// In en, this message translates to:
  /// **'File is too large to edit in KiteTerm (max 2 MB).'**
  String get editorFileTooLarge;

  /// No description provided for @editorImageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Image is too large to preview in KiteTerm (max 25 MB).'**
  String get editorImageTooLarge;

  /// No description provided for @editorImageDecodeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not decode this image.'**
  String get editorImageDecodeFailed;

  /// No description provided for @editorCouldNotReadFile.
  ///
  /// In en, this message translates to:
  /// **'Could not read file'**
  String get editorCouldNotReadFile;

  /// No description provided for @editorFileReadOnly.
  ///
  /// In en, this message translates to:
  /// **'File is read-only'**
  String get editorFileReadOnly;

  /// No description provided for @editorFindHint.
  ///
  /// In en, this message translates to:
  /// **'Find'**
  String get editorFindHint;

  /// No description provided for @editorReplaceHint.
  ///
  /// In en, this message translates to:
  /// **'Replace with'**
  String get editorReplaceHint;

  /// No description provided for @editorFindToggleReplace.
  ///
  /// In en, this message translates to:
  /// **'Toggle replace'**
  String get editorFindToggleReplace;

  /// No description provided for @editorFindPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous match'**
  String get editorFindPrevious;

  /// No description provided for @editorFindNext.
  ///
  /// In en, this message translates to:
  /// **'Next match'**
  String get editorFindNext;

  /// No description provided for @editorFindClose.
  ///
  /// In en, this message translates to:
  /// **'Close find'**
  String get editorFindClose;

  /// No description provided for @editorFindReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get editorFindReplace;

  /// No description provided for @editorFindReplaceAll.
  ///
  /// In en, this message translates to:
  /// **'Replace all'**
  String get editorFindReplaceAll;

  /// No description provided for @editorFindNoResults.
  ///
  /// In en, this message translates to:
  /// **'No results'**
  String get editorFindNoResults;

  /// No description provided for @editorFindCaseSensitive.
  ///
  /// In en, this message translates to:
  /// **'Match case'**
  String get editorFindCaseSensitive;

  /// No description provided for @editorFindRegex.
  ///
  /// In en, this message translates to:
  /// **'Regular expression'**
  String get editorFindRegex;

  /// No description provided for @editorSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Save failed: {error}'**
  String editorSaveFailed(String error);

  /// No description provided for @fileTreeRevealActiveFile.
  ///
  /// In en, this message translates to:
  /// **'Reveal active file'**
  String get fileTreeRevealActiveFile;

  /// No description provided for @fileTreeRevealInTree.
  ///
  /// In en, this message translates to:
  /// **'Reveal in file tree'**
  String get fileTreeRevealInTree;

  /// No description provided for @fileTreeRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get fileTreeRefresh;

  /// No description provided for @fileTreeShowFilter.
  ///
  /// In en, this message translates to:
  /// **'Show file filter'**
  String get fileTreeShowFilter;

  /// No description provided for @fileTreeHideFilter.
  ///
  /// In en, this message translates to:
  /// **'Hide file filter'**
  String get fileTreeHideFilter;

  /// No description provided for @fileTreeRevealFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot reveal this file in the file tree'**
  String get fileTreeRevealFailed;

  /// No description provided for @fileTreeOpenWithSystemApp.
  ///
  /// In en, this message translates to:
  /// **'Open with system app'**
  String get fileTreeOpenWithSystemApp;

  /// No description provided for @fileTreeCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy path'**
  String get fileTreeCopyPath;

  /// No description provided for @fileTreeDeleteItemTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get fileTreeDeleteItemTitle;

  /// No description provided for @fileTreeDeleteItemConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete \"{name}\"?'**
  String fileTreeDeleteItemConfirm(String name);

  /// No description provided for @fileTreeNewFile.
  ///
  /// In en, this message translates to:
  /// **'New File'**
  String get fileTreeNewFile;

  /// No description provided for @fileTreeNewFolder.
  ///
  /// In en, this message translates to:
  /// **'New Folder'**
  String get fileTreeNewFolder;

  /// No description provided for @fileTreeCreateNameHint.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get fileTreeCreateNameHint;

  /// No description provided for @fileTreeCut.
  ///
  /// In en, this message translates to:
  /// **'Cut'**
  String get fileTreeCut;

  /// No description provided for @fileTreeCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get fileTreeCopy;

  /// No description provided for @fileTreePaste.
  ///
  /// In en, this message translates to:
  /// **'Paste'**
  String get fileTreePaste;

  /// No description provided for @fileTreeRename.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get fileTreeRename;

  /// No description provided for @fileTreeRenameTitle.
  ///
  /// In en, this message translates to:
  /// **'Rename'**
  String get fileTreeRenameTitle;

  /// No description provided for @fileTreeOpenInFileManager.
  ///
  /// In en, this message translates to:
  /// **'Reveal in File Manager'**
  String get fileTreeOpenInFileManager;

  /// No description provided for @fileTreeOpenInTerminal.
  ///
  /// In en, this message translates to:
  /// **'Open in Terminal'**
  String get fileTreeOpenInTerminal;

  /// No description provided for @fileTreeCopyRelativePath.
  ///
  /// In en, this message translates to:
  /// **'Copy relative path'**
  String get fileTreeCopyRelativePath;

  /// No description provided for @fileTabReloadFromDisk.
  ///
  /// In en, this message translates to:
  /// **'Refresh from disk'**
  String get fileTabReloadFromDisk;

  /// No description provided for @editorShowBlameBarTitle.
  ///
  /// In en, this message translates to:
  /// **'Blame bar'**
  String get editorShowBlameBarTitle;

  /// No description provided for @editorShowBlameBarDescription.
  ///
  /// In en, this message translates to:
  /// **'Show the caret line\'s git blame in the workspace status bar (applies to all workspaces)'**
  String get editorShowBlameBarDescription;

  /// No description provided for @editorReloadOnTabActivateTitle.
  ///
  /// In en, this message translates to:
  /// **'Reload on tab activation'**
  String get editorReloadOnTabActivateTitle;

  /// No description provided for @editorReloadOnTabActivateDescription.
  ///
  /// In en, this message translates to:
  /// **'Switching back to a file tab re-reads it from disk when it changed outside the app and has no unsaved edits. Files with unsaved edits are left alone.'**
  String get editorReloadOnTabActivateDescription;

  /// No description provided for @blameNoHistory.
  ///
  /// In en, this message translates to:
  /// **'No blame available for this line'**
  String get blameNoHistory;

  /// No description provided for @blameNotCommittedYet.
  ///
  /// In en, this message translates to:
  /// **'Not committed yet'**
  String get blameNotCommittedYet;

  /// No description provided for @blameUnknownAuthor.
  ///
  /// In en, this message translates to:
  /// **'Unknown author'**
  String get blameUnknownAuthor;

  /// No description provided for @blameUnknownDate.
  ///
  /// In en, this message translates to:
  /// **'unknown date'**
  String get blameUnknownDate;

  /// No description provided for @blameLineSummary.
  ///
  /// In en, this message translates to:
  /// **'{author} ({ago}), {subject}'**
  String blameLineSummary(String author, String ago, String subject);

  /// No description provided for @blameLineTooltip.
  ///
  /// In en, this message translates to:
  /// **'{hash} · {author} <{email}> · {date}'**
  String blameLineTooltip(
    String hash,
    String author,
    String email,
    String date,
  );

  /// No description provided for @blameTimeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} d ago'**
  String blameTimeDaysAgo(int days);

  /// No description provided for @blameTimeMonthsAgo.
  ///
  /// In en, this message translates to:
  /// **'{months} mo ago'**
  String blameTimeMonthsAgo(int months);

  /// No description provided for @blameTimeYearsAgo.
  ///
  /// In en, this message translates to:
  /// **'{years} y ago'**
  String blameTimeYearsAgo(int years);

  /// No description provided for @fileTabReloadDone.
  ///
  /// In en, this message translates to:
  /// **'File refreshed'**
  String get fileTabReloadDone;

  /// No description provided for @fileTabReloadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to refresh file'**
  String get fileTabReloadFailed;

  /// No description provided for @fileTabReloadDirtyTitle.
  ///
  /// In en, this message translates to:
  /// **'Unsaved changes'**
  String get fileTabReloadDirtyTitle;

  /// No description provided for @fileTabReloadDirtyMessage.
  ///
  /// In en, this message translates to:
  /// **'This file has unsaved changes. Refreshing from disk discards them.'**
  String get fileTabReloadDirtyMessage;

  /// No description provided for @fileTabReloadDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard and refresh'**
  String get fileTabReloadDiscard;

  /// No description provided for @workspaceStatusBarChanges.
  ///
  /// In en, this message translates to:
  /// **'{count} changed files'**
  String workspaceStatusBarChanges(int count);

  /// No description provided for @workspaceStatusBarCaret.
  ///
  /// In en, this message translates to:
  /// **'Ln {line}, Col {column}'**
  String workspaceStatusBarCaret(int line, int column);

  /// No description provided for @workspaceStatusBarUnsaved.
  ///
  /// In en, this message translates to:
  /// **'Unsaved'**
  String get workspaceStatusBarUnsaved;

  /// No description provided for @workspaceStatusBarBlameLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading blame…'**
  String get workspaceStatusBarBlameLoading;

  /// No description provided for @fileTreeSearchScope.
  ///
  /// In en, this message translates to:
  /// **'Search scope'**
  String get fileTreeSearchScope;

  /// No description provided for @fileTreeSearchScopeExclude.
  ///
  /// In en, this message translates to:
  /// **'Exclude from search scope'**
  String get fileTreeSearchScopeExclude;

  /// No description provided for @fileTreeSearchScopeInclude.
  ///
  /// In en, this message translates to:
  /// **'Add to search scope'**
  String get fileTreeSearchScopeInclude;

  /// No description provided for @fileTreeSearchScopeRootNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'The workspace root itself can\'t be a search-scope rule.'**
  String get fileTreeSearchScopeRootNotAllowed;

  /// No description provided for @fileTreeSearchScopeExcluded.
  ///
  /// In en, this message translates to:
  /// **'Excluded from search scope: {path}'**
  String fileTreeSearchScopeExcluded(String path);

  /// No description provided for @fileTreeSearchScopeIncluded.
  ///
  /// In en, this message translates to:
  /// **'Added to search scope: {path}'**
  String fileTreeSearchScopeIncluded(String path);

  /// No description provided for @fileTreePasteDone.
  ///
  /// In en, this message translates to:
  /// **'Pasted'**
  String get fileTreePasteDone;

  /// No description provided for @fileTreeFileCreated.
  ///
  /// In en, this message translates to:
  /// **'File created'**
  String get fileTreeFileCreated;

  /// No description provided for @fileTreeFolderCreated.
  ///
  /// In en, this message translates to:
  /// **'Folder created'**
  String get fileTreeFolderCreated;

  /// No description provided for @fileTreeRenameDone.
  ///
  /// In en, this message translates to:
  /// **'Renamed'**
  String get fileTreeRenameDone;

  /// No description provided for @fileTreeDeleteDone.
  ///
  /// In en, this message translates to:
  /// **'Deleted'**
  String get fileTreeDeleteDone;

  /// No description provided for @fileTreeInvalidName.
  ///
  /// In en, this message translates to:
  /// **'Invalid name'**
  String get fileTreeInvalidName;

  /// No description provided for @fileTreeItemExists.
  ///
  /// In en, this message translates to:
  /// **'An item with that name already exists'**
  String get fileTreeItemExists;

  /// No description provided for @fileTreeSourceMissing.
  ///
  /// In en, this message translates to:
  /// **'The copied item no longer exists'**
  String get fileTreeSourceMissing;

  /// No description provided for @fileTreeInvalidPasteTarget.
  ///
  /// In en, this message translates to:
  /// **'Cannot paste here'**
  String get fileTreeInvalidPasteTarget;

  /// No description provided for @fileTreeOpenInTerminalFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open a terminal'**
  String get fileTreeOpenInTerminalFailed;

  /// No description provided for @terminalOpenLink.
  ///
  /// In en, this message translates to:
  /// **'Open link'**
  String get terminalOpenLink;

  /// No description provided for @terminalExportScrollback.
  ///
  /// In en, this message translates to:
  /// **'Export scrollback…'**
  String get terminalExportScrollback;

  /// No description provided for @terminalCopySelectHint.
  ///
  /// In en, this message translates to:
  /// **'Shift+drag to copy'**
  String get terminalCopySelectHint;

  /// No description provided for @workspaceTerminalNoWorkingDirectory.
  ///
  /// In en, this message translates to:
  /// **'Connect a session to open the shell terminal'**
  String get workspaceTerminalNoWorkingDirectory;

  /// No description provided for @workspaceTerminalNewSession.
  ///
  /// In en, this message translates to:
  /// **'New terminal'**
  String get workspaceTerminalNewSession;

  /// No description provided for @workspaceTerminalNewSshSession.
  ///
  /// In en, this message translates to:
  /// **'New SSH Session…'**
  String get workspaceTerminalNewSshSession;

  /// No description provided for @workspaceTerminalSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get workspaceTerminalSettings;

  /// No description provided for @workspaceTerminalThemeClassicDark.
  ///
  /// In en, this message translates to:
  /// **'Classic dark'**
  String get workspaceTerminalThemeClassicDark;

  /// No description provided for @workspaceTerminalThemeHighContrast.
  ///
  /// In en, this message translates to:
  /// **'High contrast'**
  String get workspaceTerminalThemeHighContrast;

  /// No description provided for @workspaceTerminalSshConnectFailed.
  ///
  /// In en, this message translates to:
  /// **'SSH profile not found or connection failed'**
  String get workspaceTerminalSshConnectFailed;

  /// No description provided for @workspaceToolsResolveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not open workspace tools'**
  String get workspaceToolsResolveFailed;

  /// No description provided for @workspaceToolsResolveFailedHint.
  ///
  /// In en, this message translates to:
  /// **'Check that remote machines are reachable, then try again.'**
  String get workspaceToolsResolveFailedHint;

  /// No description provided for @workspaceTerminalSplitRight.
  ///
  /// In en, this message translates to:
  /// **'Split right'**
  String get workspaceTerminalSplitRight;

  /// No description provided for @workspaceTerminalSplitDown.
  ///
  /// In en, this message translates to:
  /// **'Split down'**
  String get workspaceTerminalSplitDown;

  /// No description provided for @workspaceTerminalLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get workspaceTerminalLayout;

  /// No description provided for @workspaceTerminalLayoutSingle.
  ///
  /// In en, this message translates to:
  /// **'Single pane'**
  String get workspaceTerminalLayoutSingle;

  /// No description provided for @workspaceTerminalLayoutColumns2.
  ///
  /// In en, this message translates to:
  /// **'2 columns'**
  String get workspaceTerminalLayoutColumns2;

  /// No description provided for @workspaceTerminalLayoutColumns3.
  ///
  /// In en, this message translates to:
  /// **'3 columns'**
  String get workspaceTerminalLayoutColumns3;

  /// No description provided for @workspaceTerminalLayoutGrid.
  ///
  /// In en, this message translates to:
  /// **'2×2 grid'**
  String get workspaceTerminalLayoutGrid;

  /// No description provided for @workspaceTerminalLayoutMainStack.
  ///
  /// In en, this message translates to:
  /// **'Main + stack'**
  String get workspaceTerminalLayoutMainStack;

  /// No description provided for @workspaceTerminalEqualize.
  ///
  /// In en, this message translates to:
  /// **'Equalize panes'**
  String get workspaceTerminalEqualize;

  /// No description provided for @workspaceTerminalZoomPane.
  ///
  /// In en, this message translates to:
  /// **'Zoom pane'**
  String get workspaceTerminalZoomPane;

  /// No description provided for @workspaceTerminalUnzoomPane.
  ///
  /// In en, this message translates to:
  /// **'Unzoom pane'**
  String get workspaceTerminalUnzoomPane;

  /// No description provided for @workspaceTerminalClosePane.
  ///
  /// In en, this message translates to:
  /// **'Close pane'**
  String get workspaceTerminalClosePane;

  /// No description provided for @workspaceTerminalClearScreen.
  ///
  /// In en, this message translates to:
  /// **'Clear screen'**
  String get workspaceTerminalClearScreen;

  /// No description provided for @workspaceTerminalSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get workspaceTerminalSearch;

  /// No description provided for @workspaceTerminalCommandLog.
  ///
  /// In en, this message translates to:
  /// **'Command log'**
  String get workspaceTerminalCommandLog;

  /// No description provided for @workspaceTerminalResumeSessions.
  ///
  /// In en, this message translates to:
  /// **'Resume CLI session'**
  String get workspaceTerminalResumeSessions;

  /// No description provided for @workspaceTerminalResumeSessionsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No CLI sessions for this directory'**
  String get workspaceTerminalResumeSessionsEmpty;

  /// No description provided for @agentCliFamilyClaude.
  ///
  /// In en, this message translates to:
  /// **'Claude Code'**
  String get agentCliFamilyClaude;

  /// No description provided for @agentCliFamilyQoder.
  ///
  /// In en, this message translates to:
  /// **'Qoder'**
  String get agentCliFamilyQoder;

  /// No description provided for @agentCliFamilyCodex.
  ///
  /// In en, this message translates to:
  /// **'Codex'**
  String get agentCliFamilyCodex;

  /// No description provided for @agentCliFamilyOpencode.
  ///
  /// In en, this message translates to:
  /// **'OpenCode'**
  String get agentCliFamilyOpencode;

  /// No description provided for @agentCliFamilyOhMyPi.
  ///
  /// In en, this message translates to:
  /// **'Oh My Pi'**
  String get agentCliFamilyOhMyPi;

  /// No description provided for @agentCliFamilyPi.
  ///
  /// In en, this message translates to:
  /// **'Pi'**
  String get agentCliFamilyPi;

  /// No description provided for @agentCliSessionsAllAgents.
  ///
  /// In en, this message translates to:
  /// **'All agents'**
  String get agentCliSessionsAllAgents;

  /// No description provided for @commandLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Command log'**
  String get commandLogTitle;

  /// No description provided for @commandLogRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get commandLogRefresh;

  /// No description provided for @commandLogOpenFolder.
  ///
  /// In en, this message translates to:
  /// **'Open log folder'**
  String get commandLogOpenFolder;

  /// No description provided for @commandLogClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commandLogClose;

  /// No description provided for @commandLogAllWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'All workspaces'**
  String get commandLogAllWorkspaces;

  /// No description provided for @commandLogAllSurfaces.
  ///
  /// In en, this message translates to:
  /// **'All tabs'**
  String get commandLogAllSurfaces;

  /// No description provided for @commandLogAllPanes.
  ///
  /// In en, this message translates to:
  /// **'All panes'**
  String get commandLogAllPanes;

  /// No description provided for @commandLogSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search command or directory'**
  String get commandLogSearchHint;

  /// No description provided for @commandLogClearFilters.
  ///
  /// In en, this message translates to:
  /// **'Clear filters'**
  String get commandLogClearFilters;

  /// No description provided for @commandLogColumnTime.
  ///
  /// In en, this message translates to:
  /// **'Time'**
  String get commandLogColumnTime;

  /// No description provided for @commandLogColumnWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get commandLogColumnWorkspace;

  /// No description provided for @commandLogColumnSurface.
  ///
  /// In en, this message translates to:
  /// **'Tab'**
  String get commandLogColumnSurface;

  /// No description provided for @commandLogColumnPane.
  ///
  /// In en, this message translates to:
  /// **'Pane'**
  String get commandLogColumnPane;

  /// No description provided for @commandLogColumnCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get commandLogColumnCommand;

  /// No description provided for @commandLogColumnDirectory.
  ///
  /// In en, this message translates to:
  /// **'Directory'**
  String get commandLogColumnDirectory;

  /// No description provided for @commandLogColumnExitCode.
  ///
  /// In en, this message translates to:
  /// **'Exit'**
  String get commandLogColumnExitCode;

  /// No description provided for @commandLogColumnDuration.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get commandLogColumnDuration;

  /// No description provided for @commandLogEmpty.
  ///
  /// In en, this message translates to:
  /// **'No commands recorded yet. Commands are logged once the shell reports prompt markers (OSC 133).'**
  String get commandLogEmpty;

  /// No description provided for @commandLogNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No commands match the current filters'**
  String get commandLogNoMatches;

  /// No description provided for @commandLogEntryCount.
  ///
  /// In en, this message translates to:
  /// **'{count} entries'**
  String commandLogEntryCount(int count);

  /// No description provided for @commandLogSkippedLines.
  ///
  /// In en, this message translates to:
  /// **'{count} unreadable lines skipped'**
  String commandLogSkippedLines(int count);

  /// No description provided for @commandLogCopyCommand.
  ///
  /// In en, this message translates to:
  /// **'Copy command'**
  String get commandLogCopyCommand;

  /// No description provided for @commandLogCopied.
  ///
  /// In en, this message translates to:
  /// **'Command copied'**
  String get commandLogCopied;

  /// No description provided for @commandLogInsertIntoPane.
  ///
  /// In en, this message translates to:
  /// **'Insert into pane'**
  String get commandLogInsertIntoPane;

  /// No description provided for @commandLogRunInPane.
  ///
  /// In en, this message translates to:
  /// **'Run in pane'**
  String get commandLogRunInPane;

  /// No description provided for @commandHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Command history'**
  String get commandHistoryTitle;

  /// No description provided for @commandHistoryPaneTitle.
  ///
  /// In en, this message translates to:
  /// **'Command history · Pane {pane}'**
  String commandHistoryPaneTitle(String pane);

  /// No description provided for @commandHistorySearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search commands'**
  String get commandHistorySearchHint;

  /// No description provided for @commandHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Enter = run, Shift+Enter = insert'**
  String get commandHistoryHint;

  /// No description provided for @commandHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No command history found yet for this pane.'**
  String get commandHistoryEmpty;

  /// No description provided for @commandHistoryNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No commands match your search'**
  String get commandHistoryNoMatches;

  /// No description provided for @commandHistoryCount.
  ///
  /// In en, this message translates to:
  /// **'{count} commands'**
  String commandHistoryCount(int count);

  /// No description provided for @commandHistoryCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get commandHistoryCopy;

  /// No description provided for @commandHistoryCopied.
  ///
  /// In en, this message translates to:
  /// **'Command copied'**
  String get commandHistoryCopied;

  /// No description provided for @commandHistoryInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert'**
  String get commandHistoryInsert;

  /// No description provided for @commandHistoryRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get commandHistoryRun;

  /// No description provided for @commandHistoryClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get commandHistoryClose;

  /// No description provided for @newPaneModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Default mode for new windows'**
  String get newPaneModeTitle;

  /// No description provided for @newPaneModeDescription.
  ///
  /// In en, this message translates to:
  /// **'What a new terminal window or split starts as. Terminal is a plain shell; chat runs an agent CLI and shows the session it writes as a conversation. Open windows are unaffected.'**
  String get newPaneModeDescription;

  /// No description provided for @newPaneModeTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get newPaneModeTerminal;

  /// No description provided for @newPaneModeChat.
  ///
  /// In en, this message translates to:
  /// **'Chat'**
  String get newPaneModeChat;

  /// No description provided for @chatAgentCommandTitle.
  ///
  /// In en, this message translates to:
  /// **'Chat command'**
  String get chatAgentCommandTitle;

  /// No description provided for @chatAgentCommandDescription.
  ///
  /// In en, this message translates to:
  /// **'Use a CLI command or choose native chat with pi --mode rpc, codex app-server, claude --print --output-format stream-json, opencode acp or omp acp. Native chats use a separate shell.'**
  String get chatAgentCommandDescription;

  /// No description provided for @hostSettingsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Desktop settings'**
  String get hostSettingsSectionTitle;

  /// No description provided for @hostSettingsRowSubtitle.
  ///
  /// In en, this message translates to:
  /// **'{url} · new-window mode and chat command'**
  String hostSettingsRowSubtitle(String url);

  /// No description provided for @hostSettingsConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the desktop…'**
  String get hostSettingsConnecting;

  /// No description provided for @hostSettingsUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach this desktop. Check that it is on the same network and pairing is enabled.'**
  String get hostSettingsUnreachable;

  /// No description provided for @hostPaneDefaultsTitle.
  ///
  /// In en, this message translates to:
  /// **'Desktop window defaults'**
  String get hostPaneDefaultsTitle;

  /// No description provided for @hostPaneDefaultsModeDescription.
  ///
  /// In en, this message translates to:
  /// **'What the desktop makes of a new window or split. Only affects windows opened afterwards.'**
  String get hostPaneDefaultsModeDescription;

  /// No description provided for @hostPaneDefaultsCommandDescription.
  ///
  /// In en, this message translates to:
  /// **'Typed into a chat window once it is up, run by its own shell, e.g. claude or bash -lc pi.'**
  String get hostPaneDefaultsCommandDescription;

  /// No description provided for @hostPaneDefaultsFootnote.
  ///
  /// In en, this message translates to:
  /// **'These live on the desktop, and its own settings screen shows the same values. Open windows are unaffected.'**
  String get hostPaneDefaultsFootnote;

  /// No description provided for @hostPaneDefaultsSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to the desktop'**
  String get hostPaneDefaultsSaved;

  /// No description provided for @hostPaneDefaultsFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save; reloaded the desktop\'s current values'**
  String get hostPaneDefaultsFailed;

  /// No description provided for @terminalScrollbackLinesTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal scrollback lines'**
  String get terminalScrollbackLinesTitle;

  /// No description provided for @terminalScrollbackLinesDescription.
  ///
  /// In en, this message translates to:
  /// **'Maximum lines kept in each session terminal buffer'**
  String get terminalScrollbackLinesDescription;

  /// No description provided for @terminalLinkClickOpensInAppTitle.
  ///
  /// In en, this message translates to:
  /// **'Open terminal links in app'**
  String get terminalLinkClickOpensInAppTitle;

  /// No description provided for @terminalLinkClickOpensInAppDescription.
  ///
  /// In en, this message translates to:
  /// **'Left-click links and file paths to open them in KiteTerm instead of the running program. Ctrl/Cmd-click always opens in app.'**
  String get terminalLinkClickOpensInAppDescription;

  /// No description provided for @terminalParkedSendPending.
  ///
  /// In en, this message translates to:
  /// **'Sent, awaiting receipt: {content}'**
  String terminalParkedSendPending(String content);

  /// No description provided for @terminalParkedSendDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get terminalParkedSendDismiss;

  /// No description provided for @terminalMirrorTakeoverTitle.
  ///
  /// In en, this message translates to:
  /// **'A phone is using this terminal'**
  String get terminalMirrorTakeoverTitle;

  /// No description provided for @terminalMirrorTakeoverHint.
  ///
  /// In en, this message translates to:
  /// **'{cols}×{rows} · this pane restores when the phone disconnects'**
  String terminalMirrorTakeoverHint(int cols, int rows);

  /// No description provided for @mailbox.
  ///
  /// In en, this message translates to:
  /// **'Mailbox'**
  String get mailbox;

  /// No description provided for @openExistingSessionStartsTerminalTitle.
  ///
  /// In en, this message translates to:
  /// **'Open existing sessions in terminal'**
  String get openExistingSessionStartsTerminalTitle;

  /// No description provided for @openExistingSessionStartsTerminalDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled, opening a saved session connects the terminal immediately. When off (default), open the Chat view first; send from Chat to start the terminal.'**
  String get openExistingSessionStartsTerminalDescription;

  /// No description provided for @simpleModeDefaultFullAccessTitle.
  ///
  /// In en, this message translates to:
  /// **'Simple mode default: full access'**
  String get simpleModeDefaultFullAccessTitle;

  /// No description provided for @simpleModeDefaultFullAccessDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled (default), new Simple-mode compose landing starts with full access permissions. Workspace chip choices still override and persist per workspace.'**
  String get simpleModeDefaultFullAccessDescription;

  /// No description provided for @notifyOnSessionIdleTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent idle system notification'**
  String get notifyOnSessionIdleTitle;

  /// No description provided for @notifyOnSessionIdleDescription.
  ///
  /// In en, this message translates to:
  /// **'When a terminal finishes a burst of output and goes idle (agent turn done), show an OS notification in addition to the in-app notification center.'**
  String get notifyOnSessionIdleDescription;

  /// No description provided for @notifyOnPtyIdleTitle.
  ///
  /// In en, this message translates to:
  /// **'Notify on terminal output going quiet'**
  String get notifyOnPtyIdleTitle;

  /// No description provided for @notifyOnPtyIdleDescription.
  ///
  /// In en, this message translates to:
  /// **'Off by default. For terminals whose agent reports nothing, guess a finished turn from PTY output falling quiet. It also fires for long commands like builds and test runs. Agents that report through the status hook notify exactly, without this.'**
  String get notifyOnPtyIdleDescription;

  /// No description provided for @barkPushSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Phone push (Bark)'**
  String get barkPushSectionTitle;

  /// No description provided for @barkPushSectionSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Reaches your phone even when it is not connected to this desktop. Carries the workspace name and the tab title so several agents stay apart.'**
  String get barkPushSectionSubtitle;

  /// No description provided for @barkPushModeTitle.
  ///
  /// In en, this message translates to:
  /// **'Push agent notices to Bark'**
  String get barkPushModeTitle;

  /// No description provided for @barkPushModeDescription.
  ///
  /// In en, this message translates to:
  /// **'Sends turn finished, waiting for permission, and interrupted.'**
  String get barkPushModeDescription;

  /// No description provided for @barkPushMobileInputOnlyTitle.
  ///
  /// In en, this message translates to:
  /// **'Only phone-typed turns'**
  String get barkPushMobileInputOnlyTitle;

  /// No description provided for @barkPushMobileInputOnlyDescription.
  ///
  /// In en, this message translates to:
  /// **'Push only when the turn\'s last input was typed on a paired phone; desktop input means you are at the desk'**
  String get barkPushMobileInputOnlyDescription;

  /// No description provided for @barkPushModeOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get barkPushModeOff;

  /// No description provided for @barkPushScheduleTitle.
  ///
  /// In en, this message translates to:
  /// **'Push schedule'**
  String get barkPushScheduleTitle;

  /// No description provided for @barkPushScheduleDescription.
  ///
  /// In en, this message translates to:
  /// **'Filter pushes by weekday and local time window. Filtered notices are dropped, not queued.'**
  String get barkPushScheduleDescription;

  /// No description provided for @barkPushScheduleModeOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get barkPushScheduleModeOff;

  /// No description provided for @barkPushScheduleModeAllow.
  ///
  /// In en, this message translates to:
  /// **'Allowlist'**
  String get barkPushScheduleModeAllow;

  /// No description provided for @barkPushScheduleModeBlock.
  ///
  /// In en, this message translates to:
  /// **'Blocklist'**
  String get barkPushScheduleModeBlock;

  /// No description provided for @barkPushScheduleDaysLabel.
  ///
  /// In en, this message translates to:
  /// **'Days'**
  String get barkPushScheduleDaysLabel;

  /// No description provided for @barkPushScheduleTimeLabel.
  ///
  /// In en, this message translates to:
  /// **'Time window'**
  String get barkPushScheduleTimeLabel;

  /// No description provided for @barkPushScheduleStartTime.
  ///
  /// In en, this message translates to:
  /// **'Start time'**
  String get barkPushScheduleStartTime;

  /// No description provided for @barkPushScheduleEndTime.
  ///
  /// In en, this message translates to:
  /// **'End time'**
  String get barkPushScheduleEndTime;

  /// No description provided for @barkPushScheduleOvernightHint.
  ///
  /// In en, this message translates to:
  /// **'The window runs past midnight, and the days are its start day.'**
  String get barkPushScheduleOvernightHint;

  /// No description provided for @barkPushModeDisconnected.
  ///
  /// In en, this message translates to:
  /// **'Only when no phone is connected'**
  String get barkPushModeDisconnected;

  /// No description provided for @barkPushModeAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get barkPushModeAlways;

  /// No description provided for @barkPushServerTitle.
  ///
  /// In en, this message translates to:
  /// **'Bark server'**
  String get barkPushServerTitle;

  /// No description provided for @barkPushServerDescription.
  ///
  /// In en, this message translates to:
  /// **'Leave as the default unless you self-host. Origin only — no /push path.'**
  String get barkPushServerDescription;

  /// No description provided for @barkPushDeviceKeyTitle.
  ///
  /// In en, this message translates to:
  /// **'Device key'**
  String get barkPushDeviceKeyTitle;

  /// No description provided for @barkPushDeviceKeyDescription.
  ///
  /// In en, this message translates to:
  /// **'From the Bark app\'s home screen. Stored in the system keychain, not in preferences.'**
  String get barkPushDeviceKeyDescription;

  /// No description provided for @barkPushTest.
  ///
  /// In en, this message translates to:
  /// **'Send test'**
  String get barkPushTest;

  /// No description provided for @barkPushTestOk.
  ///
  /// In en, this message translates to:
  /// **'Test push delivered.'**
  String get barkPushTestOk;

  /// No description provided for @barkPushTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Test push failed'**
  String get barkPushTestFailed;

  /// No description provided for @barkPushTestTitle.
  ///
  /// In en, this message translates to:
  /// **'KiteTerm'**
  String get barkPushTestTitle;

  /// No description provided for @barkPushTestBody.
  ///
  /// In en, this message translates to:
  /// **'Push channel works.'**
  String get barkPushTestBody;

  /// No description provided for @notifyWhileWatchingTitle.
  ///
  /// In en, this message translates to:
  /// **'Notify even while watching'**
  String get notifyWhileWatchingTitle;

  /// No description provided for @notifyWhileWatchingDescription.
  ///
  /// In en, this message translates to:
  /// **'When enabled (default), notify even if the app is focused and you are looking at the very terminal that reported. Turn off to stay undisturbed about the terminal you are already watching.'**
  String get notifyWhileWatchingDescription;

  /// No description provided for @sessionIdleNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent ready'**
  String get sessionIdleNotificationTitle;

  /// No description provided for @sessionIdleNotificationSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ready for your next message'**
  String get sessionIdleNotificationSubtitle;

  /// No description provided for @agentDoneNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent finished'**
  String get agentDoneNotificationTitle;

  /// No description provided for @agentDoneNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'The agent completed its turn and is ready for you.'**
  String get agentDoneNotificationBody;

  /// No description provided for @agentInterruptedNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent interrupted'**
  String get agentInterruptedNotificationTitle;

  /// No description provided for @agentInterruptedNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'The agent\'s turn was cancelled.'**
  String get agentInterruptedNotificationBody;

  /// No description provided for @agentWaitingNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent needs approval'**
  String get agentWaitingNotificationTitle;

  /// No description provided for @agentWaitingNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'The agent is waiting for your authorization to continue.'**
  String get agentWaitingNotificationBody;

  /// No description provided for @credentialPushOptInTitle.
  ///
  /// In en, this message translates to:
  /// **'Push credentials to this machine'**
  String get credentialPushOptInTitle;

  /// No description provided for @credentialPushOptInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Provider keys for remote member authentication.'**
  String get credentialPushOptInSubtitle;

  /// No description provided for @credentialPushConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Push credentials to remote host?'**
  String get credentialPushConfirmTitle;

  /// No description provided for @credentialPushConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Provider keys will be written to the remote host {host}. Only enable this for machines you trust. Rotating a key requires re-pushing to every opted-in machine.'**
  String credentialPushConfirmBody(Object host);

  /// No description provided for @credentialPushConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Push credentials'**
  String get credentialPushConfirmAction;

  /// No description provided for @rootSandboxEnvOptInTitle.
  ///
  /// In en, this message translates to:
  /// **'Inject IS_SANDBOX for root'**
  String get rootSandboxEnvOptInTitle;

  /// No description provided for @rootSandboxEnvOptInSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Keep skip-permissions when Claude runs as root.'**
  String get rootSandboxEnvOptInSubtitle;

  /// No description provided for @rootSandboxEnvConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable root sandbox env?'**
  String get rootSandboxEnvConfirmTitle;

  /// No description provided for @rootSandboxEnvConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'KiteTerm will set IS_SANDBOX=1 when launching Claude as root on {host}, keeping --dangerously-skip-permissions. Only enable on machines you trust.'**
  String rootSandboxEnvConfirmBody(Object host);

  /// No description provided for @rootSandboxEnvConfirmAction.
  ///
  /// In en, this message translates to:
  /// **'Enable'**
  String get rootSandboxEnvConfirmAction;

  /// No description provided for @workspaceFoldersSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Directories & machines'**
  String get workspaceFoldersSectionTitle;

  /// No description provided for @workspaceFoldersEditorHint.
  ///
  /// In en, this message translates to:
  /// **'Set machine and path per directory. All local = local workspace; all one remote = project-remote; cross-machine = mixed (member-remote).'**
  String get workspaceFoldersEditorHint;

  /// No description provided for @workspaceFoldersMixedTargetsLockedHint.
  ///
  /// In en, this message translates to:
  /// **'Mixed workspace: folder machines are fixed. Add paths on existing machines above; use Assign to change member machine assignment.'**
  String get workspaceFoldersMixedTargetsLockedHint;

  /// No description provided for @workspaceFoldersPersonalTargetsLockedHint.
  ///
  /// In en, this message translates to:
  /// **'Personal identity cannot change folder machines. Switch to a team identity to configure machines and directories.'**
  String get workspaceFoldersPersonalTargetsLockedHint;

  /// No description provided for @workspaceTopologyLocal.
  ///
  /// In en, this message translates to:
  /// **'Local workspace'**
  String get workspaceTopologyLocal;

  /// No description provided for @workspaceTopologyRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote workspace'**
  String get workspaceTopologyRemote;

  /// No description provided for @workspaceTopologyMixed.
  ///
  /// In en, this message translates to:
  /// **'Mixed workspace'**
  String get workspaceTopologyMixed;

  /// No description provided for @workspaceTypeLabel.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get workspaceTypeLabel;

  /// No description provided for @mixedWorkspaceCreateSessionBlocked.
  ///
  /// In en, this message translates to:
  /// **'Confirm machine assignment in Team Settings before starting a conversation in this mixed workspace.'**
  String get mixedWorkspaceCreateSessionBlocked;

  /// No description provided for @mixedWorkspaceSessionLaunchBlocked.
  ///
  /// In en, this message translates to:
  /// **'Machine assignment for this conversation is no longer valid. Confirm assignment in Team Settings and start a new conversation.'**
  String get mixedWorkspaceSessionLaunchBlocked;

  /// No description provided for @sessionLaunchMissingWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace not found for this session.'**
  String get sessionLaunchMissingWorkspace;

  /// No description provided for @sessionLaunchMissingTeamMember.
  ///
  /// In en, this message translates to:
  /// **'Team member is not available. Select a team and try again.'**
  String get sessionLaunchMissingTeamMember;

  /// No description provided for @workspaceFolderTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get workspaceFolderTargetLabel;

  /// No description provided for @workspaceFoldersPickTarget.
  ///
  /// In en, this message translates to:
  /// **'Choose machine'**
  String get workspaceFoldersPickTarget;

  /// No description provided for @workspaceDeadTargetBadge.
  ///
  /// In en, this message translates to:
  /// **'Missing machine'**
  String get workspaceDeadTargetBadge;

  /// No description provided for @workspaceDeadTargetRemap.
  ///
  /// In en, this message translates to:
  /// **'Remap…'**
  String get workspaceDeadTargetRemap;

  /// No description provided for @workspaceDeadTargetRemapTitle.
  ///
  /// In en, this message translates to:
  /// **'Remap machine'**
  String get workspaceDeadTargetRemapTitle;

  /// No description provided for @workspaceDeadTargetRemapBody.
  ///
  /// In en, this message translates to:
  /// **'Replace {from} with another machine. Directory paths are not changed — they must already exist on the destination.'**
  String workspaceDeadTargetRemapBody(String from);

  /// No description provided for @workspaceDeadTargetRemapPickFrom.
  ///
  /// In en, this message translates to:
  /// **'Dead machine'**
  String get workspaceDeadTargetRemapPickFrom;

  /// No description provided for @workspaceDeadTargetRemapPickTo.
  ///
  /// In en, this message translates to:
  /// **'Replacement machine'**
  String get workspaceDeadTargetRemapPickTo;

  /// No description provided for @workspaceDeadTargetRemapConfirm.
  ///
  /// In en, this message translates to:
  /// **'Remap'**
  String get workspaceDeadTargetRemapConfirm;

  /// No description provided for @workspaceDeadTargetRemapNothing.
  ///
  /// In en, this message translates to:
  /// **'Nothing to remap.'**
  String get workspaceDeadTargetRemapNothing;

  /// No description provided for @workspaceDeadTargetRemapFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not remap machine.'**
  String get workspaceDeadTargetRemapFailed;

  /// No description provided for @workspaceDeadTargetRemapFromLaunch.
  ///
  /// In en, this message translates to:
  /// **'Remap machine…'**
  String get workspaceDeadTargetRemapFromLaunch;

  /// No description provided for @homeTargetTitle.
  ///
  /// In en, this message translates to:
  /// **'Home device'**
  String get homeTargetTitle;

  /// No description provided for @homeTargetSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Where KiteTerm stores teams, workspaces, and config (the control plane). Switching uses a separate data tree; nothing is migrated automatically.'**
  String get homeTargetSubtitle;

  /// No description provided for @bootstrapStartupFailed.
  ///
  /// In en, this message translates to:
  /// **'Startup failed: {error}'**
  String bootstrapStartupFailed(String error);

  /// No description provided for @bootstrapUseNativeStorageInstead.
  ///
  /// In en, this message translates to:
  /// **'Use Windows local storage instead'**
  String get bootstrapUseNativeStorageInstead;

  /// No description provided for @providers.
  ///
  /// In en, this message translates to:
  /// **'PROVIDERS'**
  String get providers;

  /// No description provided for @providerListModelCount.
  ///
  /// In en, this message translates to:
  /// **'{count} models'**
  String providerListModelCount(int count);

  /// No description provided for @proxyOnShort.
  ///
  /// In en, this message translates to:
  /// **'Proxy on'**
  String get proxyOnShort;

  /// No description provided for @proxyOffShort.
  ///
  /// In en, this message translates to:
  /// **'Proxy off'**
  String get proxyOffShort;

  /// No description provided for @type.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get type;

  /// No description provided for @proxy.
  ///
  /// In en, this message translates to:
  /// **'Proxy'**
  String get proxy;

  /// No description provided for @reveal.
  ///
  /// In en, this message translates to:
  /// **'Reveal'**
  String get reveal;

  /// No description provided for @hide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get hide;

  /// No description provided for @claudeLaunchCredentialsMissingWarning.
  ///
  /// In en, this message translates to:
  /// **'Claude Official credentials are missing for this team provider. Sign in from Providers settings.'**
  String get claudeLaunchCredentialsMissingWarning;

  /// No description provided for @api.
  ///
  /// In en, this message translates to:
  /// **'api'**
  String get api;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'account'**
  String get account;

  /// No description provided for @models.
  ///
  /// In en, this message translates to:
  /// **'Models'**
  String get models;

  /// No description provided for @enabled.
  ///
  /// In en, this message translates to:
  /// **'Enabled'**
  String get enabled;

  /// No description provided for @edit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get edit;

  /// No description provided for @name.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get name;

  /// No description provided for @summary.
  ///
  /// In en, this message translates to:
  /// **'Summary'**
  String get summary;

  /// No description provided for @validation.
  ///
  /// In en, this message translates to:
  /// **'Validation'**
  String get validation;

  /// No description provided for @validate.
  ///
  /// In en, this message translates to:
  /// **'Validate'**
  String get validate;

  /// No description provided for @back.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get back;

  /// No description provided for @members.
  ///
  /// In en, this message translates to:
  /// **'Members'**
  String get members;

  /// No description provided for @configure.
  ///
  /// In en, this message translates to:
  /// **'Configure'**
  String get configure;

  /// No description provided for @teamConfig.
  ///
  /// In en, this message translates to:
  /// **'Team Config'**
  String get teamConfig;

  /// No description provided for @teamSettings.
  ///
  /// In en, this message translates to:
  /// **'Team Settings'**
  String get teamSettings;

  /// No description provided for @confirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get confirm;

  /// No description provided for @dangerZone.
  ///
  /// In en, this message translates to:
  /// **'Danger zone'**
  String get dangerZone;

  /// No description provided for @memberName.
  ///
  /// In en, this message translates to:
  /// **'Member name'**
  String get memberName;

  /// No description provided for @provider.
  ///
  /// In en, this message translates to:
  /// **'Provider'**
  String get provider;

  /// No description provided for @model.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get model;

  /// No description provided for @agent.
  ///
  /// In en, this message translates to:
  /// **'Agent preset'**
  String get agent;

  /// No description provided for @prompt.
  ///
  /// In en, this message translates to:
  /// **'Prompt'**
  String get prompt;

  /// No description provided for @appProviderClaudeAuthTokenDefault.
  ///
  /// In en, this message translates to:
  /// **'ANTHROPIC_AUTH_TOKEN (default)'**
  String get appProviderClaudeAuthTokenDefault;

  /// No description provided for @appProviderClaudeAuthApiKey.
  ///
  /// In en, this message translates to:
  /// **'ANTHROPIC_API_KEY'**
  String get appProviderClaudeAuthApiKey;

  /// No description provided for @appProviderToolFlashskyai.
  ///
  /// In en, this message translates to:
  /// **'FlashskyAI'**
  String get appProviderToolFlashskyai;

  /// No description provided for @appProviderToolCodex.
  ///
  /// In en, this message translates to:
  /// **'Codex'**
  String get appProviderToolCodex;

  /// No description provided for @appProviderToolClaude.
  ///
  /// In en, this message translates to:
  /// **'Claude Code'**
  String get appProviderToolClaude;

  /// No description provided for @appProviderToolOpencode.
  ///
  /// In en, this message translates to:
  /// **'OpenCode'**
  String get appProviderToolOpencode;

  /// No description provided for @appProviderToolCursor.
  ///
  /// In en, this message translates to:
  /// **'Cursor'**
  String get appProviderToolCursor;

  /// No description provided for @notes.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get notes;

  /// No description provided for @aboutTitle.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get aboutTitle;

  /// No description provided for @aboutPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'KiteTerm version and application updates.'**
  String get aboutPageSubtitle;

  /// No description provided for @aboutGitHub.
  ///
  /// In en, this message translates to:
  /// **'GitHub'**
  String get aboutGitHub;

  /// No description provided for @aboutCurrentVersion.
  ///
  /// In en, this message translates to:
  /// **'Current version'**
  String get aboutCurrentVersion;

  /// No description provided for @aboutVersionLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get aboutVersionLoading;

  /// No description provided for @appUpdateCheck.
  ///
  /// In en, this message translates to:
  /// **'Check for updates'**
  String get appUpdateCheck;

  /// No description provided for @appUpdateAutoCheck.
  ///
  /// In en, this message translates to:
  /// **'Auto-check for updates'**
  String get appUpdateAutoCheck;

  /// No description provided for @appUpdateAutoCheckHint.
  ///
  /// In en, this message translates to:
  /// **'Check GitHub for a newer version each time the app starts.'**
  String get appUpdateAutoCheckHint;

  /// No description provided for @appUpdateSkipVersion.
  ///
  /// In en, this message translates to:
  /// **'Skip this version'**
  String get appUpdateSkipVersion;

  /// No description provided for @appUpdateDownloadInstall.
  ///
  /// In en, this message translates to:
  /// **'Download and install'**
  String get appUpdateDownloadInstall;

  /// No description provided for @appUpdateUpToDate.
  ///
  /// In en, this message translates to:
  /// **'You are on the latest version.'**
  String get appUpdateUpToDate;

  /// No description provided for @appUpdateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading update…'**
  String get appUpdateDownloading;

  /// No description provided for @appUpdateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing update…'**
  String get appUpdateInstalling;

  /// No description provided for @appUpdateViewRelease.
  ///
  /// In en, this message translates to:
  /// **'View release on GitHub'**
  String get appUpdateViewRelease;

  /// No description provided for @appUpdateViewReleases.
  ///
  /// In en, this message translates to:
  /// **'Releases'**
  String get appUpdateViewReleases;

  /// No description provided for @appUpdateNewVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} available'**
  String appUpdateNewVersion(String version);

  /// No description provided for @appUpdateDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'New version available'**
  String get appUpdateDialogTitle;

  /// No description provided for @appUpdateLatestVersion.
  ///
  /// In en, this message translates to:
  /// **'Latest version'**
  String get appUpdateLatestVersion;

  /// No description provided for @appUpdateChangelogTitle.
  ///
  /// In en, this message translates to:
  /// **'What\'s new'**
  String get appUpdateChangelogTitle;

  /// No description provided for @appUpdateChangelogDefaultSection.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get appUpdateChangelogDefaultSection;

  /// No description provided for @appUpdateLater.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get appUpdateLater;

  /// No description provided for @appUpdateDownloadInBackground.
  ///
  /// In en, this message translates to:
  /// **'Download in background'**
  String get appUpdateDownloadInBackground;

  /// No description provided for @onboardingSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip'**
  String get onboardingSkip;

  /// No description provided for @onboardingPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous'**
  String get onboardingPrevious;

  /// No description provided for @onboardingNext.
  ///
  /// In en, this message translates to:
  /// **'Next'**
  String get onboardingNext;

  /// No description provided for @onboardingGetStarted.
  ///
  /// In en, this message translates to:
  /// **'Get started'**
  String get onboardingGetStarted;

  /// No description provided for @onboardingAppearanceTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose language and appearance'**
  String get onboardingAppearanceTitle;

  /// No description provided for @onboardingAppearanceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'You can change these later in Settings → Layout.'**
  String get onboardingAppearanceSubtitle;

  /// No description provided for @onboardingSshTitle.
  ///
  /// In en, this message translates to:
  /// **'Configure SSH connection'**
  String get onboardingSshTitle;

  /// No description provided for @onboardingSshSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Android runs AI CLIs on a remote host over SSH.'**
  String get onboardingSshSubtitle;

  /// No description provided for @onboardingRerunSetup.
  ///
  /// In en, this message translates to:
  /// **'Run setup wizard again'**
  String get onboardingRerunSetup;

  /// No description provided for @debugLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Debug log'**
  String get debugLogTitle;

  /// No description provided for @debugLogWriteToFile.
  ///
  /// In en, this message translates to:
  /// **'Write log to file'**
  String get debugLogWriteToFile;

  /// No description provided for @debugLogWriteToFileHint.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Turn this on before reproducing a problem, then copy the log from here.'**
  String get debugLogWriteToFileHint;

  /// No description provided for @debugLogDisabledHint.
  ///
  /// In en, this message translates to:
  /// **'File logging is off, so nothing has been written. Turn it on above, reproduce the problem, then come back.'**
  String get debugLogDisabledHint;

  /// No description provided for @debugLogNoFile.
  ///
  /// In en, this message translates to:
  /// **'No log file yet'**
  String get debugLogNoFile;

  /// No description provided for @debugLogCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy the whole log'**
  String get debugLogCopyAll;

  /// No description provided for @debugLogCopied.
  ///
  /// In en, this message translates to:
  /// **'Log copied'**
  String get debugLogCopied;

  /// No description provided for @logViewerTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs'**
  String get logViewerTitle;

  /// No description provided for @logViewerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Application and error logs under your KiteTerm app data folder.'**
  String get logViewerSubtitle;

  /// No description provided for @logViewerSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search logs…'**
  String get logViewerSearchHint;

  /// No description provided for @logViewerWrapLines.
  ///
  /// In en, this message translates to:
  /// **'Wrap lines'**
  String get logViewerWrapLines;

  /// No description provided for @logViewerReverseOrder.
  ///
  /// In en, this message translates to:
  /// **'Newest first'**
  String get logViewerReverseOrder;

  /// No description provided for @logViewerCompactView.
  ///
  /// In en, this message translates to:
  /// **'Compact view'**
  String get logViewerCompactView;

  /// No description provided for @logViewerLineCount.
  ///
  /// In en, this message translates to:
  /// **'{count} lines'**
  String logViewerLineCount(int count);

  /// No description provided for @logViewerActionsMenu.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get logViewerActionsMenu;

  /// No description provided for @logViewerRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get logViewerRefresh;

  /// No description provided for @logViewerCopyPath.
  ///
  /// In en, this message translates to:
  /// **'Copy log path'**
  String get logViewerCopyPath;

  /// No description provided for @logViewerClearOld.
  ///
  /// In en, this message translates to:
  /// **'Remove old logs'**
  String get logViewerClearOld;

  /// No description provided for @logViewerEmpty.
  ///
  /// In en, this message translates to:
  /// **'No log files yet'**
  String get logViewerEmpty;

  /// No description provided for @logViewerEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Logs are created while the app runs.'**
  String get logViewerEmptyHint;

  /// No description provided for @logViewerPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Logs not on disk yet'**
  String get logViewerPendingTitle;

  /// No description provided for @logViewerPendingBody.
  ///
  /// In en, this message translates to:
  /// **'Buffered entries waiting for file logging:'**
  String get logViewerPendingBody;

  /// No description provided for @logViewerLoadFilesFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to list logs: {error}'**
  String logViewerLoadFilesFailed(String error);

  /// No description provided for @logViewerReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to read log: {error}'**
  String logViewerReadFailed(String error);

  /// No description provided for @logViewerClearDone.
  ///
  /// In en, this message translates to:
  /// **'Old log files removed'**
  String get logViewerClearDone;

  /// No description provided for @logViewerClearFailed.
  ///
  /// In en, this message translates to:
  /// **'Cleanup failed: {error}'**
  String logViewerClearFailed(String error);

  /// No description provided for @logViewerPathCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied path: {name}'**
  String logViewerPathCopied(String name);

  /// No description provided for @initErrorTitle.
  ///
  /// In en, this message translates to:
  /// **'Startup failed'**
  String get initErrorTitle;

  /// No description provided for @initErrorDetails.
  ///
  /// In en, this message translates to:
  /// **'Error details'**
  String get initErrorDetails;

  /// No description provided for @initErrorStackTrace.
  ///
  /// In en, this message translates to:
  /// **'Stack trace'**
  String get initErrorStackTrace;

  /// No description provided for @initErrorPendingLogs.
  ///
  /// In en, this message translates to:
  /// **'Pending logs'**
  String get initErrorPendingLogs;

  /// No description provided for @initErrorViewLogs.
  ///
  /// In en, this message translates to:
  /// **'View logs'**
  String get initErrorViewLogs;

  /// No description provided for @initErrorCopyReport.
  ///
  /// In en, this message translates to:
  /// **'Copy report'**
  String get initErrorCopyReport;

  /// No description provided for @initErrorCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get initErrorCopy;

  /// No description provided for @initErrorCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied'**
  String get initErrorCopied;

  /// No description provided for @initErrorStackEmpty.
  ///
  /// In en, this message translates to:
  /// **'Stack trace is empty.'**
  String get initErrorStackEmpty;

  /// No description provided for @initErrorVersion.
  ///
  /// In en, this message translates to:
  /// **'Version {version} ({build})'**
  String initErrorVersion(String version, String build);

  /// No description provided for @diffIgnoreWhitespace.
  ///
  /// In en, this message translates to:
  /// **'Ignore whitespace'**
  String get diffIgnoreWhitespace;

  /// No description provided for @diffPreviousChange.
  ///
  /// In en, this message translates to:
  /// **'Previous change'**
  String get diffPreviousChange;

  /// No description provided for @diffNextChange.
  ///
  /// In en, this message translates to:
  /// **'Next change'**
  String get diffNextChange;

  /// No description provided for @diffViewSideBySide.
  ///
  /// In en, this message translates to:
  /// **'Side by side'**
  String get diffViewSideBySide;

  /// No description provided for @diffViewUnified.
  ///
  /// In en, this message translates to:
  /// **'Unified'**
  String get diffViewUnified;

  /// No description provided for @diffOpenSourceFile.
  ///
  /// In en, this message translates to:
  /// **'Open source file'**
  String get diffOpenSourceFile;

  /// No description provided for @diffShowAllLines.
  ///
  /// In en, this message translates to:
  /// **'Show all lines'**
  String get diffShowAllLines;

  /// No description provided for @diffNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No changes'**
  String get diffNoChanges;

  /// No description provided for @fileDiffToggleFile.
  ///
  /// In en, this message translates to:
  /// **'File'**
  String get fileDiffToggleFile;

  /// No description provided for @fileDiffToggleDiff.
  ///
  /// In en, this message translates to:
  /// **'Diff'**
  String get fileDiffToggleDiff;

  /// No description provided for @diffChangeCounter.
  ///
  /// In en, this message translates to:
  /// **'{current} / {total}'**
  String diffChangeCounter(int current, int total);

  /// No description provided for @notificationCenterTitle.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get notificationCenterTitle;

  /// No description provided for @notificationEmpty.
  ///
  /// In en, this message translates to:
  /// **'No notifications'**
  String get notificationEmpty;

  /// No description provided for @notificationMarkAllRead.
  ///
  /// In en, this message translates to:
  /// **'Mark all as read'**
  String get notificationMarkAllRead;

  /// No description provided for @notificationClearAll.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get notificationClearAll;

  /// No description provided for @notificationMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark as read'**
  String get notificationMarkRead;

  /// No description provided for @notificationDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get notificationDelete;

  /// No description provided for @notificationSourceTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal OSC {code}'**
  String notificationSourceTerminal(String code);

  /// No description provided for @notificationSourceAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get notificationSourceAgent;

  /// No description provided for @notificationTimeJustNow.
  ///
  /// In en, this message translates to:
  /// **'Just now'**
  String get notificationTimeJustNow;

  /// No description provided for @notificationTimeMinutesAgo.
  ///
  /// In en, this message translates to:
  /// **'{minutes} min ago'**
  String notificationTimeMinutesAgo(int minutes);

  /// No description provided for @notificationTimeHoursAgo.
  ///
  /// In en, this message translates to:
  /// **'{hours} h ago'**
  String notificationTimeHoursAgo(int hours);

  /// No description provided for @notificationTimeDaysAgo.
  ///
  /// In en, this message translates to:
  /// **'{days} d ago'**
  String notificationTimeDaysAgo(int days);

  /// No description provided for @toolchainGit.
  ///
  /// In en, this message translates to:
  /// **'Git'**
  String get toolchainGit;

  /// No description provided for @toolchainNode.
  ///
  /// In en, this message translates to:
  /// **'Node.js'**
  String get toolchainNode;

  /// No description provided for @worktreeCreateTitle.
  ///
  /// In en, this message translates to:
  /// **'New worktree'**
  String get worktreeCreateTitle;

  /// No description provided for @worktreeBranchLabel.
  ///
  /// In en, this message translates to:
  /// **'Branch name'**
  String get worktreeBranchLabel;

  /// No description provided for @worktreeModeNewBranch.
  ///
  /// In en, this message translates to:
  /// **'New branch'**
  String get worktreeModeNewBranch;

  /// No description provided for @worktreeModeExistingBranch.
  ///
  /// In en, this message translates to:
  /// **'Existing branch'**
  String get worktreeModeExistingBranch;

  /// No description provided for @worktreeBaseRefLabel.
  ///
  /// In en, this message translates to:
  /// **'Base (optional)'**
  String get worktreeBaseRefLabel;

  /// No description provided for @worktreeBaseRefHint.
  ///
  /// In en, this message translates to:
  /// **'Defaults to current HEAD'**
  String get worktreeBaseRefHint;

  /// No description provided for @worktreePathLabel.
  ///
  /// In en, this message translates to:
  /// **'Location'**
  String get worktreePathLabel;

  /// No description provided for @worktreeStartConversation.
  ///
  /// In en, this message translates to:
  /// **'Start a conversation here after creating'**
  String get worktreeStartConversation;

  /// No description provided for @worktreeCreateAction.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get worktreeCreateAction;

  /// No description provided for @worktreeCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed to create worktree: {error}'**
  String worktreeCreateFailed(Object error);

  /// No description provided for @worktreeNewWorktreeTooltip.
  ///
  /// In en, this message translates to:
  /// **'New worktree'**
  String get worktreeNewWorktreeTooltip;

  /// No description provided for @worktreeRefreshTooltip.
  ///
  /// In en, this message translates to:
  /// **'Refresh worktrees'**
  String get worktreeRefreshTooltip;

  /// No description provided for @shortcutsWorkspaceNextTab.
  ///
  /// In en, this message translates to:
  /// **'Next Workspace Tab'**
  String get shortcutsWorkspaceNextTab;

  /// No description provided for @shortcutsWorkspacePrevTab.
  ///
  /// In en, this message translates to:
  /// **'Previous Workspace Tab'**
  String get shortcutsWorkspacePrevTab;

  /// No description provided for @shortcutsWorkspaceCloseTab.
  ///
  /// In en, this message translates to:
  /// **'Close Workspace Tab'**
  String get shortcutsWorkspaceCloseTab;

  /// No description provided for @shortcutsWorkspaceReopenClosed.
  ///
  /// In en, this message translates to:
  /// **'Reopen Closed Workspace Tab'**
  String get shortcutsWorkspaceReopenClosed;

  /// No description provided for @shortcutsQuickOpen.
  ///
  /// In en, this message translates to:
  /// **'Quick Open'**
  String get shortcutsQuickOpen;

  /// No description provided for @shortcutsContentFind.
  ///
  /// In en, this message translates to:
  /// **'Find in File or Terminal'**
  String get shortcutsContentFind;

  /// No description provided for @shortcutsEditorGotoLine.
  ///
  /// In en, this message translates to:
  /// **'Go to Line in Editor'**
  String get shortcutsEditorGotoLine;

  /// No description provided for @shortcutsEditorGotoSymbol.
  ///
  /// In en, this message translates to:
  /// **'Go to Symbol in Editor'**
  String get shortcutsEditorGotoSymbol;

  /// No description provided for @shortcutsSearchInFiles.
  ///
  /// In en, this message translates to:
  /// **'Search in Files'**
  String get shortcutsSearchInFiles;

  /// No description provided for @quickOpenSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search sessions or files…'**
  String get quickOpenSearchHint;

  /// No description provided for @quickOpenIndexing.
  ///
  /// In en, this message translates to:
  /// **'Indexing files…'**
  String get quickOpenIndexing;

  /// No description provided for @quickOpenRecentSessions.
  ///
  /// In en, this message translates to:
  /// **'Recent sessions'**
  String get quickOpenRecentSessions;

  /// No description provided for @workspaceNavSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search workspaces'**
  String get workspaceNavSearchHint;

  /// No description provided for @quickOpenRecent.
  ///
  /// In en, this message translates to:
  /// **'Recently opened'**
  String get quickOpenRecent;

  /// No description provided for @quickOpenEmptyRecent.
  ///
  /// In en, this message translates to:
  /// **'Start typing to search sessions or files'**
  String get quickOpenEmptyRecent;

  /// No description provided for @quickOpenNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matching sessions or files'**
  String get quickOpenNoResults;

  /// No description provided for @quickOpenTruncated.
  ///
  /// In en, this message translates to:
  /// **'Large workspace — showing the first {count} files'**
  String quickOpenTruncated(int count);

  /// No description provided for @shortcutsStripNextTab.
  ///
  /// In en, this message translates to:
  /// **'Next Tab'**
  String get shortcutsStripNextTab;

  /// No description provided for @shortcutsStripPrevTab.
  ///
  /// In en, this message translates to:
  /// **'Previous Tab'**
  String get shortcutsStripPrevTab;

  /// No description provided for @shortcutsSessionNewTab.
  ///
  /// In en, this message translates to:
  /// **'New Terminal'**
  String get shortcutsSessionNewTab;

  /// No description provided for @shortcutsSessionCloseTab.
  ///
  /// In en, this message translates to:
  /// **'Close Session Tab'**
  String get shortcutsSessionCloseTab;

  /// No description provided for @shortcutsStripFocusTab.
  ///
  /// In en, this message translates to:
  /// **'Go to Tab {n}'**
  String shortcutsStripFocusTab(int n);

  /// No description provided for @shortcutsToggleSidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle Sidebar'**
  String get shortcutsToggleSidebar;

  /// No description provided for @shortcutsTogglePanel.
  ///
  /// In en, this message translates to:
  /// **'Toggle Terminal Panel'**
  String get shortcutsTogglePanel;

  /// No description provided for @shortcutsToggleSecondarySidebar.
  ///
  /// In en, this message translates to:
  /// **'Toggle Secondary Sidebar'**
  String get shortcutsToggleSecondarySidebar;

  /// No description provided for @shortcutsZoomIn.
  ///
  /// In en, this message translates to:
  /// **'Zoom In'**
  String get shortcutsZoomIn;

  /// No description provided for @shortcutsZoomOut.
  ///
  /// In en, this message translates to:
  /// **'Zoom Out'**
  String get shortcutsZoomOut;

  /// No description provided for @shortcutsZoomReset.
  ///
  /// In en, this message translates to:
  /// **'Reset Zoom'**
  String get shortcutsZoomReset;

  /// No description provided for @shortcutsComposeSubmit.
  ///
  /// In en, this message translates to:
  /// **'Send Message'**
  String get shortcutsComposeSubmit;

  /// No description provided for @shortcutsComposeNewline.
  ///
  /// In en, this message translates to:
  /// **'Insert Newline'**
  String get shortcutsComposeNewline;

  /// No description provided for @shortcutsShowCheatsheet.
  ///
  /// In en, this message translates to:
  /// **'Show Keyboard Shortcuts'**
  String get shortcutsShowCheatsheet;

  /// No description provided for @shortcutsCategoryNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get shortcutsCategoryNavigation;

  /// No description provided for @shortcutsCategoryTabs.
  ///
  /// In en, this message translates to:
  /// **'Tabs'**
  String get shortcutsCategoryTabs;

  /// No description provided for @shortcutsCategoryView.
  ///
  /// In en, this message translates to:
  /// **'View'**
  String get shortcutsCategoryView;

  /// No description provided for @shortcutsCategoryZoom.
  ///
  /// In en, this message translates to:
  /// **'Zoom'**
  String get shortcutsCategoryZoom;

  /// No description provided for @shortcutsCategoryCompose.
  ///
  /// In en, this message translates to:
  /// **'Compose'**
  String get shortcutsCategoryCompose;

  /// No description provided for @shortcutsCategoryMeta.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get shortcutsCategoryMeta;

  /// No description provided for @shortcutsCategoryTerminal.
  ///
  /// In en, this message translates to:
  /// **'Terminal'**
  String get shortcutsCategoryTerminal;

  /// No description provided for @shortcutsSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get shortcutsSettingsTitle;

  /// No description provided for @shortcutsPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'View and customize keyboard shortcuts for navigation, tabs, zoom, and compose.'**
  String get shortcutsPageSubtitle;

  /// No description provided for @shortcutsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search shortcuts'**
  String get shortcutsSearchHint;

  /// No description provided for @shortcutsChangeAction.
  ///
  /// In en, this message translates to:
  /// **'Change…'**
  String get shortcutsChangeAction;

  /// No description provided for @shortcutsResetAction.
  ///
  /// In en, this message translates to:
  /// **'Reset to Default'**
  String get shortcutsResetAction;

  /// No description provided for @shortcutsUnbindAction.
  ///
  /// In en, this message translates to:
  /// **'Unbind'**
  String get shortcutsUnbindAction;

  /// No description provided for @shortcutsNotSet.
  ///
  /// In en, this message translates to:
  /// **'Not set'**
  String get shortcutsNotSet;

  /// No description provided for @shortcutsResetAll.
  ///
  /// In en, this message translates to:
  /// **'Reset All'**
  String get shortcutsResetAll;

  /// No description provided for @shortcutsResetAllConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Reset All Shortcuts?'**
  String get shortcutsResetAllConfirmTitle;

  /// No description provided for @shortcutsResetAllConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'This restores every keyboard shortcut to its default binding.'**
  String get shortcutsResetAllConfirmMessage;

  /// No description provided for @shortcutsExport.
  ///
  /// In en, this message translates to:
  /// **'Export…'**
  String get shortcutsExport;

  /// No description provided for @shortcutsImport.
  ///
  /// In en, this message translates to:
  /// **'Import…'**
  String get shortcutsImport;

  /// No description provided for @shortcutsExportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts exported.'**
  String get shortcutsExportSuccess;

  /// No description provided for @shortcutsExportFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t export shortcuts.'**
  String get shortcutsExportFailed;

  /// No description provided for @shortcutsImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Shortcuts imported.'**
  String get shortcutsImportSuccess;

  /// No description provided for @shortcutsImportInvalidFile.
  ///
  /// In en, this message translates to:
  /// **'That file isn\'t a valid shortcuts export.'**
  String get shortcutsImportInvalidFile;

  /// No description provided for @shortcutsImportConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Replace Conflicting Shortcuts?'**
  String get shortcutsImportConflictTitle;

  /// No description provided for @shortcutsImportConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'The imported shortcuts conflict with {count} existing binding(s). Replace them?'**
  String shortcutsImportConflictMessage(int count);

  /// No description provided for @shortcutsCheatsheetButton.
  ///
  /// In en, this message translates to:
  /// **'View Cheatsheet'**
  String get shortcutsCheatsheetButton;

  /// No description provided for @shortcutsCheatsheetTitle.
  ///
  /// In en, this message translates to:
  /// **'Keyboard Shortcuts'**
  String get shortcutsCheatsheetTitle;

  /// No description provided for @shortcutsCheatsheetEmpty.
  ///
  /// In en, this message translates to:
  /// **'No shortcuts match your search.'**
  String get shortcutsCheatsheetEmpty;

  /// No description provided for @shortcutsPressShortcutTitle.
  ///
  /// In en, this message translates to:
  /// **'Press a Shortcut'**
  String get shortcutsPressShortcutTitle;

  /// No description provided for @shortcutsPressShortcutHint.
  ///
  /// In en, this message translates to:
  /// **'Press a key combination to bind it. Press Escape to cancel, Backspace to unbind.'**
  String get shortcutsPressShortcutHint;

  /// No description provided for @shortcutsPressShortcutUnsupportedKey.
  ///
  /// In en, this message translates to:
  /// **'That key can\'t be bound.'**
  String get shortcutsPressShortcutUnsupportedKey;

  /// No description provided for @shortcutsConflictMessage.
  ///
  /// In en, this message translates to:
  /// **'Already used by \"{title}\".'**
  String shortcutsConflictMessage(String title);

  /// No description provided for @shortcutsReplaceAction.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get shortcutsReplaceAction;

  /// No description provided for @shortcutsConflictBadgeTooltip.
  ///
  /// In en, this message translates to:
  /// **'Conflicts with another shortcut'**
  String get shortcutsConflictBadgeTooltip;

  /// No description provided for @runAction.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get runAction;

  /// No description provided for @runStop.
  ///
  /// In en, this message translates to:
  /// **'Stop'**
  String get runStop;

  /// No description provided for @runRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart'**
  String get runRestart;

  /// No description provided for @runNewInstance.
  ///
  /// In en, this message translates to:
  /// **'New instance'**
  String get runNewInstance;

  /// No description provided for @runDebug.
  ///
  /// In en, this message translates to:
  /// **'Debug'**
  String get runDebug;

  /// No description provided for @runBuild.
  ///
  /// In en, this message translates to:
  /// **'Build'**
  String get runBuild;

  /// No description provided for @runSelectConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Select configuration'**
  String get runSelectConfiguration;

  /// No description provided for @runCompoundConfiguration.
  ///
  /// In en, this message translates to:
  /// **'{name} (compound)'**
  String runCompoundConfiguration(String name);

  /// No description provided for @runSuggestedConfiguration.
  ///
  /// In en, this message translates to:
  /// **'{name} (Suggested)'**
  String runSuggestedConfiguration(String name);

  /// No description provided for @runConfigurationTooltip.
  ///
  /// In en, this message translates to:
  /// **'Run configuration'**
  String get runConfigurationTooltip;

  /// No description provided for @runAlreadyRunningTitle.
  ///
  /// In en, this message translates to:
  /// **'Configuration already running'**
  String get runAlreadyRunningTitle;

  /// No description provided for @runAlreadyRunningMessage.
  ///
  /// In en, this message translates to:
  /// **'Restart the running session, or start a new instance?'**
  String get runAlreadyRunningMessage;

  /// No description provided for @runStopSessionTitle.
  ///
  /// In en, this message translates to:
  /// **'Stop running session?'**
  String get runStopSessionTitle;

  /// No description provided for @runStopSessionMessage.
  ///
  /// In en, this message translates to:
  /// **'\"{name}\" is still running. Stop it and close this tab?'**
  String runStopSessionMessage(String name);

  /// No description provided for @runStopAndClose.
  ///
  /// In en, this message translates to:
  /// **'Stop and close'**
  String get runStopAndClose;

  /// No description provided for @runNoSessions.
  ///
  /// In en, this message translates to:
  /// **'No run sessions'**
  String get runNoSessions;

  /// No description provided for @runClearExited.
  ///
  /// In en, this message translates to:
  /// **'Clear exited sessions'**
  String get runClearExited;

  /// No description provided for @runLoadingOutput.
  ///
  /// In en, this message translates to:
  /// **'Loading run output…'**
  String get runLoadingOutput;

  /// No description provided for @runEmptyOutputHint.
  ///
  /// In en, this message translates to:
  /// **'Run a configuration to see output here'**
  String get runEmptyOutputHint;

  /// No description provided for @runTypeUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown launch type: {type}'**
  String runTypeUnknown(String type);

  /// No description provided for @runTypeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Launch type \"{type}\" is not available on this target'**
  String runTypeUnavailable(String type);

  /// No description provided for @runTypeUnavailableRemote.
  ///
  /// In en, this message translates to:
  /// **'Launch type \"{type}\" is not available on remote targets'**
  String runTypeUnavailableRemote(String type);

  /// No description provided for @runConfigureLaunchItems.
  ///
  /// In en, this message translates to:
  /// **'Configure launch configurations'**
  String get runConfigureLaunchItems;

  /// No description provided for @runConfigurationsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No launch configurations yet'**
  String get runConfigurationsEmpty;

  /// No description provided for @runEditConfigurations.
  ///
  /// In en, this message translates to:
  /// **'Edit configuration'**
  String get runEditConfigurations;

  /// No description provided for @runAddConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Add configuration'**
  String get runAddConfiguration;

  /// No description provided for @runDeleteConfiguration.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get runDeleteConfiguration;

  /// No description provided for @runDeleteConfigurationConfirm.
  ///
  /// In en, this message translates to:
  /// **'Delete configuration \"{name}\"?'**
  String runDeleteConfigurationConfirm(String name);

  /// No description provided for @runStopAndDelete.
  ///
  /// In en, this message translates to:
  /// **'Stop and delete'**
  String get runStopAndDelete;

  /// No description provided for @runApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get runApply;

  /// No description provided for @runDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get runDiscard;

  /// No description provided for @runDiscardChangesTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard changes?'**
  String get runDiscardChangesTitle;

  /// No description provided for @runDiscardChangesMessage.
  ///
  /// In en, this message translates to:
  /// **'You have unsaved changes to this configuration. Apply them, discard them, or cancel?'**
  String get runDiscardChangesMessage;

  /// No description provided for @runSelectFolder.
  ///
  /// In en, this message translates to:
  /// **'Select folder'**
  String get runSelectFolder;

  /// No description provided for @runConfigurationName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get runConfigurationName;

  /// No description provided for @runConfigurationType.
  ///
  /// In en, this message translates to:
  /// **'Type'**
  String get runConfigurationType;

  /// No description provided for @runTypeShellScript.
  ///
  /// In en, this message translates to:
  /// **'Shell Script'**
  String get runTypeShellScript;

  /// No description provided for @runFieldCommand.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get runFieldCommand;

  /// No description provided for @runFieldArgs.
  ///
  /// In en, this message translates to:
  /// **'Arguments'**
  String get runFieldArgs;

  /// No description provided for @runFieldEnv.
  ///
  /// In en, this message translates to:
  /// **'Environment variables'**
  String get runFieldEnv;

  /// No description provided for @runFieldCwd.
  ///
  /// In en, this message translates to:
  /// **'Working directory'**
  String get runFieldCwd;

  /// No description provided for @runFieldShell.
  ///
  /// In en, this message translates to:
  /// **'Run in shell'**
  String get runFieldShell;

  /// No description provided for @runFieldScriptPath.
  ///
  /// In en, this message translates to:
  /// **'Script path'**
  String get runFieldScriptPath;

  /// No description provided for @runFieldScriptText.
  ///
  /// In en, this message translates to:
  /// **'Script text'**
  String get runFieldScriptText;

  /// No description provided for @runFieldExecute.
  ///
  /// In en, this message translates to:
  /// **'Execute'**
  String get runFieldExecute;

  /// No description provided for @runFieldScriptOptions.
  ///
  /// In en, this message translates to:
  /// **'Script options'**
  String get runFieldScriptOptions;

  /// No description provided for @runFieldInterpreterPath.
  ///
  /// In en, this message translates to:
  /// **'Interpreter path'**
  String get runFieldInterpreterPath;

  /// No description provided for @runFieldInterpreterOptions.
  ///
  /// In en, this message translates to:
  /// **'Interpreter options'**
  String get runFieldInterpreterOptions;

  /// No description provided for @runFieldExecuteInTerminal.
  ///
  /// In en, this message translates to:
  /// **'Execute in the terminal'**
  String get runFieldExecuteInTerminal;

  /// No description provided for @runFieldAllowMultipleInstances.
  ///
  /// In en, this message translates to:
  /// **'Allow multiple instances'**
  String get runFieldAllowMultipleInstances;

  /// No description provided for @runFieldActivateToolWindow.
  ///
  /// In en, this message translates to:
  /// **'Activate tool window'**
  String get runFieldActivateToolWindow;

  /// No description provided for @runFieldFocusToolWindow.
  ///
  /// In en, this message translates to:
  /// **'Focus tool window'**
  String get runFieldFocusToolWindow;

  /// No description provided for @runExecuteScriptFile.
  ///
  /// In en, this message translates to:
  /// **'Script file'**
  String get runExecuteScriptFile;

  /// No description provided for @runExecuteScriptText.
  ///
  /// In en, this message translates to:
  /// **'Script text'**
  String get runExecuteScriptText;

  /// No description provided for @runValidationEnvMustBeStringMap.
  ///
  /// In en, this message translates to:
  /// **'Environment must be a map of strings'**
  String get runValidationEnvMustBeStringMap;

  /// No description provided for @runValidationCwdMustBeString.
  ///
  /// In en, this message translates to:
  /// **'Working directory must be a string'**
  String get runValidationCwdMustBeString;

  /// No description provided for @runValidationConfigurationMustBeMap.
  ///
  /// In en, this message translates to:
  /// **'Configuration must be a map'**
  String get runValidationConfigurationMustBeMap;

  /// No description provided for @runValidationExecuteRequired.
  ///
  /// In en, this message translates to:
  /// **'Execute mode is required'**
  String get runValidationExecuteRequired;

  /// No description provided for @runValidationExecuteInvalid.
  ///
  /// In en, this message translates to:
  /// **'Execute must be Script file or Script text'**
  String get runValidationExecuteInvalid;

  /// No description provided for @runValidationScriptPathRequired.
  ///
  /// In en, this message translates to:
  /// **'Script path is required'**
  String get runValidationScriptPathRequired;

  /// No description provided for @runValidationScriptTextRequired.
  ///
  /// In en, this message translates to:
  /// **'Script text is required'**
  String get runValidationScriptTextRequired;

  /// No description provided for @runValidationInterpreterPathMustBeString.
  ///
  /// In en, this message translates to:
  /// **'Interpreter path must be a string'**
  String get runValidationInterpreterPathMustBeString;

  /// No description provided for @runValidationExecuteInTerminalMustBeBoolean.
  ///
  /// In en, this message translates to:
  /// **'Execute in the terminal must be a boolean'**
  String get runValidationExecuteInTerminalMustBeBoolean;

  /// No description provided for @runValidationAllowMultipleInstancesMustBeBoolean.
  ///
  /// In en, this message translates to:
  /// **'Allow multiple instances must be a boolean'**
  String get runValidationAllowMultipleInstancesMustBeBoolean;

  /// No description provided for @runValidationActivateToolWindowMustBeBoolean.
  ///
  /// In en, this message translates to:
  /// **'Activate tool window must be a boolean'**
  String get runValidationActivateToolWindowMustBeBoolean;

  /// No description provided for @runValidationFocusToolWindowMustBeBoolean.
  ///
  /// In en, this message translates to:
  /// **'Focus tool window must be a boolean'**
  String get runValidationFocusToolWindowMustBeBoolean;

  /// No description provided for @shortcutsRunSelected.
  ///
  /// In en, this message translates to:
  /// **'Run Selected Configuration'**
  String get shortcutsRunSelected;

  /// No description provided for @shortcutsRunStop.
  ///
  /// In en, this message translates to:
  /// **'Stop Run'**
  String get shortcutsRunStop;

  /// No description provided for @shortcutsRunRestart.
  ///
  /// In en, this message translates to:
  /// **'Restart Run'**
  String get shortcutsRunRestart;

  /// No description provided for @shortcutsCategoryRun.
  ///
  /// In en, this message translates to:
  /// **'Run'**
  String get shortcutsCategoryRun;

  /// No description provided for @shortcutsCommandPalette.
  ///
  /// In en, this message translates to:
  /// **'Command Palette'**
  String get shortcutsCommandPalette;

  /// No description provided for @commandPaletteSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Type a command…'**
  String get commandPaletteSearchHint;

  /// No description provided for @commandPaletteEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching commands'**
  String get commandPaletteEmpty;

  /// No description provided for @shortcutsTerminalSplitRight.
  ///
  /// In en, this message translates to:
  /// **'Split Terminal Right'**
  String get shortcutsTerminalSplitRight;

  /// No description provided for @shortcutsTerminalSplitDown.
  ///
  /// In en, this message translates to:
  /// **'Split Terminal Down'**
  String get shortcutsTerminalSplitDown;

  /// No description provided for @shortcutsTerminalFocusNextPane.
  ///
  /// In en, this message translates to:
  /// **'Focus Next Pane'**
  String get shortcutsTerminalFocusNextPane;

  /// No description provided for @shortcutsTerminalFocusPrevPane.
  ///
  /// In en, this message translates to:
  /// **'Focus Previous Pane'**
  String get shortcutsTerminalFocusPrevPane;

  /// No description provided for @shortcutsTerminalFocusPaneLeft.
  ///
  /// In en, this message translates to:
  /// **'Focus Pane Left'**
  String get shortcutsTerminalFocusPaneLeft;

  /// No description provided for @shortcutsTerminalFocusPaneRight.
  ///
  /// In en, this message translates to:
  /// **'Focus Pane Right'**
  String get shortcutsTerminalFocusPaneRight;

  /// No description provided for @shortcutsTerminalFocusPaneUp.
  ///
  /// In en, this message translates to:
  /// **'Focus Pane Up'**
  String get shortcutsTerminalFocusPaneUp;

  /// No description provided for @shortcutsTerminalFocusPaneDown.
  ///
  /// In en, this message translates to:
  /// **'Focus Pane Down'**
  String get shortcutsTerminalFocusPaneDown;

  /// No description provided for @shortcutsTerminalZoomPane.
  ///
  /// In en, this message translates to:
  /// **'Toggle Pane Zoom'**
  String get shortcutsTerminalZoomPane;

  /// No description provided for @shortcutsTerminalToggleView.
  ///
  /// In en, this message translates to:
  /// **'Switch Between Terminal and Chat'**
  String get shortcutsTerminalToggleView;

  /// No description provided for @shortcutsTerminalEqualizePanes.
  ///
  /// In en, this message translates to:
  /// **'Equalize Panes'**
  String get shortcutsTerminalEqualizePanes;

  /// No description provided for @shortcutsTerminalClosePane.
  ///
  /// In en, this message translates to:
  /// **'Close Pane'**
  String get shortcutsTerminalClosePane;

  /// No description provided for @shortcutsTerminalLayoutSingle.
  ///
  /// In en, this message translates to:
  /// **'Layout: Single'**
  String get shortcutsTerminalLayoutSingle;

  /// No description provided for @shortcutsTerminalLayoutColumns2.
  ///
  /// In en, this message translates to:
  /// **'Layout: Two Columns'**
  String get shortcutsTerminalLayoutColumns2;

  /// No description provided for @shortcutsTerminalLayoutColumns3.
  ///
  /// In en, this message translates to:
  /// **'Layout: Three Columns'**
  String get shortcutsTerminalLayoutColumns3;

  /// No description provided for @shortcutsTerminalLayoutGrid.
  ///
  /// In en, this message translates to:
  /// **'Layout: Grid'**
  String get shortcutsTerminalLayoutGrid;

  /// No description provided for @shortcutsTerminalLayoutMainStack.
  ///
  /// In en, this message translates to:
  /// **'Layout: Main + Stack'**
  String get shortcutsTerminalLayoutMainStack;

  /// No description provided for @shortcutsTerminalCommandLog.
  ///
  /// In en, this message translates to:
  /// **'Show command log'**
  String get shortcutsTerminalCommandLog;

  /// No description provided for @shortcutsTerminalCommandHistory.
  ///
  /// In en, this message translates to:
  /// **'Show command history'**
  String get shortcutsTerminalCommandHistory;

  /// No description provided for @terminalColorSchemeTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal color scheme'**
  String get terminalColorSchemeTitle;

  /// No description provided for @terminalColorSchemeDescription.
  ///
  /// In en, this message translates to:
  /// **'Manage imported themes and tweak individual colors on top of the selected theme.'**
  String get terminalColorSchemeDescription;

  /// No description provided for @terminalColorSchemeByAuthor.
  ///
  /// In en, this message translates to:
  /// **'by {author}'**
  String terminalColorSchemeByAuthor(String author);

  /// No description provided for @terminalColorPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get terminalColorPreviewTitle;

  /// No description provided for @terminalUseCustomColorsTitle.
  ///
  /// In en, this message translates to:
  /// **'Use custom colors'**
  String get terminalUseCustomColorsTitle;

  /// No description provided for @terminalUseCustomColorsDescription.
  ///
  /// In en, this message translates to:
  /// **'Override individual palette slots on top of the selected scheme.'**
  String get terminalUseCustomColorsDescription;

  /// No description provided for @terminalCustomColorsSectionTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom colors'**
  String get terminalCustomColorsSectionTitle;

  /// No description provided for @terminalColorResetAll.
  ///
  /// In en, this message translates to:
  /// **'Reset all'**
  String get terminalColorResetAll;

  /// No description provided for @terminalColorResetSlot.
  ///
  /// In en, this message translates to:
  /// **'Reset to scheme color'**
  String get terminalColorResetSlot;

  /// No description provided for @terminalColorInvalidHex.
  ///
  /// In en, this message translates to:
  /// **'Enter #RRGGBB or #AARRGGBB'**
  String get terminalColorInvalidHex;

  /// No description provided for @terminalSlotBackground.
  ///
  /// In en, this message translates to:
  /// **'Background'**
  String get terminalSlotBackground;

  /// No description provided for @terminalSlotForeground.
  ///
  /// In en, this message translates to:
  /// **'Foreground'**
  String get terminalSlotForeground;

  /// No description provided for @terminalSlotCursor.
  ///
  /// In en, this message translates to:
  /// **'Cursor'**
  String get terminalSlotCursor;

  /// No description provided for @terminalSlotSelection.
  ///
  /// In en, this message translates to:
  /// **'Selection'**
  String get terminalSlotSelection;

  /// No description provided for @terminalSlotSearchHit.
  ///
  /// In en, this message translates to:
  /// **'Search match'**
  String get terminalSlotSearchHit;

  /// No description provided for @terminalSlotSearchHitCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current match'**
  String get terminalSlotSearchHitCurrent;

  /// No description provided for @terminalSlotSearchHitFg.
  ///
  /// In en, this message translates to:
  /// **'Match text'**
  String get terminalSlotSearchHitFg;

  /// No description provided for @terminalSlotAccent.
  ///
  /// In en, this message translates to:
  /// **'Accent'**
  String get terminalSlotAccent;

  /// No description provided for @terminalSlotAnsiLabel.
  ///
  /// In en, this message translates to:
  /// **'ANSI {index}'**
  String terminalSlotAnsiLabel(String index);

  /// No description provided for @terminalThemeImportAction.
  ///
  /// In en, this message translates to:
  /// **'Import theme…'**
  String get terminalThemeImportAction;

  /// No description provided for @terminalThemeImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import terminal theme'**
  String get terminalThemeImportTitle;

  /// No description provided for @terminalThemeImportDescription.
  ///
  /// In en, this message translates to:
  /// **'Paste an Alacritty TOML or Ghostty config below, or choose a file.'**
  String get terminalThemeImportDescription;

  /// No description provided for @terminalThemeImportNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme name'**
  String get terminalThemeImportNameLabel;

  /// No description provided for @terminalThemeImportSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Theme file contents'**
  String get terminalThemeImportSourceLabel;

  /// No description provided for @terminalThemeImportChooseFile.
  ///
  /// In en, this message translates to:
  /// **'Choose file…'**
  String get terminalThemeImportChooseFile;

  /// No description provided for @terminalThemeImportConfirm.
  ///
  /// In en, this message translates to:
  /// **'Import'**
  String get terminalThemeImportConfirm;

  /// No description provided for @terminalThemeImportFileReadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read that file.'**
  String get terminalThemeImportFileReadFailed;

  /// No description provided for @terminalThemeImportEmptySource.
  ///
  /// In en, this message translates to:
  /// **'Paste the theme contents first.'**
  String get terminalThemeImportEmptySource;

  /// No description provided for @terminalThemeImportErrorFormat.
  ///
  /// In en, this message translates to:
  /// **'Unrecognized format — expected Alacritty TOML ([colors.primary]) or Ghostty key = value lines.'**
  String get terminalThemeImportErrorFormat;

  /// No description provided for @terminalThemeImportErrorBackground.
  ///
  /// In en, this message translates to:
  /// **'No usable background color in that file.'**
  String get terminalThemeImportErrorBackground;

  /// No description provided for @terminalThemeImportErrorForeground.
  ///
  /// In en, this message translates to:
  /// **'No usable foreground color in that file.'**
  String get terminalThemeImportErrorForeground;

  /// No description provided for @terminalThemeImportErrorAnsi.
  ///
  /// In en, this message translates to:
  /// **'Missing the normal ANSI colors (0-7).'**
  String get terminalThemeImportErrorAnsi;

  /// No description provided for @terminalThemeImportSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the imported theme.'**
  String get terminalThemeImportSaveFailed;

  /// No description provided for @terminalThemeImportSuccess.
  ///
  /// In en, this message translates to:
  /// **'Imported “{name}”.'**
  String terminalThemeImportSuccess(String name);

  /// No description provided for @terminalThemeImportDerived.
  ///
  /// In en, this message translates to:
  /// **'Derived from the palette: {slots}'**
  String terminalThemeImportDerived(String slots);

  /// No description provided for @terminalColorSchemeGroupImported.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get terminalColorSchemeGroupImported;

  /// No description provided for @terminalThemeDeleteTooltip.
  ///
  /// In en, this message translates to:
  /// **'Delete imported theme'**
  String get terminalThemeDeleteTooltip;

  /// No description provided for @terminalThemeDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete imported theme?'**
  String get terminalThemeDeleteConfirmTitle;

  /// No description provided for @terminalThemeDeleteConfirmMessage.
  ///
  /// In en, this message translates to:
  /// **'“{name}” will be removed. Terminals using it fall back to the adaptive scheme.'**
  String terminalThemeDeleteConfirmMessage(String name);

  /// No description provided for @terminalThemeDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete that theme.'**
  String get terminalThemeDeleteFailed;

  /// No description provided for @pairingSettingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Device Pairing'**
  String get pairingSettingsTitle;

  /// No description provided for @pairingPageSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Pair a phone over your LAN to mirror and control this desktop\'s terminals.'**
  String get pairingPageSubtitle;

  /// No description provided for @pairingHostDesktopOnly.
  ///
  /// In en, this message translates to:
  /// **'Device pairing host is available on desktop only.'**
  String get pairingHostDesktopOnly;

  /// No description provided for @pairingEnableTitle.
  ///
  /// In en, this message translates to:
  /// **'Allow phones to pair over LAN'**
  String get pairingEnableTitle;

  /// No description provided for @pairingEnableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Phones on the same network can mirror and control this desktop\'s terminal sessions after scanning a QR code.'**
  String get pairingEnableSubtitle;

  /// No description provided for @pairingLocalAddressTitle.
  ///
  /// In en, this message translates to:
  /// **'This computer’s address'**
  String get pairingLocalAddressTitle;

  /// No description provided for @pairingLocalAddressHint.
  ///
  /// In en, this message translates to:
  /// **'Phones must be able to reach this address over Wi-Fi or Tailscale.'**
  String get pairingLocalAddressHint;

  /// No description provided for @pairingLocalAddressAll.
  ///
  /// In en, this message translates to:
  /// **'All interfaces'**
  String get pairingLocalAddressAll;

  /// No description provided for @pairingLocalAddressEntry.
  ///
  /// In en, this message translates to:
  /// **'{ip} ({name})'**
  String pairingLocalAddressEntry(String ip, String name);

  /// No description provided for @pairingLocalAddressCustom.
  ///
  /// In en, this message translates to:
  /// **'Add custom address…'**
  String get pairingLocalAddressCustom;

  /// No description provided for @pairingLocalAddressCustomTitle.
  ///
  /// In en, this message translates to:
  /// **'Custom address'**
  String get pairingLocalAddressCustomTitle;

  /// No description provided for @pairingLocalAddressCustomHint.
  ///
  /// In en, this message translates to:
  /// **'An IP or hostname the phone can reach'**
  String get pairingLocalAddressCustomHint;

  /// No description provided for @pairingLocalAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a valid IP address or hostname.'**
  String get pairingLocalAddressInvalid;

  /// No description provided for @pairingLocalAddressRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh addresses'**
  String get pairingLocalAddressRefresh;

  /// No description provided for @pairingScanToPair.
  ///
  /// In en, this message translates to:
  /// **'Scan to pair'**
  String get pairingScanToPair;

  /// No description provided for @pairingNewCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get pairingNewCode;

  /// No description provided for @pairingGeneratingCode.
  ///
  /// In en, this message translates to:
  /// **'Generating pairing code…'**
  String get pairingGeneratingCode;

  /// No description provided for @pairingEnterAddressManually.
  ///
  /// In en, this message translates to:
  /// **'Or enter one of these addresses manually:'**
  String get pairingEnterAddressManually;

  /// No description provided for @pairingNoLanAddress.
  ///
  /// In en, this message translates to:
  /// **'No LAN address detected.'**
  String get pairingNoLanAddress;

  /// No description provided for @pairingPairedDevices.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get pairingPairedDevices;

  /// No description provided for @pairingNoDevicesYet.
  ///
  /// In en, this message translates to:
  /// **'No devices paired yet.'**
  String get pairingNoDevicesYet;

  /// No description provided for @pairingRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get pairingRevoke;

  /// No description provided for @pairingDesktops.
  ///
  /// In en, this message translates to:
  /// **'Desktops'**
  String get pairingDesktops;

  /// No description provided for @pairingScan.
  ///
  /// In en, this message translates to:
  /// **'Scan'**
  String get pairingScan;

  /// No description provided for @pairingRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get pairingRemove;

  /// No description provided for @pairingNoPairedDesktops.
  ///
  /// In en, this message translates to:
  /// **'No paired desktops yet.'**
  String get pairingNoPairedDesktops;

  /// No description provided for @pairingEmptyHint.
  ///
  /// In en, this message translates to:
  /// **'Open KiteTerm on your desktop, enable device pairing, and scan the QR code it shows.'**
  String get pairingEmptyHint;

  /// No description provided for @pairingScanQrCode.
  ///
  /// In en, this message translates to:
  /// **'Scan QR code'**
  String get pairingScanQrCode;

  /// No description provided for @pairingWaitingForConnection.
  ///
  /// In en, this message translates to:
  /// **'Waiting for connection…'**
  String get pairingWaitingForConnection;

  /// No description provided for @pairingEnterManually.
  ///
  /// In en, this message translates to:
  /// **'Enter manually'**
  String get pairingEnterManually;

  /// No description provided for @pairingPointAtQr.
  ///
  /// In en, this message translates to:
  /// **'Point at the QR code shown in KiteTerm on your desktop.'**
  String get pairingPointAtQr;

  /// No description provided for @pairingEnterPairingCode.
  ///
  /// In en, this message translates to:
  /// **'Enter pairing code'**
  String get pairingEnterPairingCode;

  /// No description provided for @pairingCodeHint.
  ///
  /// In en, this message translates to:
  /// **'teampilot://pair?code=… or the raw code'**
  String get pairingCodeHint;

  /// No description provided for @pairingInvalidCode.
  ///
  /// In en, this message translates to:
  /// **'Not a valid pairing code or link.'**
  String get pairingInvalidCode;

  /// No description provided for @pairingPair.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get pairingPair;

  /// No description provided for @pairingConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair with desktop'**
  String get pairingConfirmTitle;

  /// No description provided for @pairingRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get pairingRetry;

  /// No description provided for @pairingConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get pairingConnect;

  /// No description provided for @pairingConnecting.
  ///
  /// In en, this message translates to:
  /// **'Connecting…'**
  String get pairingConnecting;

  /// No description provided for @pairingConnectionLost.
  ///
  /// In en, this message translates to:
  /// **'Connection lost — reconnecting…'**
  String get pairingConnectionLost;

  /// No description provided for @mobileReconnecting.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting…'**
  String get mobileReconnecting;

  /// No description provided for @mobileRetryNow.
  ///
  /// In en, this message translates to:
  /// **'Retry now'**
  String get mobileRetryNow;

  /// No description provided for @mobileLivePanes.
  ///
  /// In en, this message translates to:
  /// **'{count} live panes'**
  String mobileLivePanes(int count);

  /// No description provided for @mobilePaneActions.
  ///
  /// In en, this message translates to:
  /// **'Pane actions'**
  String get mobilePaneActions;

  /// No description provided for @mobileSwitchPane.
  ///
  /// In en, this message translates to:
  /// **'Switch pane'**
  String get mobileSwitchPane;

  /// No description provided for @mobileResumePane.
  ///
  /// In en, this message translates to:
  /// **'Resume last pane'**
  String get mobileResumePane;

  /// No description provided for @mobileTerminalEnter.
  ///
  /// In en, this message translates to:
  /// **'Enter'**
  String get mobileTerminalEnter;

  /// No description provided for @mobilePinned.
  ///
  /// In en, this message translates to:
  /// **'Pinned'**
  String get mobilePinned;

  /// No description provided for @mobilePinWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Pin on this device'**
  String get mobilePinWorkspace;

  /// No description provided for @mobileUnpinWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Unpin on this device'**
  String get mobileUnpinWorkspace;

  /// No description provided for @mobilePinFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save pinned workspaces.'**
  String get mobilePinFailed;

  /// No description provided for @mobileOfflineReadOnly.
  ///
  /// In en, this message translates to:
  /// **'Offline · Read only'**
  String get mobileOfflineReadOnly;

  /// No description provided for @pairingReconnected.
  ///
  /// In en, this message translates to:
  /// **'Reconnected to the desktop.'**
  String get pairingReconnected;

  /// No description provided for @pairingFailed.
  ///
  /// In en, this message translates to:
  /// **'Pairing failed.'**
  String get pairingFailed;

  /// No description provided for @pairingReadyHint.
  ///
  /// In en, this message translates to:
  /// **'Ready to pair. Make sure this phone and the desktop are on the same network, then tap Connect.'**
  String get pairingReadyHint;

  /// No description provided for @pairingDesktopFallback.
  ///
  /// In en, this message translates to:
  /// **'Desktop'**
  String get pairingDesktopFallback;

  /// No description provided for @mobileTabActivity.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get mobileTabActivity;

  /// No description provided for @moreActions.
  ///
  /// In en, this message translates to:
  /// **'More'**
  String get moreActions;

  /// No description provided for @pairingDisconnect.
  ///
  /// In en, this message translates to:
  /// **'Disconnect'**
  String get pairingDisconnect;

  /// No description provided for @pairingPairDesktop.
  ///
  /// In en, this message translates to:
  /// **'Pair a desktop'**
  String get pairingPairDesktop;

  /// No description provided for @pairingSearchWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'Search workspaces'**
  String get pairingSearchWorkspaces;

  /// No description provided for @pairingOnlyOnline.
  ///
  /// In en, this message translates to:
  /// **'Only online'**
  String get pairingOnlyOnline;

  /// No description provided for @pairingNoMatchingWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'No workspaces match.'**
  String get pairingNoMatchingWorkspaces;

  /// No description provided for @pairingRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get pairingRefresh;

  /// No description provided for @pairingNoWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'No workspaces on this desktop.'**
  String get pairingNoWorkspaces;

  /// No description provided for @pairingNoTerminalSelected.
  ///
  /// In en, this message translates to:
  /// **'No terminal open'**
  String get pairingNoTerminalSelected;

  /// No description provided for @pairingSelectTerminalHint.
  ///
  /// In en, this message translates to:
  /// **'Pick a terminal from the list to mirror it here.'**
  String get pairingSelectTerminalHint;

  /// No description provided for @pairingWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'Workspaces'**
  String get pairingWorkspaces;

  /// No description provided for @pairingLiveBadge.
  ///
  /// In en, this message translates to:
  /// **'Live'**
  String get pairingLiveBadge;

  /// No description provided for @pairingOfflineBadge.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get pairingOfflineBadge;

  /// No description provided for @pairingActivating.
  ///
  /// In en, this message translates to:
  /// **'Activating…'**
  String get pairingActivating;

  /// No description provided for @pairingActivateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not activate that session.'**
  String get pairingActivateFailed;

  /// No description provided for @pairingFallbackOpenedTerminal.
  ///
  /// In en, this message translates to:
  /// **'Chat session unavailable — opened a workspace terminal instead.'**
  String get pairingFallbackOpenedTerminal;

  /// No description provided for @pairingFromAlbum.
  ///
  /// In en, this message translates to:
  /// **'Pick from album'**
  String get pairingFromAlbum;

  /// No description provided for @pairingNoQrInImage.
  ///
  /// In en, this message translates to:
  /// **'No pairing QR code found in that image.'**
  String get pairingNoQrInImage;

  /// No description provided for @pairingManualCodeLabel.
  ///
  /// In en, this message translates to:
  /// **'Or copy this pairing code into the phone:'**
  String get pairingManualCodeLabel;

  /// No description provided for @pairingCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get pairingCopyCode;

  /// No description provided for @pairingMirrorCopySelection.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get pairingMirrorCopySelection;

  /// No description provided for @pairingCodeCopied.
  ///
  /// In en, this message translates to:
  /// **'Pairing code copied.'**
  String get pairingCodeCopied;

  /// No description provided for @pairingCodeTtlHint.
  ///
  /// In en, this message translates to:
  /// **'This code stays valid for about 15 minutes. If pairing fails with an invalid-token error, tap New code and pair again.'**
  String get pairingCodeTtlHint;

  /// No description provided for @pairingLastConnected.
  ///
  /// In en, this message translates to:
  /// **'Last connected {time}'**
  String pairingLastConnected(String time);

  /// No description provided for @pairingLanLabel.
  ///
  /// In en, this message translates to:
  /// **'LAN'**
  String get pairingLanLabel;

  /// No description provided for @pairingStepProgressTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection progress'**
  String get pairingStepProgressTitle;

  /// No description provided for @pairingStageConnect.
  ///
  /// In en, this message translates to:
  /// **'Reach the desktop'**
  String get pairingStageConnect;

  /// No description provided for @pairingStageConnectNote.
  ///
  /// In en, this message translates to:
  /// **'Dialing its LAN address'**
  String get pairingStageConnectNote;

  /// No description provided for @pairingStageSecureChannel.
  ///
  /// In en, this message translates to:
  /// **'Secure the channel'**
  String get pairingStageSecureChannel;

  /// No description provided for @pairingStageSecureChannelNote.
  ///
  /// In en, this message translates to:
  /// **'Key exchange, host key pinned'**
  String get pairingStageSecureChannelNote;

  /// No description provided for @pairingStageAuthenticate.
  ///
  /// In en, this message translates to:
  /// **'Check the pairing code'**
  String get pairingStageAuthenticate;

  /// No description provided for @pairingStageAuthenticateNote.
  ///
  /// In en, this message translates to:
  /// **'Register this device'**
  String get pairingStageAuthenticateNote;

  /// No description provided for @pairingStageLoadWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'Sync workspaces'**
  String get pairingStageLoadWorkspaces;

  /// No description provided for @pairingStageLoadWorkspacesNote.
  ///
  /// In en, this message translates to:
  /// **'Fetch sessions and live terminals'**
  String get pairingStageLoadWorkspacesNote;

  /// No description provided for @pairingConnectionLogTitle.
  ///
  /// In en, this message translates to:
  /// **'Connection log'**
  String get pairingConnectionLogTitle;

  /// No description provided for @pairingLogLineCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{count} line} other{{count} lines}}'**
  String pairingLogLineCount(int count);

  /// No description provided for @pairingConnectedBadge.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get pairingConnectedBadge;

  /// No description provided for @pairingRemovedUndo.
  ///
  /// In en, this message translates to:
  /// **'Removed {name}'**
  String pairingRemovedUndo(String name);

  /// No description provided for @pairingUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get pairingUndo;

  /// No description provided for @pairingOpenTerminalHere.
  ///
  /// In en, this message translates to:
  /// **'Open a terminal here'**
  String get pairingOpenTerminalHere;

  /// No description provided for @pairingNewTerminalHere.
  ///
  /// In en, this message translates to:
  /// **'New terminal'**
  String get pairingNewTerminalHere;

  /// No description provided for @mobileWorkbench.
  ///
  /// In en, this message translates to:
  /// **'Workspace tools'**
  String get mobileWorkbench;

  /// No description provided for @mobileSessions.
  ///
  /// In en, this message translates to:
  /// **'Panes'**
  String get mobileSessions;

  /// No description provided for @mobileAgents.
  ///
  /// In en, this message translates to:
  /// **'Agents'**
  String get mobileAgents;

  /// No description provided for @mobileFiles.
  ///
  /// In en, this message translates to:
  /// **'Files'**
  String get mobileFiles;

  /// No description provided for @mobileGit.
  ///
  /// In en, this message translates to:
  /// **'Git'**
  String get mobileGit;

  /// No description provided for @mobileHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get mobileHistory;

  /// No description provided for @mobileNewChat.
  ///
  /// In en, this message translates to:
  /// **'New chat'**
  String get mobileNewChat;

  /// No description provided for @mobileLaunchHint.
  ///
  /// In en, this message translates to:
  /// **'Opens a new pane on the desktop with the selected CLI. Window defaults stay unchanged.'**
  String get mobileLaunchHint;

  /// No description provided for @mobileRename.
  ///
  /// In en, this message translates to:
  /// **'Rename pane'**
  String get mobileRename;

  /// No description provided for @mobileToChat.
  ///
  /// In en, this message translates to:
  /// **'Show chat'**
  String get mobileToChat;

  /// No description provided for @mobileToTerminal.
  ///
  /// In en, this message translates to:
  /// **'Show terminal'**
  String get mobileToTerminal;

  /// No description provided for @mobileReload.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get mobileReload;

  /// No description provided for @mobileWorkbenchFailed.
  ///
  /// In en, this message translates to:
  /// **'Desktop action unavailable. Refresh the pane or update KiteTerm on the desktop.'**
  String get mobileWorkbenchFailed;

  /// No description provided for @mobileFileFailed.
  ///
  /// In en, this message translates to:
  /// **'Cannot open this item. Preview supports accessible UTF-8 text files up to 128 KiB in this folder.'**
  String get mobileFileFailed;

  /// No description provided for @mobileLimited.
  ///
  /// In en, this message translates to:
  /// **'Showing a limited list. Narrow the scope on the desktop to see more.'**
  String get mobileLimited;

  /// No description provided for @mobileNoFiles.
  ///
  /// In en, this message translates to:
  /// **'No files to display'**
  String get mobileNoFiles;

  /// No description provided for @mobileFindFile.
  ///
  /// In en, this message translates to:
  /// **'Filter this folder'**
  String get mobileFindFile;

  /// No description provided for @mobileEditFile.
  ///
  /// In en, this message translates to:
  /// **'Edit file'**
  String get mobileEditFile;

  /// No description provided for @mobileDiscardEdit.
  ///
  /// In en, this message translates to:
  /// **'Discard your unsaved edits?'**
  String get mobileDiscardEdit;

  /// No description provided for @mobileSaveError.
  ///
  /// In en, this message translates to:
  /// **'Save failed. The file may have changed on the desktop. Copy your edits before reopening it.'**
  String get mobileSaveError;

  /// No description provided for @mobileParent.
  ///
  /// In en, this message translates to:
  /// **'Parent folder'**
  String get mobileParent;

  /// No description provided for @mobileTasksSent.
  ///
  /// In en, this message translates to:
  /// **'Started {sent} of {total} tasks'**
  String mobileTasksSent(Object sent, Object total);

  /// No description provided for @mobileGitConfirm.
  ///
  /// In en, this message translates to:
  /// **'{action} on the desktop for this file?'**
  String mobileGitConfirm(Object action);

  /// No description provided for @mobileHistorySearch.
  ///
  /// In en, this message translates to:
  /// **'Search recent messages in this directory'**
  String get mobileHistorySearch;

  /// No description provided for @mobileTaskHistory.
  ///
  /// In en, this message translates to:
  /// **'Recent runs'**
  String get mobileTaskHistory;

  /// No description provided for @mobileJobRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove this schedule from the desktop?'**
  String get mobileJobRemove;

  /// No description provided for @mobileRefreshNeeded.
  ///
  /// In en, this message translates to:
  /// **'This pane is no longer active.'**
  String get mobileRefreshNeeded;

  /// No description provided for @pairingCreate.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get pairingCreate;

  /// No description provided for @pairingNewWorkspace.
  ///
  /// In en, this message translates to:
  /// **'New workspace'**
  String get pairingNewWorkspace;

  /// No description provided for @pairingNewGroup.
  ///
  /// In en, this message translates to:
  /// **'New group'**
  String get pairingNewGroup;

  /// No description provided for @pairingNewGroupNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. Client work'**
  String get pairingNewGroupNameHint;

  /// No description provided for @pairingNewGroupNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Group name'**
  String get pairingNewGroupNameLabel;

  /// No description provided for @pairingNewGroupHelp.
  ///
  /// In en, this message translates to:
  /// **'Created on the paired desktop — it appears there right away.'**
  String get pairingNewGroupHelp;

  /// No description provided for @pairingNewGroupDuplicate.
  ///
  /// In en, this message translates to:
  /// **'A group with that name already exists. Pick another.'**
  String get pairingNewGroupDuplicate;

  /// No description provided for @pairingCreating.
  ///
  /// In en, this message translates to:
  /// **'Creating…'**
  String get pairingCreating;

  /// No description provided for @pairingGroupCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the group.'**
  String get pairingGroupCreateFailed;

  /// No description provided for @pairingWorkspaceCreateFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the workspace.'**
  String get pairingWorkspaceCreateFailed;

  /// No description provided for @pairingDeleteWorkspaceMessage.
  ///
  /// In en, this message translates to:
  /// **'Deletes all sessions and terminals of \"{name}\" on the desktop too. This cannot be undone.'**
  String pairingDeleteWorkspaceMessage(Object name);

  /// No description provided for @pairingCloseTerminal.
  ///
  /// In en, this message translates to:
  /// **'Close terminal'**
  String get pairingCloseTerminal;

  /// No description provided for @pairingCloseTerminalMessage.
  ///
  /// In en, this message translates to:
  /// **'Close \"{name}\"? The process running in it will be terminated.'**
  String pairingCloseTerminalMessage(Object name);

  /// No description provided for @pairingDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Delete failed'**
  String get pairingDeleteFailed;

  /// No description provided for @pairingDeleting.
  ///
  /// In en, this message translates to:
  /// **'Deleting…'**
  String get pairingDeleting;

  /// No description provided for @pairingNewWorkspaceFolderLabel.
  ///
  /// In en, this message translates to:
  /// **'Folder'**
  String get pairingNewWorkspaceFolderLabel;

  /// No description provided for @pairingNewWorkspaceNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get pairingNewWorkspaceNameLabel;

  /// No description provided for @pairingNewWorkspaceNameHint.
  ///
  /// In en, this message translates to:
  /// **'Defaults to the folder name'**
  String get pairingNewWorkspaceNameHint;

  /// No description provided for @pairingNewWorkspaceNameHintFolder.
  ///
  /// In en, this message translates to:
  /// **'Defaults to the folder name ({name})'**
  String pairingNewWorkspaceNameHintFolder(String name);

  /// No description provided for @pairingNewWorkspaceSubtitle.
  ///
  /// In en, this message translates to:
  /// **'A workspace points at a folder on the host; sessions start inside it.'**
  String get pairingNewWorkspaceSubtitle;

  /// No description provided for @pairingNewWorkspaceFolderHelp.
  ///
  /// In en, this message translates to:
  /// **'Pick a folder on the host, not one on this phone.'**
  String get pairingNewWorkspaceFolderHelp;

  /// No description provided for @pairingNewWorkspaceFolderPicked.
  ///
  /// In en, this message translates to:
  /// **'Sessions will start in this folder.'**
  String get pairingNewWorkspaceFolderPicked;

  /// No description provided for @pairingNoFolderSelected.
  ///
  /// In en, this message translates to:
  /// **'No folder selected'**
  String get pairingNoFolderSelected;

  /// No description provided for @pairingFieldRequired.
  ///
  /// In en, this message translates to:
  /// **'Required'**
  String get pairingFieldRequired;

  /// No description provided for @pairingFieldOptional.
  ///
  /// In en, this message translates to:
  /// **'Optional'**
  String get pairingFieldOptional;

  /// No description provided for @pairingNewWorkspaceGroupLabel.
  ///
  /// In en, this message translates to:
  /// **'Group'**
  String get pairingNewWorkspaceGroupLabel;

  /// No description provided for @pairingBrowseFolder.
  ///
  /// In en, this message translates to:
  /// **'Browse'**
  String get pairingBrowseFolder;

  /// No description provided for @pairingSelectFolderFirst.
  ///
  /// In en, this message translates to:
  /// **'Pick a folder first.'**
  String get pairingSelectFolderFirst;

  /// No description provided for @pairingSelectThisFolder.
  ///
  /// In en, this message translates to:
  /// **'Select this folder'**
  String get pairingSelectThisFolder;

  /// No description provided for @pairingParentDirectory.
  ///
  /// In en, this message translates to:
  /// **'Parent directory'**
  String get pairingParentDirectory;

  /// No description provided for @pairingBrowseTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder'**
  String get pairingBrowseTitle;

  /// No description provided for @pairingBrowseEmpty.
  ///
  /// In en, this message translates to:
  /// **'No subfolders here.'**
  String get pairingBrowseEmpty;

  /// No description provided for @pairingBrowseFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not list this folder.'**
  String get pairingBrowseFailed;

  /// No description provided for @pairingBrowseThisComputer.
  ///
  /// In en, this message translates to:
  /// **'This computer'**
  String get pairingBrowseThisComputer;

  /// No description provided for @pairingBrowseCurrentDrive.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get pairingBrowseCurrentDrive;

  /// No description provided for @pairingBrowseTitleOn.
  ///
  /// In en, this message translates to:
  /// **'Choose a folder on {target}'**
  String pairingBrowseTitleOn(String target);

  /// No description provided for @pairingChangesFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read changes from the desktop.'**
  String get pairingChangesFailed;

  /// No description provided for @pairingChangesBranch.
  ///
  /// In en, this message translates to:
  /// **'on {branch}'**
  String pairingChangesBranch(String branch);

  /// No description provided for @pairingDiffEmpty.
  ///
  /// In en, this message translates to:
  /// **'No diff for this file.'**
  String get pairingDiffEmpty;

  /// No description provided for @pairingDiffFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the diff.'**
  String get pairingDiffFailed;

  /// No description provided for @pairingNewWorkspaceTargetLabel.
  ///
  /// In en, this message translates to:
  /// **'Machine'**
  String get pairingNewWorkspaceTargetLabel;

  /// No description provided for @mobileToolbarHideKeyboard.
  ///
  /// In en, this message translates to:
  /// **'Hide keyboard'**
  String get mobileToolbarHideKeyboard;

  /// No description provided for @mobileToolbarCustomize.
  ///
  /// In en, this message translates to:
  /// **'Customize keys'**
  String get mobileToolbarCustomize;

  /// No description provided for @mobileToolbarVisibleGroups.
  ///
  /// In en, this message translates to:
  /// **'Visible groups: {count}'**
  String mobileToolbarVisibleGroups(int count);

  /// No description provided for @mobileToolbarMostUsed.
  ///
  /// In en, this message translates to:
  /// **'Most used'**
  String get mobileToolbarMostUsed;

  /// No description provided for @mobileToolbarReorderHint.
  ///
  /// In en, this message translates to:
  /// **'Drag to reorder. The first groups appear first on the bar.'**
  String get mobileToolbarReorderHint;

  /// No description provided for @mobileToolbarReset.
  ///
  /// In en, this message translates to:
  /// **'Reset to default'**
  String get mobileToolbarReset;

  /// No description provided for @mobileToolbarGroupArrows.
  ///
  /// In en, this message translates to:
  /// **'Arrows'**
  String get mobileToolbarGroupArrows;

  /// No description provided for @mobileToolbarGroupClipboard.
  ///
  /// In en, this message translates to:
  /// **'Clipboard'**
  String get mobileToolbarGroupClipboard;

  /// No description provided for @mobileToolbarGroupTerminalCtrl.
  ///
  /// In en, this message translates to:
  /// **'Terminal control'**
  String get mobileToolbarGroupTerminalCtrl;

  /// No description provided for @mobileToolbarGroupSignals.
  ///
  /// In en, this message translates to:
  /// **'Signals'**
  String get mobileToolbarGroupSignals;

  /// No description provided for @mobileToolbarGroupSymbols1.
  ///
  /// In en, this message translates to:
  /// **'Symbols 1'**
  String get mobileToolbarGroupSymbols1;

  /// No description provided for @mobileToolbarGroupNavigation.
  ///
  /// In en, this message translates to:
  /// **'Navigation'**
  String get mobileToolbarGroupNavigation;

  /// No description provided for @mobileToolbarGroupEditing.
  ///
  /// In en, this message translates to:
  /// **'Editing'**
  String get mobileToolbarGroupEditing;

  /// No description provided for @mobileToolbarGroupSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get mobileToolbarGroupSearch;

  /// No description provided for @mobileToolbarGroupPunctuation.
  ///
  /// In en, this message translates to:
  /// **'Punctuation'**
  String get mobileToolbarGroupPunctuation;

  /// No description provided for @mobileToolbarGroupSymbols2.
  ///
  /// In en, this message translates to:
  /// **'Symbols 2'**
  String get mobileToolbarGroupSymbols2;

  /// No description provided for @mobileToolbarGroupBrackets1.
  ///
  /// In en, this message translates to:
  /// **'Brackets 1'**
  String get mobileToolbarGroupBrackets1;

  /// No description provided for @mobileToolbarGroupBrackets2.
  ///
  /// In en, this message translates to:
  /// **'Brackets 2'**
  String get mobileToolbarGroupBrackets2;

  /// No description provided for @mobileToolbarGroupFkeys1.
  ///
  /// In en, this message translates to:
  /// **'F1–F4'**
  String get mobileToolbarGroupFkeys1;

  /// No description provided for @mobileToolbarGroupFkeys2.
  ///
  /// In en, this message translates to:
  /// **'F5–F8'**
  String get mobileToolbarGroupFkeys2;

  /// No description provided for @mobileToolbarGroupFkeys3.
  ///
  /// In en, this message translates to:
  /// **'F9–F12'**
  String get mobileToolbarGroupFkeys3;

  /// No description provided for @mobileToolbarGroupAdvanced.
  ///
  /// In en, this message translates to:
  /// **'Advanced control'**
  String get mobileToolbarGroupAdvanced;

  /// No description provided for @mobileComposerHint.
  ///
  /// In en, this message translates to:
  /// **'Type a command'**
  String get mobileComposerHint;

  /// No description provided for @mobileComposerOpen.
  ///
  /// In en, this message translates to:
  /// **'Compose text'**
  String get mobileComposerOpen;

  /// No description provided for @mobileComposerClose.
  ///
  /// In en, this message translates to:
  /// **'Close composer'**
  String get mobileComposerClose;

  /// No description provided for @mobileComposerSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get mobileComposerSend;

  /// No description provided for @mobileComposerSubmitOn.
  ///
  /// In en, this message translates to:
  /// **'Send with Return'**
  String get mobileComposerSubmitOn;

  /// No description provided for @mobileComposerSubmitOff.
  ///
  /// In en, this message translates to:
  /// **'Send without Return'**
  String get mobileComposerSubmitOff;

  /// No description provided for @mobileComposerAttach.
  ///
  /// In en, this message translates to:
  /// **'Attach image or video'**
  String get mobileComposerAttach;

  /// No description provided for @mobileComposerCancelUpload.
  ///
  /// In en, this message translates to:
  /// **'Cancel upload'**
  String get mobileComposerCancelUpload;

  /// No description provided for @mediaUploadProgress.
  ///
  /// In en, this message translates to:
  /// **'{percent}% · {sent}/{total} MB'**
  String mediaUploadProgress(int percent, int sent, int total);

  /// No description provided for @mediaUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Upload failed'**
  String get mediaUploadFailed;

  /// No description provided for @mediaUploadImageTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Image is larger than {mb} MB'**
  String mediaUploadImageTooLarge(int mb);

  /// No description provided for @mediaUploadVideoTooLarge.
  ///
  /// In en, this message translates to:
  /// **'Video is larger than {mb} MB'**
  String mediaUploadVideoTooLarge(int mb);

  /// No description provided for @mediaUploadUnsupportedType.
  ///
  /// In en, this message translates to:
  /// **'That file type is not supported'**
  String get mediaUploadUnsupportedType;

  /// No description provided for @voiceInputStart.
  ///
  /// In en, this message translates to:
  /// **'Start dictation'**
  String get voiceInputStart;

  /// No description provided for @voiceInputStop.
  ///
  /// In en, this message translates to:
  /// **'Stop dictation'**
  String get voiceInputStop;

  /// No description provided for @voiceInputBadgeSystem.
  ///
  /// In en, this message translates to:
  /// **'SYS'**
  String get voiceInputBadgeSystem;

  /// No description provided for @voiceInputBadgeVolcengine.
  ///
  /// In en, this message translates to:
  /// **'DOU'**
  String get voiceInputBadgeVolcengine;

  /// No description provided for @voiceInputBadgeAliyun.
  ///
  /// In en, this message translates to:
  /// **'ALI'**
  String get voiceInputBadgeAliyun;

  /// No description provided for @voiceInputPermissionDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone access denied. Enable it in system settings.'**
  String get voiceInputPermissionDenied;

  /// No description provided for @voiceInputFailed.
  ///
  /// In en, this message translates to:
  /// **'Voice input failed'**
  String get voiceInputFailed;

  /// No description provided for @voiceInputSettings.
  ///
  /// In en, this message translates to:
  /// **'Voice input'**
  String get voiceInputSettings;

  /// No description provided for @voiceInputProvider.
  ///
  /// In en, this message translates to:
  /// **'Recognition service'**
  String get voiceInputProvider;

  /// No description provided for @voiceInputProviderSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get voiceInputProviderSystem;

  /// No description provided for @voiceInputProviderVolcengine.
  ///
  /// In en, this message translates to:
  /// **'Doubao (Volcengine)'**
  String get voiceInputProviderVolcengine;

  /// No description provided for @voiceInputProviderAliyun.
  ///
  /// In en, this message translates to:
  /// **'Alibaba Cloud NLS'**
  String get voiceInputProviderAliyun;

  /// No description provided for @voiceInputLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get voiceInputLanguage;

  /// No description provided for @voiceInputLanguageDefault.
  ///
  /// In en, this message translates to:
  /// **'System default'**
  String get voiceInputLanguageDefault;

  /// No description provided for @voiceInputCredentials.
  ///
  /// In en, this message translates to:
  /// **'Credentials'**
  String get voiceInputCredentials;

  /// No description provided for @voiceInputVolcAppId.
  ///
  /// In en, this message translates to:
  /// **'App ID'**
  String get voiceInputVolcAppId;

  /// No description provided for @voiceInputVolcAccessToken.
  ///
  /// In en, this message translates to:
  /// **'Access token'**
  String get voiceInputVolcAccessToken;

  /// No description provided for @voiceInputAliyunAccessKeyId.
  ///
  /// In en, this message translates to:
  /// **'AccessKey ID'**
  String get voiceInputAliyunAccessKeyId;

  /// No description provided for @voiceInputAliyunAccessKeySecret.
  ///
  /// In en, this message translates to:
  /// **'AccessKey secret'**
  String get voiceInputAliyunAccessKeySecret;

  /// No description provided for @voiceInputAliyunAppKey.
  ///
  /// In en, this message translates to:
  /// **'App key'**
  String get voiceInputAliyunAppKey;

  /// No description provided for @voiceInputTestConnection.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get voiceInputTestConnection;

  /// No description provided for @voiceInputTestPassed.
  ///
  /// In en, this message translates to:
  /// **'Connected in {ms} ms'**
  String voiceInputTestPassed(int ms);

  /// No description provided for @voiceInputTestFailed.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get voiceInputTestFailed;

  /// No description provided for @voiceInputCloudPrivacyNote.
  ///
  /// In en, this message translates to:
  /// **'Audio is sent directly to the cloud provider, not through the encrypted pairing channel.'**
  String get voiceInputCloudPrivacyNote;

  /// No description provided for @chatPaneAgentStarting.
  ///
  /// In en, this message translates to:
  /// **'The agent is starting. Its first message will appear here.'**
  String get chatPaneAgentStarting;

  /// No description provided for @mobileChatAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to message'**
  String get mobileChatAdd;

  /// No description provided for @mobileTransferUpload.
  ///
  /// In en, this message translates to:
  /// **'Upload file'**
  String get mobileTransferUpload;

  /// No description provided for @mobileTransferDownload.
  ///
  /// In en, this message translates to:
  /// **'Download to device'**
  String get mobileTransferDownload;

  /// No description provided for @mobileTransferPick.
  ///
  /// In en, this message translates to:
  /// **'Choose a file to upload'**
  String get mobileTransferPick;

  /// No description provided for @mobileTransferHint.
  ///
  /// In en, this message translates to:
  /// **'Up to 16 GiB per file. Paused and disconnected transfers keep their progress for 30 minutes.'**
  String get mobileTransferHint;

  /// No description provided for @mobileTransferSaving.
  ///
  /// In en, this message translates to:
  /// **'Saving to this device…'**
  String get mobileTransferSaving;

  /// No description provided for @mobileTransferOffline.
  ///
  /// In en, this message translates to:
  /// **'Connection lost. Progress kept; it will continue after reconnecting.'**
  String get mobileTransferOffline;

  /// No description provided for @mobileTransferPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get mobileTransferPaused;

  /// No description provided for @mobileTransferPausing.
  ///
  /// In en, this message translates to:
  /// **'Pausing…'**
  String get mobileTransferPausing;

  /// No description provided for @mobileTransferRunning.
  ///
  /// In en, this message translates to:
  /// **'{action}…'**
  String mobileTransferRunning(String action);

  /// No description provided for @mobileTransferUploadAction.
  ///
  /// In en, this message translates to:
  /// **'Uploading'**
  String get mobileTransferUploadAction;

  /// No description provided for @mobileTransferDownloadAction.
  ///
  /// In en, this message translates to:
  /// **'Downloading'**
  String get mobileTransferDownloadAction;

  /// No description provided for @mobileTransferPause.
  ///
  /// In en, this message translates to:
  /// **'Pause transfer'**
  String get mobileTransferPause;

  /// No description provided for @mobileTransferResume.
  ///
  /// In en, this message translates to:
  /// **'Resume transfer'**
  String get mobileTransferResume;

  /// No description provided for @mobileTransferCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel transfer'**
  String get mobileTransferCancel;

  /// No description provided for @mobileTransferDismiss.
  ///
  /// In en, this message translates to:
  /// **'Dismiss'**
  String get mobileTransferDismiss;

  /// No description provided for @mobileTransferComplete.
  ///
  /// In en, this message translates to:
  /// **'Transferred {name}, {size}'**
  String mobileTransferComplete(String name, String size);

  /// No description provided for @mobileTransferSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved to: {path}'**
  String mobileTransferSaved(String path);

  /// Disk full, network errors and stale checkpoints use this message.
  ///
  /// In en, this message translates to:
  /// **'Transfer failed. Try again.'**
  String get mobileTransferFailed;

  /// No description provided for @mobileAgentSettings.
  ///
  /// In en, this message translates to:
  /// **'Agent and model'**
  String get mobileAgentSettings;

  /// No description provided for @mobileAgentLabel.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get mobileAgentLabel;

  /// No description provided for @mobileAgentEffort.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort'**
  String get mobileAgentEffort;

  /// No description provided for @mobileEffortName.
  ///
  /// In en, this message translates to:
  /// **'{level, select, off{off} minimal{minimal} low{low} medium{medium} high{high} xhigh{extra high} max{max} other{{level}}}'**
  String mobileEffortName(String level);

  /// No description provided for @mobileAgentDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get mobileAgentDone;

  /// No description provided for @mobileAgentSession.
  ///
  /// In en, this message translates to:
  /// **'Switch to an open session'**
  String get mobileAgentSession;

  /// No description provided for @mobileAgentNew.
  ///
  /// In en, this message translates to:
  /// **'Start an agent in this directory'**
  String get mobileAgentNew;

  /// No description provided for @mobileAgentSwitchHint.
  ///
  /// In en, this message translates to:
  /// **'Each session keeps its own history and draft. Running tasks continue when you switch.'**
  String get mobileAgentSwitchHint;

  /// No description provided for @mobileAgentBusy.
  ///
  /// In en, this message translates to:
  /// **'You can change the model and reasoning effort when this turn ends.'**
  String get mobileAgentBusy;

  /// No description provided for @mobileAgentPending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the agent to confirm…'**
  String get mobileAgentPending;

  /// No description provided for @mobileAgentUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'The agent has not confirmed the change. Check the current settings.'**
  String get mobileAgentUnconfirmed;

  /// No description provided for @mobileAgentDefault.
  ///
  /// In en, this message translates to:
  /// **'Default'**
  String get mobileAgentDefault;

  /// No description provided for @mobileAgentCommandSource.
  ///
  /// In en, this message translates to:
  /// **'Agent command'**
  String get mobileAgentCommandSource;

  /// No description provided for @mobileAgentAdapterSource.
  ///
  /// In en, this message translates to:
  /// **'Built-in adapter'**
  String get mobileAgentAdapterSource;

  /// No description provided for @mobileAgentLocalSource.
  ///
  /// In en, this message translates to:
  /// **'App action'**
  String get mobileAgentLocalSource;

  /// No description provided for @mobileChatPhoto.
  ///
  /// In en, this message translates to:
  /// **'Photos'**
  String get mobileChatPhoto;

  /// No description provided for @mobileChatWorkspaceFiles.
  ///
  /// In en, this message translates to:
  /// **'Workspace files'**
  String get mobileChatWorkspaceFiles;

  /// No description provided for @mobileChatSkills.
  ///
  /// In en, this message translates to:
  /// **'Skills'**
  String get mobileChatSkills;

  /// No description provided for @mobileChatCommands.
  ///
  /// In en, this message translates to:
  /// **'Commands'**
  String get mobileChatCommands;

  /// No description provided for @mobileChatJump.
  ///
  /// In en, this message translates to:
  /// **'Jump to latest message'**
  String get mobileChatJump;

  /// No description provided for @mobileChatWorking.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get mobileChatWorking;

  /// No description provided for @mobileChatElapsed.
  ///
  /// In en, this message translates to:
  /// **'Working for {seconds}s'**
  String mobileChatElapsed(int seconds);

  /// No description provided for @mobileChatMinutesSeconds.
  ///
  /// In en, this message translates to:
  /// **'{minutes}m {seconds}s'**
  String mobileChatMinutesSeconds(int minutes, int seconds);

  /// No description provided for @mobileToolRunCommands.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Ran 1 command} other{Ran {count} commands}}'**
  String mobileToolRunCommands(int count);

  /// No description provided for @mobileToolRunTools.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Ran 1 tool} other{Ran {count} tools}}'**
  String mobileToolRunTools(int count);

  /// No description provided for @mobileToolRunRunning.
  ///
  /// In en, this message translates to:
  /// **'Running {tool}'**
  String mobileToolRunRunning(Object tool);

  /// No description provided for @mobileToolRunRunningGeneric.
  ///
  /// In en, this message translates to:
  /// **'Running tool'**
  String get mobileToolRunRunningGeneric;

  /// No description provided for @mobileToolRunFailed.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 failed} other{{count} failed}}'**
  String mobileToolRunFailed(int count);

  /// No description provided for @mobileSubagentRanCount.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Ran 1 subagent} other{Ran {count} subagents}}'**
  String mobileSubagentRanCount(int count);

  /// No description provided for @mobileSubagentWorking.
  ///
  /// In en, this message translates to:
  /// **'Subagent running'**
  String get mobileSubagentWorking;

  /// No description provided for @mobileSubagentsLive.
  ///
  /// In en, this message translates to:
  /// **'{count} subagents'**
  String mobileSubagentsLive(int count);

  /// No description provided for @mobileToolInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Interrupted'**
  String get mobileToolInterrupted;

  /// No description provided for @mobileToolRunInterrupted.
  ///
  /// In en, this message translates to:
  /// **'{count} interrupted'**
  String mobileToolRunInterrupted(int count);

  /// No description provided for @mobileChatSessions.
  ///
  /// In en, this message translates to:
  /// **'Switch session'**
  String get mobileChatSessions;

  /// No description provided for @mobileChatModel.
  ///
  /// In en, this message translates to:
  /// **'Choose model'**
  String get mobileChatModel;

  /// No description provided for @mobileChatEffort.
  ///
  /// In en, this message translates to:
  /// **'Choose reasoning effort'**
  String get mobileChatEffort;

  /// No description provided for @mobileChatDraft.
  ///
  /// In en, this message translates to:
  /// **'Type a message'**
  String get mobileChatDraft;

  /// No description provided for @mobileChatFileLimit.
  ///
  /// In en, this message translates to:
  /// **'Up to 8 files, 2 MiB total'**
  String get mobileChatFileLimit;

  /// No description provided for @mobileChatAgentCommand.
  ///
  /// In en, this message translates to:
  /// **'Insert agent command'**
  String get mobileChatAgentCommand;

  /// No description provided for @chatPaneComposerHint.
  ///
  /// In en, this message translates to:
  /// **'Message the agent…'**
  String get chatPaneComposerHint;

  /// No description provided for @chatPaneComposerNeedsAgent.
  ///
  /// In en, this message translates to:
  /// **'Start the agent in the terminal first, then message it here.'**
  String get chatPaneComposerNeedsAgent;

  /// No description provided for @chatPanePromptUndelivered.
  ///
  /// In en, this message translates to:
  /// **'The prompt did not arrive: no agent is running in this terminal, or the chat view is following another window\'s session. The text is back in the box.'**
  String get chatPanePromptUndelivered;

  /// No description provided for @chatPanePromptUndeliveredAgent.
  ///
  /// In en, this message translates to:
  /// **'The prompt did not arrive: the agent never recorded it as a conversation row. Show the terminal to see whether it is waiting on a confirmation or reporting an error. The text is back in the box.'**
  String get chatPanePromptUndeliveredAgent;

  /// No description provided for @chatPaneForeignSession.
  ///
  /// In en, this message translates to:
  /// **'This session did not start in this pane, so a prompt may not reach it.'**
  String get chatPaneForeignSession;

  /// No description provided for @chatAttach.
  ///
  /// In en, this message translates to:
  /// **'Attach images or text files (up to 8 files, 2 MiB total)'**
  String get chatAttach;

  /// No description provided for @chatAttachDesktop.
  ///
  /// In en, this message translates to:
  /// **'Choose files, drop them into the chat, or paste a screenshot (up to 8 files, 2 MiB total)'**
  String get chatAttachDesktop;

  /// No description provided for @chatFileError.
  ///
  /// In en, this message translates to:
  /// **'Could not add the selection. Attach up to 8 files totaling 2 MiB. Use UTF-8 text up to 128 KiB per file or images supported by this agent.'**
  String get chatFileError;

  /// No description provided for @chatCopyCode.
  ///
  /// In en, this message translates to:
  /// **'Copy code'**
  String get chatCopyCode;

  /// No description provided for @agentBoard.
  ///
  /// In en, this message translates to:
  /// **'Agent dashboard'**
  String get agentBoard;

  /// No description provided for @agentBoardEmpty.
  ///
  /// In en, this message translates to:
  /// **'Open a native chat in this workspace first.'**
  String get agentBoardEmpty;

  /// No description provided for @agentWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for input'**
  String get agentWaiting;

  /// No description provided for @agentRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get agentRunning;

  /// No description provided for @agentReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get agentReady;

  /// No description provided for @agentTask.
  ///
  /// In en, this message translates to:
  /// **'Task for selected agents'**
  String get agentTask;

  /// No description provided for @agentRunSelected.
  ///
  /// In en, this message translates to:
  /// **'Run in selected chats'**
  String get agentRunSelected;

  /// No description provided for @agentLibrary.
  ///
  /// In en, this message translates to:
  /// **'Session library'**
  String get agentLibrary;

  /// No description provided for @agentAccount.
  ///
  /// In en, this message translates to:
  /// **'Account profile'**
  String get agentAccount;

  /// No description provided for @agentProfileInvalid.
  ///
  /// In en, this message translates to:
  /// **'Use 1–40 letters, numbers, underscores or hyphens. Check local storage access.'**
  String get agentProfileInvalid;

  /// No description provided for @agentProfileHint.
  ///
  /// In en, this message translates to:
  /// **'Local profile name. Leave blank for the default account.'**
  String get agentProfileHint;

  /// No description provided for @agentSchedule.
  ///
  /// In en, this message translates to:
  /// **'Repeat while these panes are open'**
  String get agentSchedule;

  /// No description provided for @agentMinutes.
  ///
  /// In en, this message translates to:
  /// **'Interval in minutes'**
  String get agentMinutes;

  /// No description provided for @agentPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get agentPause;

  /// No description provided for @agentResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get agentResume;

  /// No description provided for @agentRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get agentRemove;

  /// No description provided for @agentSkipped.
  ///
  /// In en, this message translates to:
  /// **'Skipped'**
  String get agentSkipped;

  /// No description provided for @agentFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get agentFailed;

  /// No description provided for @agentProfileDefault.
  ///
  /// In en, this message translates to:
  /// **'Default profile'**
  String get agentProfileDefault;

  /// No description provided for @agentProfileUsage.
  ///
  /// In en, this message translates to:
  /// **'Reported tokens in open chats'**
  String get agentProfileUsage;

  /// No description provided for @agentUseProfile.
  ///
  /// In en, this message translates to:
  /// **'Use this profile in a new pane'**
  String get agentUseProfile;

  /// No description provided for @agentSearchHistory.
  ///
  /// In en, this message translates to:
  /// **'Search recent message text'**
  String get agentSearchHistory;

  /// No description provided for @chatHistoryCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current folder'**
  String get chatHistoryCurrent;

  /// No description provided for @chatHistoryAll.
  ///
  /// In en, this message translates to:
  /// **'All workspaces'**
  String get chatHistoryAll;

  /// No description provided for @chatHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'Search by workspace, folder, CLI, title or session ID'**
  String get chatHistoryHint;

  /// No description provided for @chatHistoryScope.
  ///
  /// In en, this message translates to:
  /// **'Search on {target} with profile {profile}. Open results in a new pane here using the original folder.'**
  String chatHistoryScope(Object profile, Object target);

  /// No description provided for @chatHistoryStop.
  ///
  /// In en, this message translates to:
  /// **'Stop search'**
  String get chatHistoryStop;

  /// No description provided for @chatSshDisconnected.
  ///
  /// In en, this message translates to:
  /// **'SSH agent disconnected. Interrupted messages will not be resent.'**
  String get chatSshDisconnected;

  /// No description provided for @chatReconnect.
  ///
  /// In en, this message translates to:
  /// **'Reconnect'**
  String get chatReconnect;

  /// No description provided for @chatEditText.
  ///
  /// In en, this message translates to:
  /// **'Edit as a new message (Ctrl/⌘ + ↑ for the last message)'**
  String get chatEditText;

  /// No description provided for @chatResendText.
  ///
  /// In en, this message translates to:
  /// **'Resend text without attachments'**
  String get chatResendText;

  /// No description provided for @chatQuoteText.
  ///
  /// In en, this message translates to:
  /// **'Quote in a new message'**
  String get chatQuoteText;

  /// No description provided for @chatScheduleRestore.
  ///
  /// In en, this message translates to:
  /// **'Restore this schedule after restart'**
  String get chatScheduleRestore;

  /// No description provided for @chatScheduleHint.
  ///
  /// In en, this message translates to:
  /// **'Saves the prompt locally and starts a fresh chat in the same folder and profile on restart. Closing the pane removes the schedule.'**
  String get chatScheduleHint;

  /// No description provided for @chatScheduleError.
  ///
  /// In en, this message translates to:
  /// **'Could not save or restore a schedule. Check local storage and the agent profile.'**
  String get chatScheduleError;

  /// No description provided for @chatOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline index'**
  String get chatOffline;

  /// No description provided for @chatOfflineSearch.
  ///
  /// In en, this message translates to:
  /// **'Search indexed messages'**
  String get chatOfflineSearch;

  /// No description provided for @chatIndexRefresh.
  ///
  /// In en, this message translates to:
  /// **'Rebuild index'**
  String get chatIndexRefresh;

  /// No description provided for @chatIndexRemove.
  ///
  /// In en, this message translates to:
  /// **'Clear index'**
  String get chatIndexRemove;

  /// No description provided for @chatIndexHint.
  ///
  /// In en, this message translates to:
  /// **'Rebuild saves visible messages on this device in plain text for the selected folders, target and profile. Results reflect the last build.'**
  String get chatIndexHint;

  /// No description provided for @chatIndexFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not update or read the local history index.'**
  String get chatIndexFailed;

  /// No description provided for @chatIndexStop.
  ///
  /// In en, this message translates to:
  /// **'Stop indexing'**
  String get chatIndexStop;

  /// No description provided for @chatIndexCount.
  ///
  /// In en, this message translates to:
  /// **'{count} sessions indexed'**
  String chatIndexCount(Object count);

  /// No description provided for @agentSearchPartial.
  ///
  /// In en, this message translates to:
  /// **'Some sessions were unreadable or truncated.'**
  String get agentSearchPartial;

  /// No description provided for @agentDone.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentDone;

  /// No description provided for @agentContentError.
  ///
  /// In en, this message translates to:
  /// **'Could not load or save this content. Check the network, file type and storage access.'**
  String get agentContentError;

  /// No description provided for @agentBrowse.
  ///
  /// In en, this message translates to:
  /// **'Browse anthropics/skills on GitHub'**
  String get agentBrowse;

  /// No description provided for @agentReviewSkill.
  ///
  /// In en, this message translates to:
  /// **'Review the full instructions before adding them. Only this Markdown is saved. Scripts and linked resources are excluded. A skill with the same name will be replaced.'**
  String get agentReviewSkill;

  /// No description provided for @agentSkills.
  ///
  /// In en, this message translates to:
  /// **'Skill catalog'**
  String get agentSkills;

  /// No description provided for @agentImport.
  ///
  /// In en, this message translates to:
  /// **'Import Markdown skill'**
  String get agentImport;

  /// No description provided for @agentInstall.
  ///
  /// In en, this message translates to:
  /// **'Add to my skills'**
  String get agentInstall;

  /// No description provided for @agentInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert in task'**
  String get agentInsert;

  /// No description provided for @agentArtifact.
  ///
  /// In en, this message translates to:
  /// **'Preview and share response'**
  String get agentArtifact;

  /// No description provided for @agentExport.
  ///
  /// In en, this message translates to:
  /// **'Save Markdown'**
  String get agentExport;

  /// No description provided for @agentCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy for sharing'**
  String get agentCopy;

  /// No description provided for @chatLaunchAgent.
  ///
  /// In en, this message translates to:
  /// **'Launch agent'**
  String get chatLaunchAgent;

  /// No description provided for @chatNative.
  ///
  /// In en, this message translates to:
  /// **'Native chat'**
  String get chatNative;

  /// No description provided for @chatDepth.
  ///
  /// In en, this message translates to:
  /// **'Reasoning effort'**
  String get chatDepth;

  /// No description provided for @chatUsage.
  ///
  /// In en, this message translates to:
  /// **'Tokens'**
  String get chatUsage;

  /// No description provided for @chatPaneSend.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get chatPaneSend;

  /// No description provided for @chatPaneThoughts.
  ///
  /// In en, this message translates to:
  /// **'Thinking'**
  String get chatPaneThoughts;

  /// No description provided for @chatPaneCompacted.
  ///
  /// In en, this message translates to:
  /// **'Context compacted'**
  String get chatPaneCompacted;

  /// No description provided for @chatPaneEmpty.
  ///
  /// In en, this message translates to:
  /// **'Nothing here yet. Send a message to start.'**
  String get chatPaneEmpty;

  /// No description provided for @chatPaneUnavailableNoDirectory.
  ///
  /// In en, this message translates to:
  /// **'Open a terminal in a folder first.'**
  String get chatPaneUnavailableNoDirectory;

  /// No description provided for @chatPaneUnavailableNoSession.
  ///
  /// In en, this message translates to:
  /// **'No agent session recorded for this folder yet. Start one in the terminal.'**
  String get chatPaneUnavailableNoSession;

  /// No description provided for @chatPaneUnavailableUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This agent stores its session in a format the chat view cannot read yet — use the terminal.'**
  String get chatPaneUnavailableUnsupported;

  /// No description provided for @chatPaneUnavailableRead.
  ///
  /// In en, this message translates to:
  /// **'Could not read the session transcript.'**
  String get chatPaneUnavailableRead;

  /// No description provided for @chatPaneStop.
  ///
  /// In en, this message translates to:
  /// **'Stop generating'**
  String get chatPaneStop;

  /// No description provided for @chatPaneModel.
  ///
  /// In en, this message translates to:
  /// **'Model'**
  String get chatPaneModel;

  /// No description provided for @chatPaneCommands.
  ///
  /// In en, this message translates to:
  /// **'Slash commands'**
  String get chatPaneCommands;

  /// No description provided for @chatPaneSearch.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get chatPaneSearch;

  /// No description provided for @chatPaneNoResults.
  ///
  /// In en, this message translates to:
  /// **'No matches'**
  String get chatPaneNoResults;

  /// No description provided for @chatPaneAllow.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get chatPaneAllow;

  /// No description provided for @chatPaneReject.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get chatPaneReject;

  /// No description provided for @chatPaneCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get chatPaneCancel;

  /// No description provided for @chatPaneStartingRpc.
  ///
  /// In en, this message translates to:
  /// **'Connecting to the agent…'**
  String get chatPaneStartingRpc;

  /// No description provided for @chatPaneRpcFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not connect to the agent. Check the installation on this computer or in WSL, then reopen the pane.'**
  String get chatPaneRpcFailed;

  /// No description provided for @chatPaneApproveCommand.
  ///
  /// In en, this message translates to:
  /// **'Allow this command once?'**
  String get chatPaneApproveCommand;

  /// No description provided for @chatPaneApproveChanges.
  ///
  /// In en, this message translates to:
  /// **'Allow these file changes once?'**
  String get chatPaneApproveChanges;

  /// No description provided for @chatPaneSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the request. Check the connection and try again.'**
  String get chatPaneSendFailed;

  /// No description provided for @chatModeToChat.
  ///
  /// In en, this message translates to:
  /// **'Show conversation'**
  String get chatModeToChat;

  /// No description provided for @chatModeToTerminal.
  ///
  /// In en, this message translates to:
  /// **'Show the terminal'**
  String get chatModeToTerminal;

  /// No description provided for @chatWorkflowProgress.
  ///
  /// In en, this message translates to:
  /// **'Run progress'**
  String get chatWorkflowProgress;

  /// No description provided for @chatWorkflowTool.
  ///
  /// In en, this message translates to:
  /// **'Tool'**
  String get chatWorkflowTool;

  /// No description provided for @chatWorkflowStoppedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} stopped'**
  String chatWorkflowStoppedCount(int count);

  /// No description provided for @chatWorkflowSubagents.
  ///
  /// In en, this message translates to:
  /// **'Subagents'**
  String get chatWorkflowSubagents;

  /// No description provided for @chatWorkflowSubagent.
  ///
  /// In en, this message translates to:
  /// **'Subagent'**
  String get chatWorkflowSubagent;

  /// No description provided for @chatWorkflowRunningCount.
  ///
  /// In en, this message translates to:
  /// **'{count} running'**
  String chatWorkflowRunningCount(int count);

  /// No description provided for @chatWorkflowCompletedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} done'**
  String chatWorkflowCompletedCount(int count);

  /// No description provided for @chatWorkflowFailedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} failed'**
  String chatWorkflowFailedCount(int count);

  /// No description provided for @chatWorkflowStarting.
  ///
  /// In en, this message translates to:
  /// **'Starting'**
  String get chatWorkflowStarting;

  /// No description provided for @chatWorkflowRunning.
  ///
  /// In en, this message translates to:
  /// **'Working'**
  String get chatWorkflowRunning;

  /// No description provided for @chatWorkflowCompleted.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get chatWorkflowCompleted;

  /// No description provided for @chatWorkflowFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get chatWorkflowFailed;

  /// No description provided for @chatWorkflowStopped.
  ///
  /// In en, this message translates to:
  /// **'Stopped'**
  String get chatWorkflowStopped;

  /// No description provided for @chatWorkflowLastTool.
  ///
  /// In en, this message translates to:
  /// **'Last: {tool}'**
  String chatWorkflowLastTool(String tool);

  /// No description provided for @chatWorkflowToolUses.
  ///
  /// In en, this message translates to:
  /// **'{count} tool calls'**
  String chatWorkflowToolUses(int count);

  /// No description provided for @chatWorkflowTokens.
  ///
  /// In en, this message translates to:
  /// **'{count} tokens'**
  String chatWorkflowTokens(int count);

  /// No description provided for @chatWorkflowSeconds.
  ///
  /// In en, this message translates to:
  /// **'{count}s'**
  String chatWorkflowSeconds(int count);

  /// No description provided for @chatWorkflowNoDetail.
  ///
  /// In en, this message translates to:
  /// **'No details yet'**
  String get chatWorkflowNoDetail;

  /// No description provided for @chatImageThumbnailOpen.
  ///
  /// In en, this message translates to:
  /// **'Open image'**
  String get chatImageThumbnailOpen;

  /// No description provided for @chatImageGalleryMore.
  ///
  /// In en, this message translates to:
  /// **'More images'**
  String get chatImageGalleryMore;

  /// No description provided for @chatImageViewerClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get chatImageViewerClose;

  /// No description provided for @chatImageViewerLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading image…'**
  String get chatImageViewerLoading;

  /// No description provided for @chatImageViewerFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not display this image.'**
  String get chatImageViewerFailed;

  /// No description provided for @chatImageViewerRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get chatImageViewerRetry;

  /// No description provided for @chatImageViewerZoomHint.
  ///
  /// In en, this message translates to:
  /// **'Scroll or pinch to zoom, drag to pan'**
  String get chatImageViewerZoomHint;

  /// No description provided for @chatTurnChangesChecking.
  ///
  /// In en, this message translates to:
  /// **'Checking changes…'**
  String get chatTurnChangesChecking;

  /// No description provided for @chatTurnChangesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No file changes'**
  String get chatTurnChangesEmpty;

  /// No description provided for @chatTurnChangesFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check changes'**
  String get chatTurnChangesFailed;

  /// No description provided for @chatTurnChangesHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get chatTurnChangesHide;

  /// No description provided for @chatTurnChangesMore.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String chatTurnChangesMore(int count);

  /// No description provided for @chatTurnChangesOpen.
  ///
  /// In en, this message translates to:
  /// **'Source Control'**
  String get chatTurnChangesOpen;

  /// No description provided for @chatTurnChangesPartial.
  ///
  /// In en, this message translates to:
  /// **'Partially staged'**
  String get chatTurnChangesPartial;

  /// No description provided for @chatTurnChangesRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get chatTurnChangesRefresh;

  /// No description provided for @chatTurnChangesRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get chatTurnChangesRetry;

  /// No description provided for @chatTurnChangesShow.
  ///
  /// In en, this message translates to:
  /// **'Show'**
  String get chatTurnChangesShow;

  /// No description provided for @chatTurnChangesSlow.
  ///
  /// In en, this message translates to:
  /// **'Still checking…'**
  String get chatTurnChangesSlow;

  /// No description provided for @chatTurnChangesStaged.
  ///
  /// In en, this message translates to:
  /// **'Staged'**
  String get chatTurnChangesStaged;

  /// No description provided for @chatTurnChangesStagedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} staged'**
  String chatTurnChangesStagedCount(int count);

  /// No description provided for @chatTurnChangesSubmodule.
  ///
  /// In en, this message translates to:
  /// **'Submodule'**
  String get chatTurnChangesSubmodule;

  /// No description provided for @chatTurnChangesSubmoduleCount.
  ///
  /// In en, this message translates to:
  /// **'{count} submodules'**
  String chatTurnChangesSubmoduleCount(int count);

  /// No description provided for @chatTurnChangesTurnCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changed in this turn'**
  String chatTurnChangesTurnCount(int count);

  /// No description provided for @chatTurnChangesUnstaged.
  ///
  /// In en, this message translates to:
  /// **'Unstaged'**
  String get chatTurnChangesUnstaged;

  /// No description provided for @chatTurnChangesUnstagedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} unstaged'**
  String chatTurnChangesUnstagedCount(int count);

  /// No description provided for @chatTurnChangesUntracked.
  ///
  /// In en, this message translates to:
  /// **'Untracked'**
  String get chatTurnChangesUntracked;

  /// No description provided for @chatTurnChangesUntrackedCount.
  ///
  /// In en, this message translates to:
  /// **'{count} untracked'**
  String chatTurnChangesUntrackedCount(int count);

  /// No description provided for @chatTurnChangesWorktreeCount.
  ///
  /// In en, this message translates to:
  /// **'{count} changed in the work tree'**
  String chatTurnChangesWorktreeCount(int count);

  /// No description provided for @chatTurnChangesWorktreeHint.
  ///
  /// In en, this message translates to:
  /// **'Only the work tree is compared here, so other tasks may have changed these files too.'**
  String get chatTurnChangesWorktreeHint;

  /// No description provided for @chatPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Pending requests'**
  String get chatPendingTitle;

  /// No description provided for @chatWorktreeChanges.
  ///
  /// In en, this message translates to:
  /// **'Review work tree changes'**
  String get chatWorktreeChanges;

  /// No description provided for @chatPiSteer.
  ///
  /// In en, this message translates to:
  /// **'Steer now'**
  String get chatPiSteer;

  /// No description provided for @chatPiSteerHint.
  ///
  /// In en, this message translates to:
  /// **'Send the draft into the running turn'**
  String get chatPiSteerHint;

  /// No description provided for @chatPiFollowUp.
  ///
  /// In en, this message translates to:
  /// **'Follow up'**
  String get chatPiFollowUp;

  /// No description provided for @chatPiFollowUpHint.
  ///
  /// In en, this message translates to:
  /// **'Queue the draft for the next turn'**
  String get chatPiFollowUpHint;

  /// No description provided for @chatPiPendingSteers.
  ///
  /// In en, this message translates to:
  /// **'pending steers'**
  String get chatPiPendingSteers;

  /// No description provided for @chatPiPendingFollowUps.
  ///
  /// In en, this message translates to:
  /// **'follow-ups queued'**
  String get chatPiPendingFollowUps;

  /// No description provided for @chatPiPhaseStarting.
  ///
  /// In en, this message translates to:
  /// **'Pi accepted the message. Waiting for it to start…'**
  String get chatPiPhaseStarting;

  /// No description provided for @chatPiPhaseUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Pi accepted the message, but no run was detected. Check the conversation before resending.'**
  String get chatPiPhaseUnconfirmed;

  /// No description provided for @chatPiNumberedOption.
  ///
  /// In en, this message translates to:
  /// **'{key} · {option}'**
  String chatPiNumberedOption(String key, String option);

  /// No description provided for @chatPiPhaseRetry.
  ///
  /// In en, this message translates to:
  /// **'Retrying'**
  String get chatPiPhaseRetry;

  /// No description provided for @chatPiPhaseCompacting.
  ///
  /// In en, this message translates to:
  /// **'Compacting context'**
  String get chatPiPhaseCompacting;

  /// No description provided for @agentActivityInbox.
  ///
  /// In en, this message translates to:
  /// **'Activity'**
  String get agentActivityInbox;

  /// No description provided for @inboxAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get inboxAll;

  /// No description provided for @inboxWorkspaces.
  ///
  /// In en, this message translates to:
  /// **'Workspaces'**
  String get inboxWorkspaces;

  /// No description provided for @inboxSessions.
  ///
  /// In en, this message translates to:
  /// **'Sessions'**
  String get inboxSessions;

  /// No description provided for @inboxNoSessions.
  ///
  /// In en, this message translates to:
  /// **'No live sessions'**
  String get inboxNoSessions;

  /// No description provided for @inboxNotifications.
  ///
  /// In en, this message translates to:
  /// **'Notifications'**
  String get inboxNotifications;

  /// No description provided for @inboxNeedsYou.
  ///
  /// In en, this message translates to:
  /// **'Needs you'**
  String get inboxNeedsYou;

  /// No description provided for @inboxUnread.
  ///
  /// In en, this message translates to:
  /// **'Unread'**
  String get inboxUnread;

  /// No description provided for @inboxRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get inboxRunning;

  /// No description provided for @inboxInterrupted.
  ///
  /// In en, this message translates to:
  /// **'Interrupted'**
  String get inboxInterrupted;

  /// No description provided for @inboxSearch.
  ///
  /// In en, this message translates to:
  /// **'Search sessions or workspaces'**
  String get inboxSearch;

  /// No description provided for @inboxClearRead.
  ///
  /// In en, this message translates to:
  /// **'Clear read'**
  String get inboxClearRead;

  /// No description provided for @inboxMarkUnread.
  ///
  /// In en, this message translates to:
  /// **'Mark unread'**
  String get inboxMarkUnread;

  /// No description provided for @inboxMarkRead.
  ///
  /// In en, this message translates to:
  /// **'Mark read'**
  String get inboxMarkRead;

  /// No description provided for @inboxNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching sessions'**
  String get inboxNoMatches;

  /// No description provided for @inboxEmpty.
  ///
  /// In en, this message translates to:
  /// **'No recent session activity'**
  String get inboxEmpty;

  /// No description provided for @inboxExpand.
  ///
  /// In en, this message translates to:
  /// **'Show sessions'**
  String get inboxExpand;

  /// No description provided for @inboxCollapse.
  ///
  /// In en, this message translates to:
  /// **'Hide sessions'**
  String get inboxCollapse;

  /// No description provided for @agentActivityRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get agentActivityRunning;

  /// No description provided for @agentActivityCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentActivityCompleted;

  /// No description provided for @agentActivityFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get agentActivityFailed;

  /// No description provided for @agentActivityCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get agentActivityCancelled;

  /// No description provided for @agentActivityUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unconfirmed'**
  String get agentActivityUnconfirmed;

  /// No description provided for @agentActivityMore.
  ///
  /// In en, this message translates to:
  /// **'+{count} more'**
  String agentActivityMore(int count);

  /// No description provided for @chatImageAnnotate.
  ///
  /// In en, this message translates to:
  /// **'Annotate'**
  String get chatImageAnnotate;

  /// No description provided for @chatAnnotationTitle.
  ///
  /// In en, this message translates to:
  /// **'Annotate screenshot'**
  String get chatAnnotationTitle;

  /// No description provided for @chatAnnotationClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get chatAnnotationClose;

  /// No description provided for @chatAnnotationUndo.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get chatAnnotationUndo;

  /// No description provided for @chatAnnotationConfirm.
  ///
  /// In en, this message translates to:
  /// **'Add to message'**
  String get chatAnnotationConfirm;

  /// No description provided for @chatAnnotationDrawHint.
  ///
  /// In en, this message translates to:
  /// **'Drag on the image to draw a box'**
  String get chatAnnotationDrawHint;

  /// No description provided for @chatAnnotationNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Box {number}'**
  String chatAnnotationNoteLabel(int number);

  /// No description provided for @chatAnnotationNoteHint.
  ///
  /// In en, this message translates to:
  /// **'Note for this box'**
  String get chatAnnotationNoteHint;

  /// No description provided for @chatAnnotationDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete box'**
  String get chatAnnotationDelete;

  /// No description provided for @chatAnnotationFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the annotated image.'**
  String get chatAnnotationFailed;

  /// No description provided for @chatAnnotationFull.
  ///
  /// In en, this message translates to:
  /// **'Could not add the image to the draft.'**
  String get chatAnnotationFull;

  /// No description provided for @chatAnnotationLimit.
  ///
  /// In en, this message translates to:
  /// **'Too many boxes on this image.'**
  String get chatAnnotationLimit;

  /// No description provided for @chatComposerAssistTemplatesToggle.
  ///
  /// In en, this message translates to:
  /// **'Prompt templates'**
  String get chatComposerAssistTemplatesToggle;

  /// No description provided for @chatComposerAssistTemplateNew.
  ///
  /// In en, this message translates to:
  /// **'New template'**
  String get chatComposerAssistTemplateNew;

  /// No description provided for @chatComposerAssistClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get chatComposerAssistClose;

  /// No description provided for @chatComposerAssistTemplatesEmpty.
  ///
  /// In en, this message translates to:
  /// **'No prompt templates yet'**
  String get chatComposerAssistTemplatesEmpty;

  /// No description provided for @chatComposerAssistTemplateInsert.
  ///
  /// In en, this message translates to:
  /// **'Insert into draft'**
  String get chatComposerAssistTemplateInsert;

  /// No description provided for @chatComposerAssistTemplateDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete template'**
  String get chatComposerAssistTemplateDelete;

  /// No description provided for @chatComposerAssistTemplateScopeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'Workspace'**
  String get chatComposerAssistTemplateScopeWorkspace;

  /// No description provided for @chatComposerAssistTemplateScopeGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get chatComposerAssistTemplateScopeGlobal;

  /// No description provided for @chatComposerAssistTemplateIncomplete.
  ///
  /// In en, this message translates to:
  /// **'Title and text are both required'**
  String get chatComposerAssistTemplateIncomplete;

  /// No description provided for @chatComposerAssistTemplateTitle.
  ///
  /// In en, this message translates to:
  /// **'Template title'**
  String get chatComposerAssistTemplateTitle;

  /// No description provided for @chatComposerAssistTemplateBody.
  ///
  /// In en, this message translates to:
  /// **'Template text'**
  String get chatComposerAssistTemplateBody;

  /// No description provided for @chatComposerAssistTemplateCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get chatComposerAssistTemplateCancel;

  /// No description provided for @chatComposerAssistTemplateSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get chatComposerAssistTemplateSave;

  /// No description provided for @chatPiFork.
  ///
  /// In en, this message translates to:
  /// **'Branch into a new chat'**
  String get chatPiFork;

  /// No description provided for @chatPiQueueDraft.
  ///
  /// In en, this message translates to:
  /// **'Add to editable queue'**
  String get chatPiQueueDraft;

  /// No description provided for @chatPiStopCurrent.
  ///
  /// In en, this message translates to:
  /// **'Stop this turn and keep the Pi queue'**
  String get chatPiStopCurrent;

  /// No description provided for @chatPiStopRecover.
  ///
  /// In en, this message translates to:
  /// **'Stop and move Pi\'s queued text to paused drafts'**
  String get chatPiStopRecover;

  /// No description provided for @agentGraphTitle.
  ///
  /// In en, this message translates to:
  /// **'Task dependencies'**
  String get agentGraphTitle;

  /// No description provided for @agentGraphTaskTitle.
  ///
  /// In en, this message translates to:
  /// **'Task title'**
  String get agentGraphTaskTitle;

  /// No description provided for @agentGraphTaskPrompt.
  ///
  /// In en, this message translates to:
  /// **'Task prompt'**
  String get agentGraphTaskPrompt;

  /// No description provided for @agentGraphDependsOn.
  ///
  /// In en, this message translates to:
  /// **'Depends on'**
  String get agentGraphDependsOn;

  /// No description provided for @agentGraphWorker.
  ///
  /// In en, this message translates to:
  /// **'Worker pane'**
  String get agentGraphWorker;

  /// No description provided for @agentGraphAdd.
  ///
  /// In en, this message translates to:
  /// **'Add task'**
  String get agentGraphAdd;

  /// No description provided for @agentGraphConcurrency.
  ///
  /// In en, this message translates to:
  /// **'Max parallel tasks'**
  String get agentGraphConcurrency;

  /// No description provided for @agentGraphStart.
  ///
  /// In en, this message translates to:
  /// **'Run graph'**
  String get agentGraphStart;

  /// No description provided for @agentGraphPause.
  ///
  /// In en, this message translates to:
  /// **'Stop scheduling'**
  String get agentGraphPause;

  /// No description provided for @agentGraphRelease.
  ///
  /// In en, this message translates to:
  /// **'Release listeners'**
  String get agentGraphRelease;

  /// No description provided for @agentGraphBlocked.
  ///
  /// In en, this message translates to:
  /// **'Waiting for dependencies'**
  String get agentGraphBlocked;

  /// No description provided for @agentGraphReady.
  ///
  /// In en, this message translates to:
  /// **'Ready'**
  String get agentGraphReady;

  /// No description provided for @agentGraphRunning.
  ///
  /// In en, this message translates to:
  /// **'Running'**
  String get agentGraphRunning;

  /// No description provided for @agentGraphCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get agentGraphCompleted;

  /// No description provided for @agentGraphFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get agentGraphFailed;

  /// No description provided for @agentGraphCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get agentGraphCancelled;

  /// No description provided for @agentGraphUnconfirmed.
  ///
  /// In en, this message translates to:
  /// **'Unconfirmed'**
  String get agentGraphUnconfirmed;

  /// No description provided for @agentGraphRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get agentGraphRetry;

  /// No description provided for @agentGraphCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get agentGraphCancel;

  /// No description provided for @agentGraphRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get agentGraphRemove;

  /// No description provided for @agentGraphEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tasks yet'**
  String get agentGraphEmpty;

  /// No description provided for @agentGraphInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the title, prompt and dependencies'**
  String get agentGraphInvalid;

  /// No description provided for @agentGraphAttempt.
  ///
  /// In en, this message translates to:
  /// **'Attempt {number}'**
  String agentGraphAttempt(int number);

  /// No description provided for @agentPrecheckSkip.
  ///
  /// In en, this message translates to:
  /// **'Skip when nothing changed'**
  String get agentPrecheckSkip;

  /// No description provided for @agentPrecheckPause.
  ///
  /// In en, this message translates to:
  /// **'Pause after a failure'**
  String get agentPrecheckPause;

  /// No description provided for @mobileGraphTab.
  ///
  /// In en, this message translates to:
  /// **'Task graph'**
  String get mobileGraphTab;

  /// No description provided for @mobileGraphUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This desktop version has no task graph. Update KiteTerm on the desktop.'**
  String get mobileGraphUnsupported;

  /// No description provided for @mobileGraphSummary.
  ///
  /// In en, this message translates to:
  /// **'{running} running · {total} tasks'**
  String mobileGraphSummary(int running, int total);

  /// No description provided for @mobileGraphPaused.
  ///
  /// In en, this message translates to:
  /// **'Scheduling paused'**
  String get mobileGraphPaused;

  /// No description provided for @mobileGraphActive.
  ///
  /// In en, this message translates to:
  /// **'Scheduling active'**
  String get mobileGraphActive;

  /// No description provided for @mobileGraphCreate.
  ///
  /// In en, this message translates to:
  /// **'New task'**
  String get mobileGraphCreate;

  /// No description provided for @mobileGraphTasks.
  ///
  /// In en, this message translates to:
  /// **'Tasks'**
  String get mobileGraphTasks;

  /// No description provided for @agentFailedNotificationTitle.
  ///
  /// In en, this message translates to:
  /// **'Agent failed'**
  String get agentFailedNotificationTitle;

  /// No description provided for @agentFailedNotificationBody.
  ///
  /// In en, this message translates to:
  /// **'The agent\'s turn failed. Open the session for details.'**
  String get agentFailedNotificationBody;

  /// No description provided for @chatOutboxTitle.
  ///
  /// In en, this message translates to:
  /// **'Queued messages'**
  String get chatOutboxTitle;

  /// No description provided for @chatOutboxPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get chatOutboxPaused;

  /// No description provided for @chatOutboxPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get chatOutboxPause;

  /// No description provided for @chatOutboxResume.
  ///
  /// In en, this message translates to:
  /// **'Resume'**
  String get chatOutboxResume;

  /// No description provided for @chatOutboxSendAll.
  ///
  /// In en, this message translates to:
  /// **'Merge & send'**
  String get chatOutboxSendAll;

  /// No description provided for @chatOutboxItemLabel.
  ///
  /// In en, this message translates to:
  /// **'Queued message {index}'**
  String chatOutboxItemLabel(int index);

  /// No description provided for @chatOutboxSteerHint.
  ///
  /// In en, this message translates to:
  /// **'Send this queued message now'**
  String get chatOutboxSteerHint;

  /// No description provided for @chatOutboxEditHint.
  ///
  /// In en, this message translates to:
  /// **'Edit queued message'**
  String get chatOutboxEditHint;

  /// No description provided for @chatOutboxMoveUpHint.
  ///
  /// In en, this message translates to:
  /// **'Move up'**
  String get chatOutboxMoveUpHint;

  /// No description provided for @chatOutboxMoveDownHint.
  ///
  /// In en, this message translates to:
  /// **'Move down'**
  String get chatOutboxMoveDownHint;

  /// No description provided for @chatOutboxRemoveHint.
  ///
  /// In en, this message translates to:
  /// **'Remove from queue'**
  String get chatOutboxRemoveHint;

  /// No description provided for @chatOutboxSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get chatOutboxSave;

  /// No description provided for @chatOutboxCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get chatOutboxCancel;

  /// No description provided for @chatReviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Diff annotations'**
  String get chatReviewTitle;

  /// No description provided for @chatReviewSideLeft.
  ///
  /// In en, this message translates to:
  /// **'Left'**
  String get chatReviewSideLeft;

  /// No description provided for @chatReviewSideRight.
  ///
  /// In en, this message translates to:
  /// **'Right'**
  String get chatReviewSideRight;

  /// No description provided for @chatReviewSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Tap a line, tap another to select a range'**
  String get chatReviewSelectHint;

  /// No description provided for @chatReviewCommentHint.
  ///
  /// In en, this message translates to:
  /// **'What should the agent change?'**
  String get chatReviewCommentHint;

  /// No description provided for @chatReviewAddNote.
  ///
  /// In en, this message translates to:
  /// **'Add note'**
  String get chatReviewAddNote;

  /// No description provided for @chatReviewDraftLabel.
  ///
  /// In en, this message translates to:
  /// **'Editable draft sent to the agent'**
  String get chatReviewDraftLabel;

  /// No description provided for @chatReviewSendToChat.
  ///
  /// In en, this message translates to:
  /// **'Send to chat'**
  String get chatReviewSendToChat;

  /// No description provided for @chatReviewNoTarget.
  ///
  /// In en, this message translates to:
  /// **'No chat pane available'**
  String get chatReviewNoTarget;

  /// No description provided for @chatReviewSent.
  ///
  /// In en, this message translates to:
  /// **'Draft placed in the chat composer'**
  String get chatReviewSent;

  /// No description provided for @chatReviewSendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not deliver draft'**
  String get chatReviewSendFailed;

  /// No description provided for @chatReviewStaleChanged.
  ///
  /// In en, this message translates to:
  /// **'Anchor lines changed since annotating; note rejected'**
  String get chatReviewStaleChanged;

  /// No description provided for @chatReviewStaleRemoved.
  ///
  /// In en, this message translates to:
  /// **'Anchor lines are gone from the diff; note rejected'**
  String get chatReviewStaleRemoved;

  /// No description provided for @chatSelectionAdd.
  ///
  /// In en, this message translates to:
  /// **'Add selection to chat draft'**
  String get chatSelectionAdd;

  /// No description provided for @chatSelectionEmpty.
  ///
  /// In en, this message translates to:
  /// **'Selection is empty'**
  String get chatSelectionEmpty;

  /// No description provided for @chatSelectionNoTarget.
  ///
  /// In en, this message translates to:
  /// **'No chat draft available in this workspace'**
  String get chatSelectionNoTarget;

  /// No description provided for @chatSelectionInserted.
  ///
  /// In en, this message translates to:
  /// **'Selection added to chat draft'**
  String get chatSelectionInserted;

  /// No description provided for @chatPiSleepOn.
  ///
  /// In en, this message translates to:
  /// **'Sleep this Pi session after 30 minutes in the background'**
  String get chatPiSleepOn;

  /// No description provided for @chatPiSleepOff.
  ///
  /// In en, this message translates to:
  /// **'Keep this Pi session awake'**
  String get chatPiSleepOff;

  /// No description provided for @agentGraphIncludeSummaries.
  ///
  /// In en, this message translates to:
  /// **'Pass dependency summaries'**
  String get agentGraphIncludeSummaries;

  /// No description provided for @agentGraphRequireApproval.
  ///
  /// In en, this message translates to:
  /// **'Approve before dispatch'**
  String get agentGraphRequireApproval;

  /// No description provided for @agentGraphSummariesTag.
  ///
  /// In en, this message translates to:
  /// **'Summaries'**
  String get agentGraphSummariesTag;

  /// No description provided for @agentGraphApprovalTag.
  ///
  /// In en, this message translates to:
  /// **'Needs approval'**
  String get agentGraphApprovalTag;

  /// No description provided for @agentGraphAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Awaiting approval'**
  String get agentGraphAwaitingApproval;

  /// No description provided for @agentGraphApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get agentGraphApprove;

  /// No description provided for @agentGraphPersist.
  ///
  /// In en, this message translates to:
  /// **'Persist this graph locally'**
  String get agentGraphPersist;

  /// No description provided for @agentGraphPersistNotice.
  ///
  /// In en, this message translates to:
  /// **'Prompts and required result summaries are saved in plain text on this machine.'**
  String get agentGraphPersistNotice;

  /// No description provided for @agentGraphPersistUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Local persistence is unavailable.'**
  String get agentGraphPersistUnavailable;

  /// No description provided for @agentGraphSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the graph locally.'**
  String get agentGraphSaveFailed;

  /// No description provided for @agentGraphRestored.
  ///
  /// In en, this message translates to:
  /// **'Graph restored and paused. Assign panes before running. Check interrupted tasks and retry them manually.'**
  String get agentGraphRestored;

  /// No description provided for @agentScheduleGitGuard.
  ///
  /// In en, this message translates to:
  /// **'Only send when Git HEAD changes'**
  String get agentScheduleGitGuard;

  /// No description provided for @agentScheduleGitGuardHint.
  ///
  /// In en, this message translates to:
  /// **'Local repositories only. The first check records HEAD and skips the run. Later checks dispatch only when HEAD changes. Success updates the saved commit. Git errors skip the run.'**
  String get agentScheduleGitGuardHint;

  /// No description provided for @mobileGraphIncludeSummaries.
  ///
  /// In en, this message translates to:
  /// **'Include excerpts from dependency replies in this task'**
  String get mobileGraphIncludeSummaries;

  /// No description provided for @mobileGraphRequireApproval.
  ///
  /// In en, this message translates to:
  /// **'Require approval before dispatch'**
  String get mobileGraphRequireApproval;

  /// No description provided for @mobileGraphSharesSummary.
  ///
  /// In en, this message translates to:
  /// **'Includes dependency replies'**
  String get mobileGraphSharesSummary;

  /// No description provided for @mobileGraphNeedsApproval.
  ///
  /// In en, this message translates to:
  /// **'Approval required'**
  String get mobileGraphNeedsApproval;

  /// No description provided for @mobileGraphAwaitingApproval.
  ///
  /// In en, this message translates to:
  /// **'Waiting for approval'**
  String get mobileGraphAwaitingApproval;

  /// No description provided for @mobileGraphApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get mobileGraphApprove;

  /// No description provided for @mobileGraphNeedsWorker.
  ///
  /// In en, this message translates to:
  /// **'Assign a pane'**
  String get mobileGraphNeedsWorker;

  /// No description provided for @mobileGraphRestored.
  ///
  /// In en, this message translates to:
  /// **'Restored from this computer. Scheduling is paused — assign a pane to each task and retry any unconfirmed task.'**
  String get mobileGraphRestored;

  /// No description provided for @mobileGraphPersistentOn.
  ///
  /// In en, this message translates to:
  /// **'Saved on this computer: prompts and needed result summaries are stored as plain text.'**
  String get mobileGraphPersistentOn;

  /// No description provided for @mobileGraphPersistentOff.
  ///
  /// In en, this message translates to:
  /// **'Not saved on this computer.'**
  String get mobileGraphPersistentOff;

  /// No description provided for @mobileGraphPersistenceUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This desktop version cannot save task graphs.'**
  String get mobileGraphPersistenceUnavailable;

  /// No description provided for @mobileGraphSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the task graph.'**
  String get mobileGraphSaveFailed;

  /// No description provided for @agentWorkspaceTitle.
  ///
  /// In en, this message translates to:
  /// **'Isolated worktree'**
  String get agentWorkspaceTitle;

  /// No description provided for @agentWorkspaceCreate.
  ///
  /// In en, this message translates to:
  /// **'Create worktree and Pi pane'**
  String get agentWorkspaceCreate;

  /// No description provided for @agentWorkspaceCreateHint.
  ///
  /// In en, this message translates to:
  /// **'Creates a new worktree from the committed HEAD only, keeps the original pane open, and keeps the new worktree until you remove it.'**
  String get agentWorkspaceCreateHint;

  /// No description provided for @agentWorkspaceBusy.
  ///
  /// In en, this message translates to:
  /// **'Working…'**
  String get agentWorkspaceBusy;

  /// No description provided for @agentWorkspaceRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get agentWorkspaceRetry;

  /// No description provided for @agentWorkspaceRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh preflight'**
  String get agentWorkspaceRefresh;

  /// No description provided for @agentWorkspaceFailed.
  ///
  /// In en, this message translates to:
  /// **'Worktree operation failed.'**
  String get agentWorkspaceFailed;

  /// No description provided for @agentWorkspaceBranch.
  ///
  /// In en, this message translates to:
  /// **'Branch'**
  String get agentWorkspaceBranch;

  /// No description provided for @agentWorkspacePath.
  ///
  /// In en, this message translates to:
  /// **'Path'**
  String get agentWorkspacePath;

  /// No description provided for @agentWorkspaceTargetBranch.
  ///
  /// In en, this message translates to:
  /// **'Target branch'**
  String get agentWorkspaceTargetBranch;

  /// No description provided for @agentWorkspaceTarget.
  ///
  /// In en, this message translates to:
  /// **'Target'**
  String get agentWorkspaceTarget;

  /// No description provided for @agentWorkspaceSource.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get agentWorkspaceSource;

  /// No description provided for @agentWorkspaceCommitted.
  ///
  /// In en, this message translates to:
  /// **'Committed files'**
  String get agentWorkspaceCommitted;

  /// No description provided for @agentWorkspacePending.
  ///
  /// In en, this message translates to:
  /// **'Uncommitted files'**
  String get agentWorkspacePending;

  /// No description provided for @agentWorkspaceConflicts.
  ///
  /// In en, this message translates to:
  /// **'Conflicts'**
  String get agentWorkspaceConflicts;

  /// No description provided for @agentWorkspaceTruncated.
  ///
  /// In en, this message translates to:
  /// **'File list truncated.'**
  String get agentWorkspaceTruncated;

  /// No description provided for @agentWorkspaceDirtyReminder.
  ///
  /// In en, this message translates to:
  /// **'Uncommitted changes remain. Commit or discard them before fast-forward.'**
  String get agentWorkspaceDirtyReminder;

  /// No description provided for @agentWorkspaceMerge.
  ///
  /// In en, this message translates to:
  /// **'Fast-forward target branch'**
  String get agentWorkspaceMerge;

  /// No description provided for @agentWorkspaceMergeConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm fast-forward'**
  String get agentWorkspaceMergeConfirmTitle;

  /// No description provided for @agentWorkspaceMergeConfirm.
  ///
  /// In en, this message translates to:
  /// **'Fast-forward'**
  String get agentWorkspaceMergeConfirm;

  /// No description provided for @agentWorkspaceCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get agentWorkspaceCancel;

  /// No description provided for @agentWorkspaceMergeBlocked.
  ///
  /// In en, this message translates to:
  /// **'Fast-forward is only available when the graph is paused, the task is completed, both trees are clean and the merge is a fast-forward. Otherwise only preflight is allowed.'**
  String get agentWorkspaceMergeBlocked;

  /// No description provided for @mobileWorkspacePreview.
  ///
  /// In en, this message translates to:
  /// **'Worktree snapshot cached on this computer (read-only)'**
  String get mobileWorkspacePreview;

  /// No description provided for @mobileWorkspaceBusy.
  ///
  /// In en, this message translates to:
  /// **'Refreshing the snapshot on this computer…'**
  String get mobileWorkspaceBusy;

  /// No description provided for @mobileWorkspaceError.
  ///
  /// In en, this message translates to:
  /// **'Could not read the worktree on this computer'**
  String get mobileWorkspaceError;

  /// No description provided for @mobileWorkspaceBranch.
  ///
  /// In en, this message translates to:
  /// **'Branch {branch} → {target}'**
  String mobileWorkspaceBranch(String branch, String target);

  /// No description provided for @mobileWorkspaceBranchOnly.
  ///
  /// In en, this message translates to:
  /// **'Branch {branch}'**
  String mobileWorkspaceBranchOnly(String branch);

  /// No description provided for @mobileWorkspaceMergeUnchanged.
  ///
  /// In en, this message translates to:
  /// **'Nothing to merge'**
  String get mobileWorkspaceMergeUnchanged;

  /// No description provided for @mobileWorkspaceMergeFastForward.
  ///
  /// In en, this message translates to:
  /// **'Can fast-forward'**
  String get mobileWorkspaceMergeFastForward;

  /// No description provided for @mobileWorkspaceMergeClean.
  ///
  /// In en, this message translates to:
  /// **'Merges without conflicts'**
  String get mobileWorkspaceMergeClean;

  /// No description provided for @mobileWorkspaceMergeConflict.
  ///
  /// In en, this message translates to:
  /// **'Merge conflicts'**
  String get mobileWorkspaceMergeConflict;

  /// No description provided for @mobileWorkspaceMergeUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Merge state unavailable'**
  String get mobileWorkspaceMergeUnavailable;

  /// No description provided for @mobileWorkspaceCommitted.
  ///
  /// In en, this message translates to:
  /// **'Committed: {count}'**
  String mobileWorkspaceCommitted(int count);

  /// No description provided for @mobileWorkspacePending.
  ///
  /// In en, this message translates to:
  /// **'Pending: {count}'**
  String mobileWorkspacePending(int count);

  /// No description provided for @mobileWorkspaceConflicts.
  ///
  /// In en, this message translates to:
  /// **'Conflicts: {count}'**
  String mobileWorkspaceConflicts(int count);

  /// No description provided for @mobileWorkspaceSourceDirty.
  ///
  /// In en, this message translates to:
  /// **'Source checkout has uncommitted changes'**
  String get mobileWorkspaceSourceDirty;

  /// No description provided for @mobileWorkspaceTruncated.
  ///
  /// In en, this message translates to:
  /// **'The computer truncated the file list'**
  String get mobileWorkspaceTruncated;

  /// No description provided for @chatPiForkHistory.
  ///
  /// In en, this message translates to:
  /// **'Branch from a message'**
  String get chatPiForkHistory;

  /// No description provided for @chatPiForkHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Choose a message to branch from'**
  String get chatPiForkHistoryTitle;

  /// No description provided for @chatPiForkHistoryHint.
  ///
  /// In en, this message translates to:
  /// **'The branch keeps the conversation before the selected message. The message itself is excluded.'**
  String get chatPiForkHistoryHint;

  /// No description provided for @chatPiForkHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No user messages to branch from yet.'**
  String get chatPiForkHistoryEmpty;

  /// No description provided for @chatPiForkHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the message history.'**
  String get chatPiForkHistoryFailed;

  /// No description provided for @chatPiForkHistoryPick.
  ///
  /// In en, this message translates to:
  /// **'Branch here'**
  String get chatPiForkHistoryPick;

  /// No description provided for @chatPiForkHistoryCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get chatPiForkHistoryCancel;

  /// No description provided for @agentGraphTemplates.
  ///
  /// In en, this message translates to:
  /// **'Task templates'**
  String get agentGraphTemplates;

  /// No description provided for @agentGraphTemplateName.
  ///
  /// In en, this message translates to:
  /// **'Template name'**
  String get agentGraphTemplateName;

  /// No description provided for @agentGraphTemplateSave.
  ///
  /// In en, this message translates to:
  /// **'Save as template'**
  String get agentGraphTemplateSave;

  /// No description provided for @agentGraphTemplatePlaintext.
  ///
  /// In en, this message translates to:
  /// **'Template names, task titles and prompts are saved in plain text on this machine.'**
  String get agentGraphTemplatePlaintext;

  /// No description provided for @agentGraphTemplateInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a template name and add at least one task first.'**
  String get agentGraphTemplateInvalid;

  /// No description provided for @agentGraphTemplateSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the template locally.'**
  String get agentGraphTemplateSaveFailed;

  /// No description provided for @agentGraphTemplateEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved templates yet'**
  String get agentGraphTemplateEmpty;

  /// No description provided for @agentGraphTemplateApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to graph'**
  String get agentGraphTemplateApply;

  /// No description provided for @agentGraphTemplateApplied.
  ///
  /// In en, this message translates to:
  /// **'Template tasks added to the graph'**
  String get agentGraphTemplateApplied;

  /// No description provided for @agentGraphTemplateApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the template. Pause the graph and wait for workspace changes to finish.'**
  String get agentGraphTemplateApplyFailed;

  /// No description provided for @agentGraphTemplateDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete template'**
  String get agentGraphTemplateDelete;

  /// No description provided for @terminalCommandsMenuLabel.
  ///
  /// In en, this message translates to:
  /// **'Command library…'**
  String get terminalCommandsMenuLabel;

  /// No description provided for @terminalCommandsTitle.
  ///
  /// In en, this message translates to:
  /// **'Terminal command library'**
  String get terminalCommandsTitle;

  /// No description provided for @terminalCommandsPlainTextHint.
  ///
  /// In en, this message translates to:
  /// **'Saved per workspace as plain text on this device. Never save passwords, tokens, or other credentials.'**
  String get terminalCommandsPlainTextHint;

  /// No description provided for @terminalCommandsPasteHint.
  ///
  /// In en, this message translates to:
  /// **'Choosing a command only types it into the terminal input line — nothing runs until you press Enter.'**
  String get terminalCommandsPasteHint;

  /// No description provided for @terminalCommandsNameLabel.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get terminalCommandsNameLabel;

  /// No description provided for @terminalCommandsNameHint.
  ///
  /// In en, this message translates to:
  /// **'e.g. List changed files'**
  String get terminalCommandsNameHint;

  /// No description provided for @terminalCommandsCommandLabel.
  ///
  /// In en, this message translates to:
  /// **'Command'**
  String get terminalCommandsCommandLabel;

  /// No description provided for @terminalCommandsCommandHint.
  ///
  /// In en, this message translates to:
  /// **'Single line, no line breaks'**
  String get terminalCommandsCommandHint;

  /// No description provided for @terminalCommandsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get terminalCommandsSave;

  /// No description provided for @terminalCommandsSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t save the command'**
  String get terminalCommandsSaveFailed;

  /// No description provided for @terminalCommandsClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get terminalCommandsClose;

  /// No description provided for @terminalCommandsEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get terminalCommandsEdit;

  /// No description provided for @terminalCommandsUse.
  ///
  /// In en, this message translates to:
  /// **'Type into terminal'**
  String get terminalCommandsUse;

  /// No description provided for @terminalCommandsDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get terminalCommandsDelete;

  /// No description provided for @terminalCommandsDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t delete the command'**
  String get terminalCommandsDeleteFailed;

  /// No description provided for @terminalCommandsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved commands in this workspace yet.'**
  String get terminalCommandsEmpty;

  /// No description provided for @terminalCommandsLimitReached.
  ///
  /// In en, this message translates to:
  /// **'This workspace already holds 30 commands — delete one to save another.'**
  String get terminalCommandsLimitReached;

  /// No description provided for @terminalCommandsEditing.
  ///
  /// In en, this message translates to:
  /// **'Editing a saved command'**
  String get terminalCommandsEditing;

  /// No description provided for @terminalCommandsCancelEdit.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get terminalCommandsCancelEdit;

  /// No description provided for @terminalCommandsErrorNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get terminalCommandsErrorNameRequired;

  /// No description provided for @terminalCommandsErrorCommandRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a command'**
  String get terminalCommandsErrorCommandRequired;

  /// No description provided for @terminalCommandsErrorUnsafe.
  ///
  /// In en, this message translates to:
  /// **'Line breaks and control characters aren\'t allowed'**
  String get terminalCommandsErrorUnsafe;

  /// No description provided for @terminalCommandsErrorNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Name must be 60 characters or fewer'**
  String get terminalCommandsErrorNameTooLong;

  /// No description provided for @terminalCommandsErrorCommandTooLong.
  ///
  /// In en, this message translates to:
  /// **'Command must be 2000 characters or fewer'**
  String get terminalCommandsErrorCommandTooLong;

  /// No description provided for @terminalCommandsUnavailable.
  ///
  /// In en, this message translates to:
  /// **'That terminal is no longer available — nothing was typed'**
  String get terminalCommandsUnavailable;

  /// No description provided for @agentGraphTimelineTitle.
  ///
  /// In en, this message translates to:
  /// **'Execution timeline'**
  String get agentGraphTimelineTitle;

  /// No description provided for @agentGraphTimelineLayer.
  ///
  /// In en, this message translates to:
  /// **'Layer {index}'**
  String agentGraphTimelineLayer(Object index);

  /// No description provided for @agentGraphTimelineParallelHint.
  ///
  /// In en, this message translates to:
  /// **'{count} tasks in this layer can run in parallel'**
  String agentGraphTimelineParallelHint(Object count);

  /// No description provided for @agentGraphTimelineUnresolvedLayer.
  ///
  /// In en, this message translates to:
  /// **'Unresolved dependencies'**
  String get agentGraphTimelineUnresolvedLayer;

  /// No description provided for @agentGraphTimelineNoAttempts.
  ///
  /// In en, this message translates to:
  /// **'No attempts yet'**
  String get agentGraphTimelineNoAttempts;

  /// No description provided for @agentGraphTimelineHiddenLayers.
  ///
  /// In en, this message translates to:
  /// **'{count} more layers not shown'**
  String agentGraphTimelineHiddenLayers(Object count);

  /// No description provided for @agentGraphTimelineHiddenTasks.
  ///
  /// In en, this message translates to:
  /// **'{count} more tasks not shown'**
  String agentGraphTimelineHiddenTasks(Object count);

  /// No description provided for @agentGraphTimelineHiddenAttempts.
  ///
  /// In en, this message translates to:
  /// **'{count} earlier attempts not shown'**
  String agentGraphTimelineHiddenAttempts(Object count);

  /// No description provided for @chatSideQuestion.
  ///
  /// In en, this message translates to:
  /// **'Side question'**
  String get chatSideQuestion;

  /// No description provided for @chatSideQuestionHint.
  ///
  /// In en, this message translates to:
  /// **'Ask in a new Pi pane in the same directory while this task continues. If available, up to 1,200 characters of the last completed reply will be included. Both panes can edit the same files.'**
  String get chatSideQuestionHint;

  /// No description provided for @chatSideQuestionFieldLabel.
  ///
  /// In en, this message translates to:
  /// **'Your question'**
  String get chatSideQuestionFieldLabel;

  /// No description provided for @chatSideQuestionFieldHint.
  ///
  /// In en, this message translates to:
  /// **'Enter adds a new line.'**
  String get chatSideQuestionFieldHint;

  /// No description provided for @chatSideQuestionConfirm.
  ///
  /// In en, this message translates to:
  /// **'New & ask'**
  String get chatSideQuestionConfirm;

  /// No description provided for @chatSideQuestionTooLong.
  ///
  /// In en, this message translates to:
  /// **'Keep the question within 8000 characters.'**
  String get chatSideQuestionTooLong;

  /// No description provided for @chatSideQuestionCommandNotAllowed.
  ///
  /// In en, this message translates to:
  /// **'Questions starting with / or ! are treated as commands. Remove the leading / or ! first.'**
  String get chatSideQuestionCommandNotAllowed;

  /// No description provided for @chatSideQuestionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start the side question. Check the new pane and avoid asking twice.'**
  String get chatSideQuestionFailed;

  /// No description provided for @agentGraphAssignmentTitle.
  ///
  /// In en, this message translates to:
  /// **'Assign idle panes'**
  String get agentGraphAssignmentTitle;

  /// No description provided for @agentGraphAssignmentHint.
  ///
  /// In en, this message translates to:
  /// **'Choose ready idle panes, then preview which unbound task goes to each.'**
  String get agentGraphAssignmentHint;

  /// No description provided for @agentGraphAssignmentOnlyAssign.
  ///
  /// In en, this message translates to:
  /// **'This only assigns tasks to panes. Nothing is retried, approved or run.'**
  String get agentGraphAssignmentOnlyAssign;

  /// No description provided for @agentGraphAssignmentSharedDirectory.
  ///
  /// In en, this message translates to:
  /// **'Panes may share the same working directory, so tasks on different panes can edit the same files.'**
  String get agentGraphAssignmentSharedDirectory;

  /// No description provided for @agentGraphAssignmentNoPanes.
  ///
  /// In en, this message translates to:
  /// **'No ready idle panes in this workspace.'**
  String get agentGraphAssignmentNoPanes;

  /// No description provided for @agentGraphAssignmentPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Assignment preview'**
  String get agentGraphAssignmentPreviewTitle;

  /// No description provided for @agentGraphAssignmentPreviewRow.
  ///
  /// In en, this message translates to:
  /// **'{task} → {pane}'**
  String agentGraphAssignmentPreviewRow(Object pane, Object task);

  /// No description provided for @agentGraphAssignmentPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'Select at least one pane to preview assignments.'**
  String get agentGraphAssignmentPreviewEmpty;

  /// No description provided for @agentGraphAssignmentConfirm.
  ///
  /// In en, this message translates to:
  /// **'Assign tasks'**
  String get agentGraphAssignmentConfirm;

  /// No description provided for @agentGraphAssignmentRefresh.
  ///
  /// In en, this message translates to:
  /// **'Regenerate preview'**
  String get agentGraphAssignmentRefresh;

  /// No description provided for @agentGraphAssignmentStale.
  ///
  /// In en, this message translates to:
  /// **'The preview is no longer valid. Regenerate it before assigning.'**
  String get agentGraphAssignmentStale;

  /// No description provided for @agentGraphTemplateScopePrivate.
  ///
  /// In en, this message translates to:
  /// **'This device · private'**
  String get agentGraphTemplateScopePrivate;

  /// No description provided for @agentGraphTemplateScopeWorkspace.
  ///
  /// In en, this message translates to:
  /// **'This workspace · paired'**
  String get agentGraphTemplateScopeWorkspace;

  /// No description provided for @agentGraphTemplateScopePrivateHint.
  ///
  /// In en, this message translates to:
  /// **'These templates stay on this device. Paired devices cannot see them.'**
  String get agentGraphTemplateScopePrivateHint;

  /// No description provided for @agentGraphTemplateScopeSharedHint.
  ///
  /// In en, this message translates to:
  /// **'Paired devices can add, apply and delete templates in this workspace. To share a private template, apply it to a graph and save that graph here.'**
  String get agentGraphTemplateScopeSharedHint;

  /// No description provided for @agentGraphTemplateScopeSharedPlaintext.
  ///
  /// In en, this message translates to:
  /// **'Template names, task titles and prompts are stored in plain text for this workspace, and paired devices can add, apply or delete them.'**
  String get agentGraphTemplateScopeSharedPlaintext;

  /// No description provided for @mobileGraphTemplateTitle.
  ///
  /// In en, this message translates to:
  /// **'Task templates'**
  String get mobileGraphTemplateTitle;

  /// No description provided for @mobileGraphTemplateUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This desktop version cannot manage task templates.'**
  String get mobileGraphTemplateUnavailable;

  /// No description provided for @mobileGraphTemplateLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading templates…'**
  String get mobileGraphTemplateLoading;

  /// No description provided for @mobileGraphTemplateEmpty.
  ///
  /// In en, this message translates to:
  /// **'No saved templates yet.'**
  String get mobileGraphTemplateEmpty;

  /// No description provided for @mobileGraphTemplateLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load templates.'**
  String get mobileGraphTemplateLoadFailed;

  /// No description provided for @mobileGraphTemplateStale.
  ///
  /// In en, this message translates to:
  /// **'The graph or template list changed. Refresh before continuing.'**
  String get mobileGraphTemplateStale;

  /// No description provided for @mobileGraphTemplateRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get mobileGraphTemplateRefresh;

  /// No description provided for @mobileGraphTemplateRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not refresh the task graph.'**
  String get mobileGraphTemplateRefreshFailed;

  /// No description provided for @mobileGraphTemplateNameHint.
  ///
  /// In en, this message translates to:
  /// **'Template name'**
  String get mobileGraphTemplateNameHint;

  /// No description provided for @mobileGraphTemplateSave.
  ///
  /// In en, this message translates to:
  /// **'Save current graph'**
  String get mobileGraphTemplateSave;

  /// No description provided for @mobileGraphTemplateNeedTasks.
  ///
  /// In en, this message translates to:
  /// **'Add a task before saving a template.'**
  String get mobileGraphTemplateNeedTasks;

  /// No description provided for @mobileGraphTemplateNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a template name.'**
  String get mobileGraphTemplateNameRequired;

  /// No description provided for @mobileGraphTemplateNameTooLong.
  ///
  /// In en, this message translates to:
  /// **'Template name is too long.'**
  String get mobileGraphTemplateNameTooLong;

  /// No description provided for @mobileGraphTemplateSaveNotice.
  ///
  /// In en, this message translates to:
  /// **'The computer saves task titles and prompts in plain text. Paired devices can apply or delete these workspace templates.'**
  String get mobileGraphTemplateSaveNotice;

  /// No description provided for @mobileGraphTemplateSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the template.'**
  String get mobileGraphTemplateSaveFailed;

  /// No description provided for @mobileGraphTemplateSaved.
  ///
  /// In en, this message translates to:
  /// **'Template saved.'**
  String get mobileGraphTemplateSaved;

  /// No description provided for @mobileGraphTemplateApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get mobileGraphTemplateApply;

  /// No description provided for @mobileGraphTemplateDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get mobileGraphTemplateDelete;

  /// No description provided for @mobileGraphTemplateApplied.
  ///
  /// In en, this message translates to:
  /// **'Template applied.'**
  String get mobileGraphTemplateApplied;

  /// No description provided for @mobileGraphTemplateApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the template.'**
  String get mobileGraphTemplateApplyFailed;

  /// No description provided for @mobileGraphTemplateDeleted.
  ///
  /// In en, this message translates to:
  /// **'Template deleted.'**
  String get mobileGraphTemplateDeleted;

  /// No description provided for @mobileGraphTemplateDeleteFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the template.'**
  String get mobileGraphTemplateDeleteFailed;

  /// No description provided for @mobileGraphTemplateNeedPaused.
  ///
  /// In en, this message translates to:
  /// **'Pause scheduling before applying a template.'**
  String get mobileGraphTemplateNeedPaused;

  /// No description provided for @mobileGraphTemplateWorkspaceBusy.
  ///
  /// In en, this message translates to:
  /// **'A work tree operation is still running. Try again when it finishes.'**
  String get mobileGraphTemplateWorkspaceBusy;

  /// No description provided for @mobileGraphTemplateTooMany.
  ///
  /// In en, this message translates to:
  /// **'Applying would exceed the 50-task limit.'**
  String get mobileGraphTemplateTooMany;

  /// No description provided for @mobileGraphTemplateApplyConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply template?'**
  String get mobileGraphTemplateApplyConfirmTitle;

  /// No description provided for @mobileGraphTemplateApplyConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This adds tasks to the current graph. Assign panes before starting the graph.'**
  String get mobileGraphTemplateApplyConfirmBody;

  /// No description provided for @mobileGraphTemplateDeleteConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Delete template?'**
  String get mobileGraphTemplateDeleteConfirmTitle;

  /// No description provided for @mobileGraphTemplateDeleteConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'This template is removed from this computer. This cannot be undone.'**
  String get mobileGraphTemplateDeleteConfirmBody;

  /// No description provided for @mobileGraphTemplateCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get mobileGraphTemplateCancel;

  /// No description provided for @mobileGraphTemplateConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm'**
  String get mobileGraphTemplateConfirm;

  /// No description provided for @mobileGraphTemplateTaskUnit.
  ///
  /// In en, this message translates to:
  /// **'tasks'**
  String get mobileGraphTemplateTaskUnit;

  /// No description provided for @agentWorkspaceDiffHint.
  ///
  /// In en, this message translates to:
  /// **'Select a file to preview its read-only diff.'**
  String get agentWorkspaceDiffHint;

  /// No description provided for @agentWorkspaceDiffTitle.
  ///
  /// In en, this message translates to:
  /// **'Read-only file diff'**
  String get agentWorkspaceDiffTitle;

  /// No description provided for @agentWorkspaceDiffClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get agentWorkspaceDiffClose;

  /// No description provided for @agentWorkspaceDiffLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading diff…'**
  String get agentWorkspaceDiffLoading;

  /// No description provided for @agentWorkspaceDiffFailed.
  ///
  /// In en, this message translates to:
  /// **'This file cannot be previewed (untracked or sensitive file).'**
  String get agentWorkspaceDiffFailed;

  /// No description provided for @agentWorkspaceDiffBinary.
  ///
  /// In en, this message translates to:
  /// **'Binary file — no text diff available.'**
  String get agentWorkspaceDiffBinary;

  /// No description provided for @agentWorkspaceDiffTruncated.
  ///
  /// In en, this message translates to:
  /// **'Diff truncated — only the beginning is shown.'**
  String get agentWorkspaceDiffTruncated;

  /// No description provided for @agentWorkspaceDiffEmpty.
  ///
  /// In en, this message translates to:
  /// **'No textual changes to show.'**
  String get agentWorkspaceDiffEmpty;

  /// No description provided for @agentWorkspaceDiffStale.
  ///
  /// In en, this message translates to:
  /// **'The workspace report changed. Reopen the diff.'**
  String get agentWorkspaceDiffStale;

  /// No description provided for @agentWorkspaceDiffBase.
  ///
  /// In en, this message translates to:
  /// **'Base commit'**
  String get agentWorkspaceDiffBase;

  /// No description provided for @agentWorkspaceDiffTaskCommit.
  ///
  /// In en, this message translates to:
  /// **'Task commit'**
  String get agentWorkspaceDiffTaskCommit;

  /// No description provided for @agentWorkspaceDiffTaskHead.
  ///
  /// In en, this message translates to:
  /// **'Task HEAD'**
  String get agentWorkspaceDiffTaskHead;

  /// No description provided for @agentWorkspaceDiffTargetCommit.
  ///
  /// In en, this message translates to:
  /// **'Target commit'**
  String get agentWorkspaceDiffTargetCommit;

  /// No description provided for @agentWorkspaceDiffCommittedHint.
  ///
  /// In en, this message translates to:
  /// **'Base commit → task commit'**
  String get agentWorkspaceDiffCommittedHint;

  /// No description provided for @agentWorkspaceDiffPendingHint.
  ///
  /// In en, this message translates to:
  /// **'Task HEAD → current tracked file content'**
  String get agentWorkspaceDiffPendingHint;

  /// No description provided for @agentWorkspaceDiffConflictHint.
  ///
  /// In en, this message translates to:
  /// **'Target commit → task commit (conflict preview, not the merged result)'**
  String get agentWorkspaceDiffConflictHint;

  /// No description provided for @mobileGraphAssignmentTitle.
  ///
  /// In en, this message translates to:
  /// **'Task assignment'**
  String get mobileGraphAssignmentTitle;

  /// No description provided for @mobileGraphAssignmentUnavailable.
  ///
  /// In en, this message translates to:
  /// **'This desktop version cannot assign panes from here.'**
  String get mobileGraphAssignmentUnavailable;

  /// No description provided for @mobileGraphAssignmentNotice.
  ///
  /// In en, this message translates to:
  /// **'All panes share this workspace directory. Assigning only matches tasks to panes and never starts them.'**
  String get mobileGraphAssignmentNotice;

  /// No description provided for @mobileGraphAssignmentSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select panes in the order they should be matched.'**
  String get mobileGraphAssignmentSelectHint;

  /// No description provided for @mobileGraphAssignmentPane.
  ///
  /// In en, this message translates to:
  /// **'Pane'**
  String get mobileGraphAssignmentPane;

  /// No description provided for @mobileGraphAssignmentTask.
  ///
  /// In en, this message translates to:
  /// **'Task'**
  String get mobileGraphAssignmentTask;

  /// No description provided for @mobileGraphAssignmentPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get mobileGraphAssignmentPreview;

  /// No description provided for @mobileGraphAssignmentApply.
  ///
  /// In en, this message translates to:
  /// **'Apply assignment'**
  String get mobileGraphAssignmentApply;

  /// No description provided for @mobileGraphAssignmentPreviewing.
  ///
  /// In en, this message translates to:
  /// **'Building preview…'**
  String get mobileGraphAssignmentPreviewing;

  /// No description provided for @mobileGraphAssignmentPreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not build the preview. Refresh and try again.'**
  String get mobileGraphAssignmentPreviewFailed;

  /// No description provided for @mobileGraphAssignmentApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the assignment. Refresh and try again.'**
  String get mobileGraphAssignmentApplyFailed;

  /// No description provided for @mobileGraphAssignmentRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'The assignment was applied, but the graph could not be refreshed. Refresh and try again.'**
  String get mobileGraphAssignmentRefreshFailed;

  /// No description provided for @mobileGraphAssignmentStale.
  ///
  /// In en, this message translates to:
  /// **'The graph changed, so the preview was discarded. Preview again.'**
  String get mobileGraphAssignmentStale;

  /// No description provided for @mobileGraphAssignmentApplied.
  ///
  /// In en, this message translates to:
  /// **'Assignment applied.'**
  String get mobileGraphAssignmentApplied;

  /// No description provided for @mobileGraphAssignmentConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Apply this assignment?'**
  String get mobileGraphAssignmentConfirmTitle;

  /// No description provided for @mobileGraphAssignmentConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Check each task and pane below. Nothing starts automatically.'**
  String get mobileGraphAssignmentConfirmBody;

  /// No description provided for @mobileGraphAssignmentEmpty.
  ///
  /// In en, this message translates to:
  /// **'No tasks to assign.'**
  String get mobileGraphAssignmentEmpty;

  /// No description provided for @mobileGraphAssignmentNoPanes.
  ///
  /// In en, this message translates to:
  /// **'No panes to assign.'**
  String get mobileGraphAssignmentNoPanes;

  /// No description provided for @mobileGraphAssignmentNeedPaused.
  ///
  /// In en, this message translates to:
  /// **'Pause scheduling and wait for running tasks before assigning panes.'**
  String get mobileGraphAssignmentNeedPaused;

  /// No description provided for @portsTitle.
  ///
  /// In en, this message translates to:
  /// **'Ports'**
  String get portsTitle;

  /// No description provided for @portsRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get portsRefresh;

  /// No description provided for @portsNoPorts.
  ///
  /// In en, this message translates to:
  /// **'No listening ports found.'**
  String get portsNoPorts;

  /// No description provided for @portsScanning.
  ///
  /// In en, this message translates to:
  /// **'Scanning ports…'**
  String get portsScanning;

  /// No description provided for @portsLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not scan ports.'**
  String get portsLoadFailed;

  /// No description provided for @portsLocal.
  ///
  /// In en, this message translates to:
  /// **'Local'**
  String get portsLocal;

  /// No description provided for @portsRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote'**
  String get portsRemote;

  /// No description provided for @portsForward.
  ///
  /// In en, this message translates to:
  /// **'Forward'**
  String get portsForward;

  /// No description provided for @portsStopForward.
  ///
  /// In en, this message translates to:
  /// **'Stop forwarding'**
  String get portsStopForward;

  /// No description provided for @portsForwardTitle.
  ///
  /// In en, this message translates to:
  /// **'Forward port'**
  String get portsForwardTitle;

  /// No description provided for @portsLocalPort.
  ///
  /// In en, this message translates to:
  /// **'Local port'**
  String get portsLocalPort;

  /// No description provided for @portsRemoteHost.
  ///
  /// In en, this message translates to:
  /// **'Remote host'**
  String get portsRemoteHost;

  /// No description provided for @portsRemotePort.
  ///
  /// In en, this message translates to:
  /// **'Remote port'**
  String get portsRemotePort;

  /// No description provided for @portsForwardAdd.
  ///
  /// In en, this message translates to:
  /// **'Start forwarding'**
  String get portsForwardAdd;

  /// No description provided for @portsForwardStarted.
  ///
  /// In en, this message translates to:
  /// **'Forwarding started.'**
  String get portsForwardStarted;

  /// No description provided for @portsForwardFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not start forwarding.'**
  String get portsForwardFailed;

  /// No description provided for @portsInvalidPort.
  ///
  /// In en, this message translates to:
  /// **'Enter a port between 1 and 65535.'**
  String get portsInvalidPort;

  /// No description provided for @portsProcess.
  ///
  /// In en, this message translates to:
  /// **'Process'**
  String get portsProcess;

  /// No description provided for @portsAddress.
  ///
  /// In en, this message translates to:
  /// **'Address'**
  String get portsAddress;

  /// No description provided for @portsActiveForwards.
  ///
  /// In en, this message translates to:
  /// **'Active forwards'**
  String get portsActiveForwards;

  /// No description provided for @portsProtocolTcp.
  ///
  /// In en, this message translates to:
  /// **'TCP'**
  String get portsProtocolTcp;

  /// No description provided for @portsProtocolUdp.
  ///
  /// In en, this message translates to:
  /// **'UDP'**
  String get portsProtocolUdp;

  /// No description provided for @portsCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get portsCancel;

  /// No description provided for @portsVisibilityHint.
  ///
  /// In en, this message translates to:
  /// **'Show listening ports and SSH port forwarding.'**
  String get portsVisibilityHint;

  /// No description provided for @scmContinuous.
  ///
  /// In en, this message translates to:
  /// **'Review all files'**
  String get scmContinuous;

  /// No description provided for @scmSingleFile.
  ///
  /// In en, this message translates to:
  /// **'Review selected file'**
  String get scmSingleFile;

  /// No description provided for @scmStatusChanged.
  ///
  /// In en, this message translates to:
  /// **'Git state changed. Review the refreshed changes and try again.'**
  String get scmStatusChanged;

  /// No description provided for @scmDesktopTabLocal.
  ///
  /// In en, this message translates to:
  /// **'Changes'**
  String get scmDesktopTabLocal;

  /// No description provided for @scmDesktopTabCompare.
  ///
  /// In en, this message translates to:
  /// **'Compare'**
  String get scmDesktopTabCompare;

  /// No description provided for @scmDesktopTabHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get scmDesktopTabHistory;

  /// No description provided for @scmDesktopUpstreamLabel.
  ///
  /// In en, this message translates to:
  /// **'Upstream'**
  String get scmDesktopUpstreamLabel;

  /// No description provided for @scmDesktopNoUpstream.
  ///
  /// In en, this message translates to:
  /// **'No upstream'**
  String get scmDesktopNoUpstream;

  /// No description provided for @scmDesktopDetachedHead.
  ///
  /// In en, this message translates to:
  /// **'Detached HEAD'**
  String get scmDesktopDetachedHead;

  /// No description provided for @scmDesktopMoreActions.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get scmDesktopMoreActions;

  /// No description provided for @scmDesktopPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish branch'**
  String get scmDesktopPublish;

  /// No description provided for @scmDesktopPullFastForward.
  ///
  /// In en, this message translates to:
  /// **'Pull (fast-forward)'**
  String get scmDesktopPullFastForward;

  /// No description provided for @scmDesktopDiverged.
  ///
  /// In en, this message translates to:
  /// **'Diverged — needs attention'**
  String get scmDesktopDiverged;

  /// No description provided for @scmDesktopDivergedHint.
  ///
  /// In en, this message translates to:
  /// **'Local and remote branches diverged. Resolve manually — no automatic merge or force push.'**
  String get scmDesktopDivergedHint;

  /// No description provided for @scmDesktopSynced.
  ///
  /// In en, this message translates to:
  /// **'Up to date'**
  String get scmDesktopSynced;

  /// No description provided for @scmDesktopResolveConflicts.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflicts'**
  String get scmDesktopResolveConflicts;

  /// No description provided for @scmDesktopConflictHint.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflicts before committing.'**
  String get scmDesktopConflictHint;

  /// No description provided for @scmDesktopCommitStaged.
  ///
  /// In en, this message translates to:
  /// **'Commit staged'**
  String get scmDesktopCommitStaged;

  /// No description provided for @scmListSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Filter by file or path'**
  String get scmListSearchHint;

  /// No description provided for @scmListSearchClear.
  ///
  /// In en, this message translates to:
  /// **'Clear filter'**
  String get scmListSearchClear;

  /// No description provided for @scmListGroupConflicts.
  ///
  /// In en, this message translates to:
  /// **'Conflicts'**
  String get scmListGroupConflicts;

  /// No description provided for @scmListGroupStaged.
  ///
  /// In en, this message translates to:
  /// **'Staged'**
  String get scmListGroupStaged;

  /// No description provided for @scmListGroupUnstaged.
  ///
  /// In en, this message translates to:
  /// **'Unstaged'**
  String get scmListGroupUnstaged;

  /// No description provided for @scmListGroupUntracked.
  ///
  /// In en, this message translates to:
  /// **'Untracked'**
  String get scmListGroupUntracked;

  /// No description provided for @scmListNoMatches.
  ///
  /// In en, this message translates to:
  /// **'No matching changes'**
  String get scmListNoMatches;

  /// No description provided for @scmListSelectedCount.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get scmListSelectedCount;

  /// No description provided for @scmListStageSelected.
  ///
  /// In en, this message translates to:
  /// **'Stage selected changes'**
  String get scmListStageSelected;

  /// No description provided for @scmListUnstageSelected.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected changes'**
  String get scmListUnstageSelected;

  /// No description provided for @scmListDiscardSelected.
  ///
  /// In en, this message translates to:
  /// **'Discard selected changes'**
  String get scmListDiscardSelected;

  /// No description provided for @scmListClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get scmListClearSelection;

  /// No description provided for @scmListDiscardSelectedConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard selected changes?'**
  String get scmListDiscardSelectedConfirmTitle;

  /// No description provided for @scmListDiscardSelectedConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'All changes in the selected files will be discarded. This cannot be undone.'**
  String get scmListDiscardSelectedConfirmBody;

  /// No description provided for @scmListConflictHint.
  ///
  /// In en, this message translates to:
  /// **'Resolve this conflict in the editor before staging or discarding'**
  String get scmListConflictHint;

  /// No description provided for @scmPAndMore.
  ///
  /// In en, this message translates to:
  /// **'…and more files'**
  String get scmPAndMore;

  /// No description provided for @scmPClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get scmPClearSelection;

  /// No description provided for @scmPCommitConfirm.
  ///
  /// In en, this message translates to:
  /// **'Commit staged changes?'**
  String get scmPCommitConfirm;

  /// No description provided for @scmPCommitDiffScope.
  ///
  /// In en, this message translates to:
  /// **'Changes introduced by this commit'**
  String get scmPCommitDiffScope;

  /// No description provided for @scmPCommitFiles.
  ///
  /// In en, this message translates to:
  /// **'Changed files'**
  String get scmPCommitFiles;

  /// No description provided for @scmPCommitFilesEmpty.
  ///
  /// In en, this message translates to:
  /// **'This commit has no changed files.'**
  String get scmPCommitFilesEmpty;

  /// No description provided for @scmPCommitMessageRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a commit message.'**
  String get scmPCommitMessageRequired;

  /// No description provided for @scmPCommitTooLong.
  ///
  /// In en, this message translates to:
  /// **'Commit message must be at most 4000 characters.'**
  String get scmPCommitTooLong;

  /// No description provided for @scmPConflict.
  ///
  /// In en, this message translates to:
  /// **'Unresolved merge conflicts must be handled on the desktop.'**
  String get scmPConflict;

  /// No description provided for @scmPConflicts.
  ///
  /// In en, this message translates to:
  /// **'This repository has unresolved conflicts. Resolve them on the desktop.'**
  String get scmPConflicts;

  /// No description provided for @scmPDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get scmPDone;

  /// No description provided for @scmPHistory.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get scmPHistory;

  /// No description provided for @scmPHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No commits yet.'**
  String get scmPHistoryEmpty;

  /// No description provided for @scmPHistoryMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get scmPHistoryMore;

  /// No description provided for @scmPLegacyDiffScope.
  ///
  /// In en, this message translates to:
  /// **'Whole file vs HEAD (older desktop)'**
  String get scmPLegacyDiffScope;

  /// No description provided for @scmPLegacyNotice.
  ///
  /// In en, this message translates to:
  /// **'This desktop version only supports staging files and whole-file diffs against HEAD.'**
  String get scmPLegacyNotice;

  /// No description provided for @scmPNoUpstream.
  ///
  /// In en, this message translates to:
  /// **'No upstream'**
  String get scmPNoUpstream;

  /// No description provided for @scmPNothingStaged.
  ///
  /// In en, this message translates to:
  /// **'Stage changes before committing.'**
  String get scmPNothingStaged;

  /// No description provided for @scmPPullConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Only a fast-forward pull runs on the desktop.'**
  String get scmPPullConfirmBody;

  /// No description provided for @scmPPullConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Pull (fast-forward only)?'**
  String get scmPPullConfirmTitle;

  /// No description provided for @scmPPushConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Pushes the current branch without force.'**
  String get scmPPushConfirmBody;

  /// No description provided for @scmPPushNeedsUpstream.
  ///
  /// In en, this message translates to:
  /// **'Push needs an upstream branch; set one on the desktop.'**
  String get scmPPushNeedsUpstream;

  /// No description provided for @scmPRejected.
  ///
  /// In en, this message translates to:
  /// **'The desktop rejected this action.'**
  String get scmPRejected;

  /// No description provided for @scmPSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected'**
  String get scmPSelected;

  /// No description provided for @scmPStageSelected.
  ///
  /// In en, this message translates to:
  /// **'Stage selected'**
  String get scmPStageSelected;

  /// No description provided for @scmPStageSelectedConfirm.
  ///
  /// In en, this message translates to:
  /// **'Stage selected files?'**
  String get scmPStageSelectedConfirm;

  /// No description provided for @scmPStagedDiffScope.
  ///
  /// In en, this message translates to:
  /// **'Staged changes (index vs HEAD)'**
  String get scmPStagedDiffScope;

  /// No description provided for @scmPStale.
  ///
  /// In en, this message translates to:
  /// **'State expired. Refreshed — review and try again.'**
  String get scmPStale;

  /// No description provided for @scmPStaleRead.
  ///
  /// In en, this message translates to:
  /// **'State expired. Refresh to continue.'**
  String get scmPStaleRead;

  /// No description provided for @scmPTruncatedDiff.
  ///
  /// In en, this message translates to:
  /// **'Diff is truncated.'**
  String get scmPTruncatedDiff;

  /// No description provided for @scmPTruncatedList.
  ///
  /// In en, this message translates to:
  /// **'File list is truncated.'**
  String get scmPTruncatedList;

  /// No description provided for @scmPUnstageSelected.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected'**
  String get scmPUnstageSelected;

  /// No description provided for @scmPUnstageSelectedConfirm.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected files?'**
  String get scmPUnstageSelectedConfirm;

  /// No description provided for @scmPUnstagedDiffScope.
  ///
  /// In en, this message translates to:
  /// **'Working tree changes (vs staged index)'**
  String get scmPUnstagedDiffScope;

  /// No description provided for @scmPUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Older desktop does not support this action.'**
  String get scmPUnsupported;

  /// No description provided for @scmPUpstream.
  ///
  /// In en, this message translates to:
  /// **'Upstream'**
  String get scmPUpstream;

  /// No description provided for @scmReviewCombinedTitle.
  ///
  /// In en, this message translates to:
  /// **'Review changes'**
  String get scmReviewCombinedTitle;

  /// No description provided for @scmReviewStageFile.
  ///
  /// In en, this message translates to:
  /// **'Stage file'**
  String get scmReviewStageFile;

  /// No description provided for @scmReviewUnstageFile.
  ///
  /// In en, this message translates to:
  /// **'Unstage file'**
  String get scmReviewUnstageFile;

  /// No description provided for @scmReviewSelectFile.
  ///
  /// In en, this message translates to:
  /// **'Select a file to see its diff'**
  String get scmReviewSelectFile;

  /// No description provided for @scmReviewDiffLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this diff'**
  String get scmReviewDiffLoadFailed;

  /// No description provided for @scmReviewRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get scmReviewRetry;

  /// No description provided for @scmReviewHistoryTitle.
  ///
  /// In en, this message translates to:
  /// **'Commit history'**
  String get scmReviewHistoryTitle;

  /// No description provided for @scmReviewCompareTitle.
  ///
  /// In en, this message translates to:
  /// **'Compare branches'**
  String get scmReviewCompareTitle;

  /// No description provided for @scmReviewHistoryEmpty.
  ///
  /// In en, this message translates to:
  /// **'No commits yet'**
  String get scmReviewHistoryEmpty;

  /// No description provided for @scmReviewHistoryFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load commit history'**
  String get scmReviewHistoryFailed;

  /// No description provided for @scmReviewCompareFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not compare branches'**
  String get scmReviewCompareFailed;

  /// No description provided for @scmReviewLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get scmReviewLoadMore;

  /// No description provided for @scmReviewLoadingMore.
  ///
  /// In en, this message translates to:
  /// **'Loading…'**
  String get scmReviewLoadingMore;

  /// No description provided for @scmReviewSelectCommit.
  ///
  /// In en, this message translates to:
  /// **'Select a commit to see its changes'**
  String get scmReviewSelectCommit;

  /// No description provided for @scmReviewCompareBaseLabel.
  ///
  /// In en, this message translates to:
  /// **'Base branch'**
  String get scmReviewCompareBaseLabel;

  /// No description provided for @scmReviewCompareEmpty.
  ///
  /// In en, this message translates to:
  /// **'No differences from the base branch'**
  String get scmReviewCompareEmpty;

  /// No description provided for @scmReviewNoBaseBranch.
  ///
  /// In en, this message translates to:
  /// **'No base branch to compare'**
  String get scmReviewNoBaseBranch;

  /// No description provided for @scmAiTitle.
  ///
  /// In en, this message translates to:
  /// **'AI commit message'**
  String get scmAiTitle;

  /// No description provided for @scmAiGenerate.
  ///
  /// In en, this message translates to:
  /// **'Generate'**
  String get scmAiGenerate;

  /// No description provided for @scmAiGenerating.
  ///
  /// In en, this message translates to:
  /// **'Generating a commit message with Pi…'**
  String get scmAiGenerating;

  /// No description provided for @scmAiCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmAiCancel;

  /// No description provided for @scmAiClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmAiClose;

  /// No description provided for @scmAiApply.
  ///
  /// In en, this message translates to:
  /// **'Apply to draft'**
  String get scmAiApply;

  /// No description provided for @scmAiRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Regenerate'**
  String get scmAiRegenerate;

  /// No description provided for @scmAiRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get scmAiRetry;

  /// No description provided for @scmAiRefreshPreview.
  ///
  /// In en, this message translates to:
  /// **'Refresh preview'**
  String get scmAiRefreshPreview;

  /// No description provided for @scmAiPreparing.
  ///
  /// In en, this message translates to:
  /// **'Reading staged changes…'**
  String get scmAiPreparing;

  /// No description provided for @scmAiPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Text sent to the model'**
  String get scmAiPreviewTitle;

  /// No description provided for @scmAiSystemPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'System prompt'**
  String get scmAiSystemPromptLabel;

  /// No description provided for @scmAiPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'Prompt (sent on stdin)'**
  String get scmAiPromptLabel;

  /// No description provided for @scmAiIncludedFilesLabel.
  ///
  /// In en, this message translates to:
  /// **'Included files'**
  String get scmAiIncludedFilesLabel;

  /// No description provided for @scmAiSkippedSensitiveLabel.
  ///
  /// In en, this message translates to:
  /// **'Skipped sensitive files'**
  String get scmAiSkippedSensitiveLabel;

  /// No description provided for @scmAiRiskNotice.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been sent yet. Generating passes the text above to your installed Pi CLI and its configured model provider, so this diff leaves this machine. Pi runs without sessions, tools, extensions or project context files.'**
  String get scmAiRiskNotice;

  /// No description provided for @scmAiTruncatedNotice.
  ///
  /// In en, this message translates to:
  /// **'The diff was truncated to fit the size limit.'**
  String get scmAiTruncatedNotice;

  /// No description provided for @scmAiRedactedNotice.
  ///
  /// In en, this message translates to:
  /// **'Secret-looking lines were redacted before sending.'**
  String get scmAiRedactedNotice;

  /// No description provided for @scmAiResultLabel.
  ///
  /// In en, this message translates to:
  /// **'Generated message (editable)'**
  String get scmAiResultLabel;

  /// No description provided for @scmAiNoAutoCommitNotice.
  ///
  /// In en, this message translates to:
  /// **'Applying only fills the commit draft. Nothing is committed automatically.'**
  String get scmAiNoAutoCommitNotice;

  /// No description provided for @scmAiApplied.
  ///
  /// In en, this message translates to:
  /// **'Applied to the commit draft.'**
  String get scmAiApplied;

  /// No description provided for @scmAiStaleStaged.
  ///
  /// In en, this message translates to:
  /// **'Staged changes changed. Refresh the preview and generate again.'**
  String get scmAiStaleStaged;

  /// No description provided for @scmAiRepoChanged.
  ///
  /// In en, this message translates to:
  /// **'The repository changed. This dialog is no longer valid.'**
  String get scmAiRepoChanged;

  /// No description provided for @scmAiNoStagedChanges.
  ///
  /// In en, this message translates to:
  /// **'No staged changes to describe.'**
  String get scmAiNoStagedChanges;

  /// No description provided for @scmAiPiUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Pi CLI was not found. Install Pi or add it to PATH.'**
  String get scmAiPiUnavailable;

  /// No description provided for @scmAiTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The model request timed out. Nothing was changed.'**
  String get scmAiTimedOut;

  /// No description provided for @scmAiCancelled.
  ///
  /// In en, this message translates to:
  /// **'Generation cancelled.'**
  String get scmAiCancelled;

  /// No description provided for @scmAiEmptyResponse.
  ///
  /// In en, this message translates to:
  /// **'The model returned an empty message.'**
  String get scmAiEmptyResponse;

  /// No description provided for @scmAiFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not generate a commit message.'**
  String get scmAiFailed;

  /// No description provided for @scmAiLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not read the staged changes.'**
  String get scmAiLoadFailed;

  /// No description provided for @scmAiDraftChangedTitle.
  ///
  /// In en, this message translates to:
  /// **'Commit draft changed'**
  String get scmAiDraftChangedTitle;

  /// No description provided for @scmAiDraftChangedBody.
  ///
  /// In en, this message translates to:
  /// **'The commit draft was edited after this dialog opened. Replace it with the generated message?'**
  String get scmAiDraftChangedBody;

  /// No description provided for @scmAiDraftReplace.
  ///
  /// In en, this message translates to:
  /// **'Replace draft'**
  String get scmAiDraftReplace;

  /// No description provided for @scmAiDraftKeep.
  ///
  /// In en, this message translates to:
  /// **'Keep draft'**
  String get scmAiDraftKeep;

  /// No description provided for @scmManageRemotes.
  ///
  /// In en, this message translates to:
  /// **'Manage remote branches'**
  String get scmManageRemotes;

  /// No description provided for @scmSuggestMessage.
  ///
  /// In en, this message translates to:
  /// **'Draft commit message with Pi'**
  String get scmSuggestMessage;

  /// No description provided for @scmSelectStage.
  ///
  /// In en, this message translates to:
  /// **'Stage selected hunks or lines'**
  String get scmSelectStage;

  /// No description provided for @scmSelectUnstage.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected hunks or lines'**
  String get scmSelectUnstage;

  /// No description provided for @scmPatchTitleStage.
  ///
  /// In en, this message translates to:
  /// **'Select lines to stage'**
  String get scmPatchTitleStage;

  /// No description provided for @scmPatchTitleUnstage.
  ///
  /// In en, this message translates to:
  /// **'Select lines to unstage'**
  String get scmPatchTitleUnstage;

  /// No description provided for @scmPatchSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get scmPatchSelectAll;

  /// No description provided for @scmPatchClearSelection.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get scmPatchClearSelection;

  /// No description provided for @scmPatchSelectHunk.
  ///
  /// In en, this message translates to:
  /// **'Select this block'**
  String get scmPatchSelectHunk;

  /// No description provided for @scmPatchRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get scmPatchRefresh;

  /// No description provided for @scmPatchCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmPatchCancel;

  /// No description provided for @scmPatchClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmPatchClose;

  /// No description provided for @scmPatchApplyStage.
  ///
  /// In en, this message translates to:
  /// **'Stage selected'**
  String get scmPatchApplyStage;

  /// No description provided for @scmPatchApplyUnstage.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected'**
  String get scmPatchApplyUnstage;

  /// No description provided for @scmPatchLoading.
  ///
  /// In en, this message translates to:
  /// **'Loading changes…'**
  String get scmPatchLoading;

  /// No description provided for @scmPatchLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load this file\'s changes'**
  String get scmPatchLoadFailed;

  /// No description provided for @scmPatchUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This file cannot be staged line by line'**
  String get scmPatchUnsupported;

  /// No description provided for @scmPatchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No selectable changes in this file'**
  String get scmPatchEmpty;

  /// No description provided for @scmPatchStale.
  ///
  /// In en, this message translates to:
  /// **'This file changed since it was loaded. Refresh and try again.'**
  String get scmPatchStale;

  /// No description provided for @scmPatchApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not apply the selected lines'**
  String get scmPatchApplyFailed;

  /// No description provided for @scmRemoteTitle.
  ///
  /// In en, this message translates to:
  /// **'Remote branches'**
  String get scmRemoteTitle;

  /// No description provided for @scmRemoteSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search remotes or branches'**
  String get scmRemoteSearchHint;

  /// No description provided for @scmRemoteRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get scmRemoteRefresh;

  /// No description provided for @scmRemoteClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmRemoteClose;

  /// No description provided for @scmRemoteRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get scmRemoteRetry;

  /// No description provided for @scmRemoteLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load branches for this repository.'**
  String get scmRemoteLoadFailed;

  /// No description provided for @scmRemoteActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The operation could not be completed.'**
  String get scmRemoteActionFailed;

  /// No description provided for @scmRemoteStale.
  ///
  /// In en, this message translates to:
  /// **'The repository changed. Reloaded — review and try again.'**
  String get scmRemoteStale;

  /// No description provided for @scmRemoteCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmRemoteCancel;

  /// No description provided for @scmRemoteSectionRemote.
  ///
  /// In en, this message translates to:
  /// **'Remote branches'**
  String get scmRemoteSectionRemote;

  /// No description provided for @scmRemoteSectionLocal.
  ///
  /// In en, this message translates to:
  /// **'Local branches'**
  String get scmRemoteSectionLocal;

  /// No description provided for @scmRemoteSectionPublish.
  ///
  /// In en, this message translates to:
  /// **'Publish current branch'**
  String get scmRemoteSectionPublish;

  /// No description provided for @scmRemoteFetch.
  ///
  /// In en, this message translates to:
  /// **'Fetch'**
  String get scmRemoteFetch;

  /// No description provided for @scmRemoteFetchConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Updates the remote-tracking branches of this remote only. Local branches, staged changes and history are untouched.'**
  String get scmRemoteFetchConfirmBody;

  /// No description provided for @scmRemoteCheckout.
  ///
  /// In en, this message translates to:
  /// **'Checkout'**
  String get scmRemoteCheckout;

  /// No description provided for @scmRemoteCheckoutConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Create and switch to a tracking branch?'**
  String get scmRemoteCheckoutConfirmTitle;

  /// No description provided for @scmRemoteCheckoutConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Creates a new local branch tracking this remote branch and switches to it. An existing local branch is never overwritten.'**
  String get scmRemoteCheckoutConfirmBody;

  /// No description provided for @scmRemoteLocalBranchName.
  ///
  /// In en, this message translates to:
  /// **'Local branch name'**
  String get scmRemoteLocalBranchName;

  /// No description provided for @scmRemoteSetUpstream.
  ///
  /// In en, this message translates to:
  /// **'Set upstream'**
  String get scmRemoteSetUpstream;

  /// No description provided for @scmRemoteSetUpstreamTitle.
  ///
  /// In en, this message translates to:
  /// **'Set upstream'**
  String get scmRemoteSetUpstreamTitle;

  /// No description provided for @scmRemoteSetUpstreamConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Points this local branch at the chosen remote branch as its upstream. Nothing is pushed or merged.'**
  String get scmRemoteSetUpstreamConfirmBody;

  /// No description provided for @scmRemoteUnsetUpstream.
  ///
  /// In en, this message translates to:
  /// **'Unset upstream'**
  String get scmRemoteUnsetUpstream;

  /// No description provided for @scmRemoteUnsetUpstreamConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Removes the upstream configuration from this local branch. Nothing else changes.'**
  String get scmRemoteUnsetUpstreamConfirmBody;

  /// No description provided for @scmRemotePublish.
  ///
  /// In en, this message translates to:
  /// **'Publish'**
  String get scmRemotePublish;

  /// No description provided for @scmRemotePublishTitle.
  ///
  /// In en, this message translates to:
  /// **'Publish current branch'**
  String get scmRemotePublishTitle;

  /// No description provided for @scmRemotePublishConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Pushes the current branch to this remote and sets its upstream. Never forced: if the remote branch cannot be fast-forwarded, the push is rejected and nothing changes.'**
  String get scmRemotePublishConfirmBody;

  /// No description provided for @scmRemoteCurrent.
  ///
  /// In en, this message translates to:
  /// **'Current'**
  String get scmRemoteCurrent;

  /// No description provided for @scmRemoteCurrentBranch.
  ///
  /// In en, this message translates to:
  /// **'Current branch'**
  String get scmRemoteCurrentBranch;

  /// No description provided for @scmRemoteNoUpstream.
  ///
  /// In en, this message translates to:
  /// **'No upstream'**
  String get scmRemoteNoUpstream;

  /// No description provided for @scmRemoteDetached.
  ///
  /// In en, this message translates to:
  /// **'Detached HEAD — checkout a branch to publish.'**
  String get scmRemoteDetached;

  /// No description provided for @scmRemoteNoRemotes.
  ///
  /// In en, this message translates to:
  /// **'No remotes configured.'**
  String get scmRemoteNoRemotes;

  /// No description provided for @scmRemoteNoBranches.
  ///
  /// In en, this message translates to:
  /// **'No branches match the search.'**
  String get scmRemoteNoBranches;

  /// No description provided for @scmRemoteNoLocalBranches.
  ///
  /// In en, this message translates to:
  /// **'No local branches match the search.'**
  String get scmRemoteNoLocalBranches;

  /// No description provided for @scmRemoteErrInvalidRoot.
  ///
  /// In en, this message translates to:
  /// **'This repository path is unavailable.'**
  String get scmRemoteErrInvalidRoot;

  /// No description provided for @scmRemoteErrNotRepository.
  ///
  /// In en, this message translates to:
  /// **'This folder is not a Git repository.'**
  String get scmRemoteErrNotRepository;

  /// No description provided for @scmRemoteErrInvalidName.
  ///
  /// In en, this message translates to:
  /// **'This branch or remote name is not valid.'**
  String get scmRemoteErrInvalidName;

  /// No description provided for @scmRemoteErrNameRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a branch name.'**
  String get scmRemoteErrNameRequired;

  /// No description provided for @scmRemoteErrNoSuchRemote.
  ///
  /// In en, this message translates to:
  /// **'That remote no longer exists.'**
  String get scmRemoteErrNoSuchRemote;

  /// No description provided for @scmRemoteErrNoSuchRemoteBranch.
  ///
  /// In en, this message translates to:
  /// **'That remote branch no longer exists.'**
  String get scmRemoteErrNoSuchRemoteBranch;

  /// No description provided for @scmRemoteErrLocalBranchExists.
  ///
  /// In en, this message translates to:
  /// **'A local branch with this name already exists. Choose another name.'**
  String get scmRemoteErrLocalBranchExists;

  /// No description provided for @scmRemoteErrNoSuchLocalBranch.
  ///
  /// In en, this message translates to:
  /// **'That local branch no longer exists.'**
  String get scmRemoteErrNoSuchLocalBranch;

  /// No description provided for @scmRemoteErrNoUpstream.
  ///
  /// In en, this message translates to:
  /// **'This branch has no upstream to remove.'**
  String get scmRemoteErrNoUpstream;

  /// No description provided for @scmRemoteErrDetached.
  ///
  /// In en, this message translates to:
  /// **'A detached HEAD cannot be published.'**
  String get scmRemoteErrDetached;

  /// No description provided for @scmOpenConflicts.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflicts'**
  String get scmOpenConflicts;

  /// No description provided for @scmOpenStash.
  ///
  /// In en, this message translates to:
  /// **'Manage stashes'**
  String get scmOpenStash;

  /// No description provided for @scmOpenRevision.
  ///
  /// In en, this message translates to:
  /// **'Cherry-pick or revert'**
  String get scmOpenRevision;

  /// No description provided for @scmOpenInspect.
  ///
  /// In en, this message translates to:
  /// **'Review changes with Pi'**
  String get scmOpenInspect;

  /// No description provided for @scmOpenPullRequests.
  ///
  /// In en, this message translates to:
  /// **'GitHub pull requests'**
  String get scmOpenPullRequests;

  /// No description provided for @scmInspectTitle.
  ///
  /// In en, this message translates to:
  /// **'AI code review'**
  String get scmInspectTitle;

  /// No description provided for @scmInspectScopeLabel.
  ///
  /// In en, this message translates to:
  /// **'Review scope'**
  String get scmInspectScopeLabel;

  /// No description provided for @scmInspectScopeStaged.
  ///
  /// In en, this message translates to:
  /// **'Staged changes'**
  String get scmInspectScopeStaged;

  /// No description provided for @scmInspectScopeUnstaged.
  ///
  /// In en, this message translates to:
  /// **'Unstaged changes'**
  String get scmInspectScopeUnstaged;

  /// No description provided for @scmInspectPreparing.
  ///
  /// In en, this message translates to:
  /// **'Reading local changes…'**
  String get scmInspectPreparing;

  /// No description provided for @scmInspectRiskNotice.
  ///
  /// In en, this message translates to:
  /// **'Nothing has been sent yet. Reviewing passes the text above to your local Pi CLI and its configured model provider, and the reply stays in this dialog.'**
  String get scmInspectRiskNotice;

  /// No description provided for @scmInspectGenerating.
  ///
  /// In en, this message translates to:
  /// **'Reviewing with Pi…'**
  String get scmInspectGenerating;

  /// No description provided for @scmInspectPendingTitle.
  ///
  /// In en, this message translates to:
  /// **'Text to be sent'**
  String get scmInspectPendingTitle;

  /// No description provided for @scmInspectSystemPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'System prompt'**
  String get scmInspectSystemPromptLabel;

  /// No description provided for @scmInspectPromptLabel.
  ///
  /// In en, this message translates to:
  /// **'Prompt (sent on stdin)'**
  String get scmInspectPromptLabel;

  /// No description provided for @scmInspectIncludedFilesLabel.
  ///
  /// In en, this message translates to:
  /// **'Included files'**
  String get scmInspectIncludedFilesLabel;

  /// No description provided for @scmInspectSkippedSensitiveLabel.
  ///
  /// In en, this message translates to:
  /// **'Skipped sensitive files'**
  String get scmInspectSkippedSensitiveLabel;

  /// No description provided for @scmInspectTruncatedNotice.
  ///
  /// In en, this message translates to:
  /// **'The diff was truncated to fit the size limit.'**
  String get scmInspectTruncatedNotice;

  /// No description provided for @scmInspectRedactedNotice.
  ///
  /// In en, this message translates to:
  /// **'Secret-looking lines were redacted before sending.'**
  String get scmInspectRedactedNotice;

  /// No description provided for @scmInspectStaleDiff.
  ///
  /// In en, this message translates to:
  /// **'The local changes changed. Refresh the preview before sending.'**
  String get scmInspectStaleDiff;

  /// No description provided for @scmInspectConsentLabel.
  ///
  /// In en, this message translates to:
  /// **'I agree to send the text above to the local Pi CLI'**
  String get scmInspectConsentLabel;

  /// No description provided for @scmInspectStart.
  ///
  /// In en, this message translates to:
  /// **'Start review'**
  String get scmInspectStart;

  /// No description provided for @scmInspectCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmInspectCancel;

  /// No description provided for @scmInspectClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmInspectClose;

  /// No description provided for @scmInspectRefreshPreview.
  ///
  /// In en, this message translates to:
  /// **'Refresh preview'**
  String get scmInspectRefreshPreview;

  /// No description provided for @scmInspectRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get scmInspectRetry;

  /// No description provided for @scmInspectRegenerate.
  ///
  /// In en, this message translates to:
  /// **'Review again'**
  String get scmInspectRegenerate;

  /// No description provided for @scmInspectCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy review'**
  String get scmInspectCopy;

  /// No description provided for @scmInspectCopied.
  ///
  /// In en, this message translates to:
  /// **'Review copied.'**
  String get scmInspectCopied;

  /// No description provided for @scmInspectResultTitle.
  ///
  /// In en, this message translates to:
  /// **'Review result'**
  String get scmInspectResultTitle;

  /// No description provided for @scmInspectReadOnlyNotice.
  ///
  /// In en, this message translates to:
  /// **'Read-only review: the reply is only shown and copied here. Nothing is applied, executed, committed, or posted anywhere.'**
  String get scmInspectReadOnlyNotice;

  /// No description provided for @scmInspectNoFindings.
  ///
  /// In en, this message translates to:
  /// **'No readable review content was returned.'**
  String get scmInspectNoFindings;

  /// No description provided for @scmInspectNoChanges.
  ///
  /// In en, this message translates to:
  /// **'No local changes to review in this scope.'**
  String get scmInspectNoChanges;

  /// No description provided for @scmInspectAllFiltered.
  ///
  /// In en, this message translates to:
  /// **'Every change was filtered out as sensitive.'**
  String get scmInspectAllFiltered;

  /// No description provided for @scmInspectUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Could not read the local changes.'**
  String get scmInspectUnreadable;

  /// No description provided for @scmInspectPiUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Pi CLI was not found. Install Pi or add it to PATH.'**
  String get scmInspectPiUnavailable;

  /// No description provided for @scmInspectTimedOut.
  ///
  /// In en, this message translates to:
  /// **'The review request timed out. Nothing was changed.'**
  String get scmInspectTimedOut;

  /// No description provided for @scmInspectCancelled.
  ///
  /// In en, this message translates to:
  /// **'Review cancelled.'**
  String get scmInspectCancelled;

  /// No description provided for @scmInspectEmptyResponse.
  ///
  /// In en, this message translates to:
  /// **'The model returned an empty review.'**
  String get scmInspectEmptyResponse;

  /// No description provided for @scmInspectRepoChanged.
  ///
  /// In en, this message translates to:
  /// **'The repository changed. This dialog is no longer valid.'**
  String get scmInspectRepoChanged;

  /// No description provided for @scmInspectFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the review.'**
  String get scmInspectFailed;

  /// No description provided for @scmPhonePatchLines.
  ///
  /// In en, this message translates to:
  /// **'Select lines'**
  String get scmPhonePatchLines;

  /// No description provided for @scmPhoneStageLines.
  ///
  /// In en, this message translates to:
  /// **'Stage selected lines'**
  String get scmPhoneStageLines;

  /// No description provided for @scmPhoneUnstageLines.
  ///
  /// In en, this message translates to:
  /// **'Unstage selected lines'**
  String get scmPhoneUnstageLines;

  /// No description provided for @scmPhonePreview.
  ///
  /// In en, this message translates to:
  /// **'Preview'**
  String get scmPhonePreview;

  /// No description provided for @scmPhonePreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Patch preview'**
  String get scmPhonePreviewTitle;

  /// No description provided for @scmPhonePreviewFailed.
  ///
  /// In en, this message translates to:
  /// **'This selection cannot be applied line by line. Select whole blocks instead.'**
  String get scmPhonePreviewFailed;

  /// No description provided for @scmPhoneSelectedLines.
  ///
  /// In en, this message translates to:
  /// **'Selected lines'**
  String get scmPhoneSelectedLines;

  /// No description provided for @scmPhoneConfirmStageLines.
  ///
  /// In en, this message translates to:
  /// **'Stage the selected lines of this file?'**
  String get scmPhoneConfirmStageLines;

  /// No description provided for @scmPhoneConfirmUnstageLines.
  ///
  /// In en, this message translates to:
  /// **'Unstage the selected lines of this file?'**
  String get scmPhoneConfirmUnstageLines;

  /// No description provided for @scmPhonePatchStale.
  ///
  /// In en, this message translates to:
  /// **'Selection expired. The diff was reloaded — select the lines again.'**
  String get scmPhonePatchStale;

  /// No description provided for @scmPhonePatchApplied.
  ///
  /// In en, this message translates to:
  /// **'Selected lines applied.'**
  String get scmPhonePatchApplied;

  /// No description provided for @scmPhonePatchUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This file cannot be staged line by line.'**
  String get scmPhonePatchUnsupported;

  /// No description provided for @scmPhonePatchEmpty.
  ///
  /// In en, this message translates to:
  /// **'No selectable changes in this file.'**
  String get scmPhonePatchEmpty;

  /// No description provided for @scmPhoneNoLines.
  ///
  /// In en, this message translates to:
  /// **'Select at least one line.'**
  String get scmPhoneNoLines;

  /// No description provided for @scmPhoneTooManyLines.
  ///
  /// In en, this message translates to:
  /// **'Too many lines selected.'**
  String get scmPhoneTooManyLines;

  /// No description provided for @scmPrTitle.
  ///
  /// In en, this message translates to:
  /// **'GitHub pull requests'**
  String get scmPrTitle;

  /// No description provided for @scmPrRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get scmPrRefresh;

  /// No description provided for @scmPrClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmPrClose;

  /// No description provided for @scmPrRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get scmPrRetry;

  /// No description provided for @scmPrCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmPrCancel;

  /// No description provided for @scmPrLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load pull requests'**
  String get scmPrLoadFailed;

  /// No description provided for @scmPrEmpty.
  ///
  /// In en, this message translates to:
  /// **'No open pull requests'**
  String get scmPrEmpty;

  /// No description provided for @scmPrRepoLabel.
  ///
  /// In en, this message translates to:
  /// **'Repository'**
  String get scmPrRepoLabel;

  /// No description provided for @scmPrBaseBranch.
  ///
  /// In en, this message translates to:
  /// **'Base branch'**
  String get scmPrBaseBranch;

  /// No description provided for @scmPrHeadBranch.
  ///
  /// In en, this message translates to:
  /// **'Head branch'**
  String get scmPrHeadBranch;

  /// No description provided for @scmPrHeadCommit.
  ///
  /// In en, this message translates to:
  /// **'Head commit'**
  String get scmPrHeadCommit;

  /// No description provided for @scmPrTitleLabel.
  ///
  /// In en, this message translates to:
  /// **'Title'**
  String get scmPrTitleLabel;

  /// No description provided for @scmPrBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Description'**
  String get scmPrBodyLabel;

  /// No description provided for @scmPrDraft.
  ///
  /// In en, this message translates to:
  /// **'Draft'**
  String get scmPrDraft;

  /// No description provided for @scmPrCreate.
  ///
  /// In en, this message translates to:
  /// **'Create pull request'**
  String get scmPrCreate;

  /// No description provided for @scmPrCreateConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Create pull request?'**
  String get scmPrCreateConfirmTitle;

  /// No description provided for @scmPrCreateConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'A pull request will be created on GitHub for this repository.'**
  String get scmPrCreateConfirmBody;

  /// No description provided for @scmPrCreateSubmit.
  ///
  /// In en, this message translates to:
  /// **'Create'**
  String get scmPrCreateSubmit;

  /// No description provided for @scmPrSelectHint.
  ///
  /// In en, this message translates to:
  /// **'Select a pull request to view its details'**
  String get scmPrSelectHint;

  /// No description provided for @scmPrLoadingDetail.
  ///
  /// In en, this message translates to:
  /// **'Loading pull request…'**
  String get scmPrLoadingDetail;

  /// No description provided for @scmPrDiff.
  ///
  /// In en, this message translates to:
  /// **'Diff'**
  String get scmPrDiff;

  /// No description provided for @scmPrDiffEmpty.
  ///
  /// In en, this message translates to:
  /// **'No diff available'**
  String get scmPrDiffEmpty;

  /// No description provided for @scmPrAuthor.
  ///
  /// In en, this message translates to:
  /// **'Author'**
  String get scmPrAuthor;

  /// No description provided for @scmPrStateOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get scmPrStateOpen;

  /// No description provided for @scmPrChanges.
  ///
  /// In en, this message translates to:
  /// **'Changed files'**
  String get scmPrChanges;

  /// No description provided for @scmPrReviewComment.
  ///
  /// In en, this message translates to:
  /// **'Comment'**
  String get scmPrReviewComment;

  /// No description provided for @scmPrReviewApprove.
  ///
  /// In en, this message translates to:
  /// **'Approve'**
  String get scmPrReviewApprove;

  /// No description provided for @scmPrReviewRequestChanges.
  ///
  /// In en, this message translates to:
  /// **'Request changes'**
  String get scmPrReviewRequestChanges;

  /// No description provided for @scmPrReviewBodyLabel.
  ///
  /// In en, this message translates to:
  /// **'Review comment'**
  String get scmPrReviewBodyLabel;

  /// No description provided for @scmPrReviewConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Submit review for'**
  String get scmPrReviewConfirmTitle;

  /// No description provided for @scmPrReviewConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The review will be posted to GitHub.'**
  String get scmPrReviewConfirmBody;

  /// No description provided for @scmPrMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge'**
  String get scmPrMerge;

  /// No description provided for @scmPrMergeConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Merge pull request'**
  String get scmPrMergeConfirmTitle;

  /// No description provided for @scmPrMergeConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'The pull request will be merged on GitHub at the shown head commit.'**
  String get scmPrMergeConfirmBody;

  /// No description provided for @scmPrMergeMethod.
  ///
  /// In en, this message translates to:
  /// **'Merge method'**
  String get scmPrMergeMethod;

  /// No description provided for @scmPrMergeMethodMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge commit'**
  String get scmPrMergeMethodMerge;

  /// No description provided for @scmPrMergeMethodSquash.
  ///
  /// In en, this message translates to:
  /// **'Squash'**
  String get scmPrMergeMethodSquash;

  /// No description provided for @scmPrMergeMethodRebase.
  ///
  /// In en, this message translates to:
  /// **'Rebase'**
  String get scmPrMergeMethodRebase;

  /// No description provided for @scmPrStale.
  ///
  /// In en, this message translates to:
  /// **'The repository or pull request changed. Reloaded.'**
  String get scmPrStale;

  /// No description provided for @scmPrActionFailed.
  ///
  /// In en, this message translates to:
  /// **'The GitHub request failed'**
  String get scmPrActionFailed;

  /// No description provided for @scmPrErrInvalidRoot.
  ///
  /// In en, this message translates to:
  /// **'No repository is open'**
  String get scmPrErrInvalidRoot;

  /// No description provided for @scmPrErrNotRepository.
  ///
  /// In en, this message translates to:
  /// **'This folder is not a git repository'**
  String get scmPrErrNotRepository;

  /// No description provided for @scmPrErrGhUnavailable.
  ///
  /// In en, this message translates to:
  /// **'GitHub CLI (gh) is not installed'**
  String get scmPrErrGhUnavailable;

  /// No description provided for @scmPrErrNoGithubRepo.
  ///
  /// In en, this message translates to:
  /// **'This repository has no GitHub remote'**
  String get scmPrErrNoGithubRepo;

  /// No description provided for @scmPrErrInvalidNumber.
  ///
  /// In en, this message translates to:
  /// **'Invalid pull request number'**
  String get scmPrErrInvalidNumber;

  /// No description provided for @scmPrErrInvalidBranch.
  ///
  /// In en, this message translates to:
  /// **'Invalid branch selection'**
  String get scmPrErrInvalidBranch;

  /// No description provided for @scmPrErrNotPushed.
  ///
  /// In en, this message translates to:
  /// **'That branch has not been pushed yet'**
  String get scmPrErrNotPushed;

  /// No description provided for @scmPrErrNoBranch.
  ///
  /// In en, this message translates to:
  /// **'Select a branch'**
  String get scmPrErrNoBranch;

  /// No description provided for @scmPrErrSameBranch.
  ///
  /// In en, this message translates to:
  /// **'Base and head branches must differ'**
  String get scmPrErrSameBranch;

  /// No description provided for @scmPrErrTitleRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a title'**
  String get scmPrErrTitleRequired;

  /// No description provided for @scmPrErrReviewBodyRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a review comment'**
  String get scmPrErrReviewBodyRequired;

  /// No description provided for @scmPrErrPrNotOpen.
  ///
  /// In en, this message translates to:
  /// **'The pull request is no longer open'**
  String get scmPrErrPrNotOpen;

  /// No description provided for @scmPrErrInvalidHeadOid.
  ///
  /// In en, this message translates to:
  /// **'The head commit is unknown'**
  String get scmPrErrInvalidHeadOid;

  /// No description provided for @scmRevisionTitle.
  ///
  /// In en, this message translates to:
  /// **'Cherry-pick or revert'**
  String get scmRevisionTitle;

  /// No description provided for @scmRevisionPick.
  ///
  /// In en, this message translates to:
  /// **'Cherry-pick'**
  String get scmRevisionPick;

  /// No description provided for @scmRevisionRevert.
  ///
  /// In en, this message translates to:
  /// **'Revert'**
  String get scmRevisionRevert;

  /// No description provided for @scmRevisionSearch.
  ///
  /// In en, this message translates to:
  /// **'Search by branch, SHA, author or subject'**
  String get scmRevisionSearch;

  /// No description provided for @scmRevisionRecent.
  ///
  /// In en, this message translates to:
  /// **'Latest 30 commits per local branch. Select a commit to preview the operation.'**
  String get scmRevisionRecent;

  /// No description provided for @scmRevisionEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching commits.'**
  String get scmRevisionEmpty;

  /// No description provided for @scmRevisionTarget.
  ///
  /// In en, this message translates to:
  /// **'Destination'**
  String get scmRevisionTarget;

  /// No description provided for @scmRevisionSelected.
  ///
  /// In en, this message translates to:
  /// **'Selected commit'**
  String get scmRevisionSelected;

  /// No description provided for @scmRevisionMerge.
  ///
  /// In en, this message translates to:
  /// **'Merge commits are unsupported.'**
  String get scmRevisionMerge;

  /// No description provided for @scmRevisionDirty.
  ///
  /// In en, this message translates to:
  /// **'Commit or stash all changes, including untracked files, then refresh.'**
  String get scmRevisionDirty;

  /// No description provided for @scmRevisionBlocked.
  ///
  /// In en, this message translates to:
  /// **'Another Git operation or a multi-commit sequence is active. Finish it in the terminal, then refresh.'**
  String get scmRevisionBlocked;

  /// No description provided for @scmRevisionInvalid.
  ///
  /// In en, this message translates to:
  /// **'The commit is unavailable or its full SHA is invalid.'**
  String get scmRevisionInvalid;

  /// No description provided for @scmRevisionStale.
  ///
  /// In en, this message translates to:
  /// **'Repository or changes have moved. Refresh and review the operation again.'**
  String get scmRevisionStale;

  /// No description provided for @scmRevisionFailed.
  ///
  /// In en, this message translates to:
  /// **'Git could not complete the operation. Check repository status before trying again.'**
  String get scmRevisionFailed;

  /// No description provided for @scmRevisionSuccess.
  ///
  /// In en, this message translates to:
  /// **'Operation completed.'**
  String get scmRevisionSuccess;

  /// No description provided for @scmRevisionPending.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get scmRevisionPending;

  /// No description provided for @scmRevisionConflicts.
  ///
  /// In en, this message translates to:
  /// **'Resolve conflicts and stage the resolved files, then refresh to continue.'**
  String get scmRevisionConflicts;

  /// No description provided for @scmRevisionStage.
  ///
  /// In en, this message translates to:
  /// **'Continuing requires staged changes and no unstaged or untracked files. Check the index and refresh. Handle an empty result in the terminal.'**
  String get scmRevisionStage;

  /// No description provided for @scmRevisionResume.
  ///
  /// In en, this message translates to:
  /// **'Continue'**
  String get scmRevisionResume;

  /// No description provided for @scmRevisionAbort.
  ///
  /// In en, this message translates to:
  /// **'Abort'**
  String get scmRevisionAbort;

  /// No description provided for @scmRevisionPickEffect.
  ///
  /// In en, this message translates to:
  /// **'Apply the selected changes on top of the destination HEAD as a new commit. Conflicts may pause the operation.'**
  String get scmRevisionPickEffect;

  /// No description provided for @scmRevisionRevertEffect.
  ///
  /// In en, this message translates to:
  /// **'Create a new commit that reverses the selected changes. The original commit stays in history. Conflicts may pause the operation.'**
  String get scmRevisionRevertEffect;

  /// No description provided for @scmRevisionResumeEffect.
  ///
  /// In en, this message translates to:
  /// **'Finish this operation and commit all staged changes, including any unrelated edits, with the prepared Git message.'**
  String get scmRevisionResumeEffect;

  /// No description provided for @scmRevisionAbortEffect.
  ///
  /// In en, this message translates to:
  /// **'Return to the state before this operation. Git may discard staged changes, conflict resolutions and edits made during the operation. Save any work you need first.'**
  String get scmRevisionAbortEffect;

  /// No description provided for @scmRevisionImpact.
  ///
  /// In en, this message translates to:
  /// **'Changes to review'**
  String get scmRevisionImpact;

  /// No description provided for @scmRevisionNoDiff.
  ///
  /// In en, this message translates to:
  /// **'No file differences to show.'**
  String get scmRevisionNoDiff;

  /// No description provided for @scmRevisionConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm and run'**
  String get scmRevisionConfirm;

  /// No description provided for @scmRevisionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get scmRevisionBack;

  /// No description provided for @scmRevisionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmRevisionClose;

  /// No description provided for @scmRevisionRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get scmRevisionRefresh;

  /// No description provided for @scmStashTitle.
  ///
  /// In en, this message translates to:
  /// **'Git Stash'**
  String get scmStashTitle;

  /// No description provided for @scmStashRefresh.
  ///
  /// In en, this message translates to:
  /// **'Refresh stashes and changes'**
  String get scmStashRefresh;

  /// No description provided for @scmStashClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmStashClose;

  /// No description provided for @scmStashBack.
  ///
  /// In en, this message translates to:
  /// **'Back to stashes'**
  String get scmStashBack;

  /// No description provided for @scmStashEmpty.
  ///
  /// In en, this message translates to:
  /// **'No stashes in this repository'**
  String get scmStashEmpty;

  /// No description provided for @scmStashDiff.
  ///
  /// In en, this message translates to:
  /// **'View diff'**
  String get scmStashDiff;

  /// No description provided for @scmStashEmptyDiff.
  ///
  /// In en, this message translates to:
  /// **'No file differences to show'**
  String get scmStashEmptyDiff;

  /// No description provided for @scmStashMessage.
  ///
  /// In en, this message translates to:
  /// **'Stash message (optional)'**
  String get scmStashMessage;

  /// No description provided for @scmStashUntracked.
  ///
  /// In en, this message translates to:
  /// **'Include untracked files'**
  String get scmStashUntracked;

  /// No description provided for @scmStashTrackedOnly.
  ///
  /// In en, this message translates to:
  /// **'Leave untracked files in place'**
  String get scmStashTrackedOnly;

  /// No description provided for @scmStashSave.
  ///
  /// In en, this message translates to:
  /// **'Save stash'**
  String get scmStashSave;

  /// No description provided for @scmStashApply.
  ///
  /// In en, this message translates to:
  /// **'Apply'**
  String get scmStashApply;

  /// No description provided for @scmStashPop.
  ///
  /// In en, this message translates to:
  /// **'Pop'**
  String get scmStashPop;

  /// No description provided for @scmStashDrop.
  ///
  /// In en, this message translates to:
  /// **'Delete stash'**
  String get scmStashDrop;

  /// No description provided for @scmStashCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmStashCancel;

  /// No description provided for @scmStashSaveWarning.
  ///
  /// In en, this message translates to:
  /// **'Git will save staged and unstaged changes and remove the saved changes from this working tree. Included untracked files will also be removed. Ignored files stay in place.'**
  String get scmStashSaveWarning;

  /// No description provided for @scmStashApplyWarning.
  ///
  /// In en, this message translates to:
  /// **'Merge these changes into the current working tree and keep the stash. Conflicts may require manual resolution.'**
  String get scmStashApplyWarning;

  /// No description provided for @scmStashPopWarning.
  ///
  /// In en, this message translates to:
  /// **'Merge these changes into the current working tree, then delete the stash on success. If conflicts occur, Git keeps the stash and may leave partial changes.'**
  String get scmStashPopWarning;

  /// No description provided for @scmStashDropWarning.
  ///
  /// In en, this message translates to:
  /// **'Permanently delete this stash without applying it? Its saved changes may be lost. This cannot be undone here.'**
  String get scmStashDropWarning;

  /// No description provided for @scmStashStaged.
  ///
  /// In en, this message translates to:
  /// **'Staged'**
  String get scmStashStaged;

  /// No description provided for @scmStashUnstaged.
  ///
  /// In en, this message translates to:
  /// **'Unstaged tracked files'**
  String get scmStashUnstaged;

  /// No description provided for @scmStashNewFiles.
  ///
  /// In en, this message translates to:
  /// **'Untracked'**
  String get scmStashNewFiles;

  /// No description provided for @scmStashDetached.
  ///
  /// In en, this message translates to:
  /// **'Detached HEAD'**
  String get scmStashDetached;

  /// No description provided for @scmStashFailed.
  ///
  /// In en, this message translates to:
  /// **'Git could not complete the operation. Check the repository and refresh before continuing.'**
  String get scmStashFailed;

  /// No description provided for @scmStashStale.
  ///
  /// In en, this message translates to:
  /// **'The repository, changes or stash list changed. Review the current state before continuing.'**
  String get scmStashStale;

  /// No description provided for @scmStashConflicts.
  ///
  /// In en, this message translates to:
  /// **'Resolve working tree conflicts and refresh before continuing.'**
  String get scmStashConflicts;

  /// No description provided for @scmStashNothing.
  ///
  /// In en, this message translates to:
  /// **'No changes to stash with these options.'**
  String get scmStashNothing;

  /// No description provided for @scmStashInvalidMessage.
  ///
  /// In en, this message translates to:
  /// **'Use a shorter, single-line message without control characters.'**
  String get scmStashInvalidMessage;

  /// No description provided for @scmStashApplyFailed.
  ///
  /// In en, this message translates to:
  /// **'Apply did not finish. The stash was kept. Check for conflicts and partial changes before continuing.'**
  String get scmStashApplyFailed;

  /// No description provided for @scmStashKept.
  ///
  /// In en, this message translates to:
  /// **'Applied changes, but deletion was not confirmed. Check the stash list before applying again.'**
  String get scmStashKept;

  /// No description provided for @scmStashSaved.
  ///
  /// In en, this message translates to:
  /// **'Stash saved'**
  String get scmStashSaved;

  /// No description provided for @scmStashApplied.
  ///
  /// In en, this message translates to:
  /// **'Changes applied and stash kept'**
  String get scmStashApplied;

  /// No description provided for @scmStashPopped.
  ///
  /// In en, this message translates to:
  /// **'Changes applied and stash deleted'**
  String get scmStashPopped;

  /// No description provided for @scmStashDropped.
  ///
  /// In en, this message translates to:
  /// **'Stash deleted'**
  String get scmStashDropped;

  /// No description provided for @scmConflictTitle.
  ///
  /// In en, this message translates to:
  /// **'Resolve merge conflicts'**
  String get scmConflictTitle;

  /// No description provided for @scmConflictReload.
  ///
  /// In en, this message translates to:
  /// **'Reload conflicts'**
  String get scmConflictReload;

  /// No description provided for @scmConflictClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get scmConflictClose;

  /// No description provided for @scmConflictNone.
  ///
  /// In en, this message translates to:
  /// **'No unmerged files remain.'**
  String get scmConflictNone;

  /// No description provided for @scmConflictUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Use the terminal for this conflict. The editor supports local three-way text conflicts at the same path. Check for renames, deletions, links or custom merge rules.'**
  String get scmConflictUnsupported;

  /// No description provided for @scmConflictInvalid.
  ///
  /// In en, this message translates to:
  /// **'Only UTF-8 text up to 512 KiB is supported. Check for binary content or use the terminal.'**
  String get scmConflictInvalid;

  /// No description provided for @scmConflictStale.
  ///
  /// In en, this message translates to:
  /// **'Could not safely save. Check the repository, file and index, then reload. Copy any edits you want to keep first.'**
  String get scmConflictStale;

  /// No description provided for @scmConflictUnverified.
  ///
  /// In en, this message translates to:
  /// **'The result was written but staging could not be verified. Check the file and Git status in the terminal before continuing.'**
  String get scmConflictUnverified;

  /// No description provided for @scmConflictSaved.
  ///
  /// In en, this message translates to:
  /// **'Resolution saved and staged. No commit was created.'**
  String get scmConflictSaved;

  /// No description provided for @scmConflictResult.
  ///
  /// In en, this message translates to:
  /// **'Edit result'**
  String get scmConflictResult;

  /// No description provided for @scmConflictWorking.
  ///
  /// In en, this message translates to:
  /// **'Original working file'**
  String get scmConflictWorking;

  /// No description provided for @scmConflictBase.
  ///
  /// In en, this message translates to:
  /// **'Base'**
  String get scmConflictBase;

  /// No description provided for @scmConflictOurs.
  ///
  /// In en, this message translates to:
  /// **'Current (ours)'**
  String get scmConflictOurs;

  /// No description provided for @scmConflictTheirs.
  ///
  /// In en, this message translates to:
  /// **'Incoming (theirs)'**
  String get scmConflictTheirs;

  /// No description provided for @scmConflictBlock.
  ///
  /// In en, this message translates to:
  /// **'Conflict'**
  String get scmConflictBlock;

  /// No description provided for @scmConflictPrevious.
  ///
  /// In en, this message translates to:
  /// **'Previous conflict'**
  String get scmConflictPrevious;

  /// No description provided for @scmConflictNext.
  ///
  /// In en, this message translates to:
  /// **'Next conflict'**
  String get scmConflictNext;

  /// No description provided for @scmConflictTakeOurs.
  ///
  /// In en, this message translates to:
  /// **'Keep current'**
  String get scmConflictTakeOurs;

  /// No description provided for @scmConflictTakeTheirs.
  ///
  /// In en, this message translates to:
  /// **'Take incoming'**
  String get scmConflictTakeTheirs;

  /// No description provided for @scmConflictTakeBoth.
  ///
  /// In en, this message translates to:
  /// **'Keep both'**
  String get scmConflictTakeBoth;

  /// No description provided for @scmConflictManual.
  ///
  /// In en, this message translates to:
  /// **'Type the resolved text here'**
  String get scmConflictManual;

  /// No description provided for @scmConflictMarkers.
  ///
  /// In en, this message translates to:
  /// **'Choose a side for each conflict or edit the result to remove all conflict markers.'**
  String get scmConflictMarkers;

  /// No description provided for @scmConflictReady.
  ///
  /// In en, this message translates to:
  /// **'No conflict markers found. Review the result before saving.'**
  String get scmConflictReady;

  /// No description provided for @scmConflictPreview.
  ///
  /// In en, this message translates to:
  /// **'Preview result'**
  String get scmConflictPreview;

  /// No description provided for @scmConflictConfirmHint.
  ///
  /// In en, this message translates to:
  /// **'Replace this working file and stage it as resolved? This will not create a commit.'**
  String get scmConflictConfirmHint;

  /// No description provided for @scmConflictConfirm.
  ///
  /// In en, this message translates to:
  /// **'Save and stage'**
  String get scmConflictConfirm;

  /// No description provided for @scmConflictEmptyText.
  ///
  /// In en, this message translates to:
  /// **'(empty)'**
  String get scmConflictEmptyText;

  /// No description provided for @scmConflictEmptyWarning.
  ///
  /// In en, this message translates to:
  /// **'This will empty the file and stage it without committing. Continue?'**
  String get scmConflictEmptyWarning;

  /// No description provided for @scmConflictCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get scmConflictCancel;

  /// No description provided for @scmConflictDiscardTitle.
  ///
  /// In en, this message translates to:
  /// **'Discard your unsaved resolution?'**
  String get scmConflictDiscardTitle;

  /// No description provided for @scmConflictDiscard.
  ///
  /// In en, this message translates to:
  /// **'Discard edits'**
  String get scmConflictDiscard;

  /// No description provided for @scmRevisionDetached.
  ///
  /// In en, this message translates to:
  /// **'Detached HEAD'**
  String get scmRevisionDetached;

  /// No description provided for @scmRevisionRefreshFailed.
  ///
  /// In en, this message translates to:
  /// **'Git completed the operation, but the panel could not refresh. Check HEAD before starting another operation.'**
  String get scmRevisionRefreshFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'zh'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'zh':
      return AppLocalizationsZh();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
