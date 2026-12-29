// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get copy => 'copy';

  @override
  String get settings => 'Settings';

  @override
  String get appBrandName => 'KiteTerm';

  @override
  String get settingsPageSubtitle =>
      'Manage KiteTerm appearance, sessions and connections.';

  @override
  String get layout => 'Layout';

  @override
  String get save => 'Save';

  @override
  String get ok => 'OK';

  @override
  String get layoutPageSubtitle =>
      'Structure controls are global and apply across teams.';

  @override
  String get right => 'Right';

  @override
  String get bottom => 'Bottom';

  @override
  String get rightTools => 'Right Tools';

  @override
  String get rightToolsPanelVisible => 'Show tools panel';

  @override
  String get rightToolsPanelHidden => 'Hide tools panel';

  @override
  String get sidebarPanelVisible => 'Show sidebar';

  @override
  String get sidebarPanelHidden => 'Hide sidebar';

  @override
  String get stacked => 'Stacked';

  @override
  String get tabs => 'Tabs';

  @override
  String get regionVisibility => 'Region Visibility';

  @override
  String get visibilityFileTreeHint =>
      'Show the workspace file tree for quick navigation.';

  @override
  String get visibilityGitHint =>
      'Show the source control panel for the current repository.';

  @override
  String get visibilitySearchHint =>
      'Show the search tool in the right tools panel.';

  @override
  String get searchInFilesLabel => 'Search';

  @override
  String get searchQueryPlaceholder => 'Search';

  @override
  String get searchCollapseAllTooltip => 'Collapse all';

  @override
  String get searchExpandAllTooltip => 'Expand all';

  @override
  String get searchRerunTooltip => 'Search again';

  @override
  String get searchCaseSensitiveTooltip => 'Match Case';

  @override
  String get searchWholeWordTooltip => 'Match Whole Word';

  @override
  String get searchUseRegexTooltip => 'Use Regular Expression';

  @override
  String get searchIncludePlaceholder => 'Include (glob, e.g. *.dart)';

  @override
  String get searchExcludePlaceholder => 'Exclude (glob, e.g. build/**)';

  @override
  String searchResultsSummary(int count, int files) {
    return '$count results in $files files';
  }

  @override
  String get searchTruncated => 'Results truncated — refine the query';

  @override
  String get searchNoResults => 'No results';

  @override
  String get searchScanning => 'Searching…';

  @override
  String get searchCancelButton => 'Cancel search';

  @override
  String get searchInvalidRegex => 'Invalid regular expression';

  @override
  String get searchBuiltinEngineNotice =>
      'ripgrep not found — using the built-in scan (slower)';

  @override
  String get themeModeTitle => 'Theme mode';

  @override
  String get themeModeDescription =>
      'Light, dark, or match the operating system appearance.';

  @override
  String get lightThemeTitle => 'Light theme';

  @override
  String get lightThemeDescription =>
      'Color theme used in light mode — interface, terminal, and file browser all follow it.';

  @override
  String get darkThemeTitle => 'Dark theme';

  @override
  String get darkThemeDescription =>
      'Color theme used in dark mode — interface, terminal, and file browser all follow it.';

  @override
  String get colorThemeDialogTitle => 'Color theme';

  @override
  String get colorThemeGroupLight => 'Light themes';

  @override
  String get colorThemeGroupDark => 'Dark themes';

  @override
  String get colorThemeGroupImported => 'Imported';

  @override
  String get themeVariantLight => 'Light';

  @override
  String get themeVariantDark => 'Dark';

  @override
  String get uiFontSizeTitle => 'Interface font size';

  @override
  String get uiFontSizeDescription =>
      'UI text size in pixels. Icons and controls follow; spacing and the whole-UI zoom are separate.';

  @override
  String get fontUiTitle => 'Interface font';

  @override
  String get fontSizePxSuffix => 'px';

  @override
  String get fontUiDescription =>
      'UI text. System follows the OS default. Takes effect after restart.';

  @override
  String get fontMonoTitle => 'Monospace font';

  @override
  String get fontMonoDescription =>
      'Terminal, editor, and diffs. Takes effect after restart.';

  @override
  String get monoFontSizeTitle => 'Monospace font size';

  @override
  String get monoFontSizeDescription =>
      'Font size in pixels for terminal, editor, and diffs.';

  @override
  String get fontChangeAppliesOnRestart =>
      'Font saved. Restart KiteTerm to apply.';

  @override
  String get fontOptionSystem => 'System';

  @override
  String get fontOptionNotoSansSc => 'Noto Sans SC';

  @override
  String get fontOptionJetbrainsMono => 'JetBrains Mono';

  @override
  String get fontOptionUbuntuSansMono => 'Ubuntu Sans Mono';

  @override
  String get fontSearchHint => 'Search fonts';

  @override
  String get uiZoomTitle => 'Interface zoom';

  @override
  String get uiZoomDescription =>
      'Zoom the whole UI together — text, icons, and spacing. Standard is 100%.';

  @override
  String get uiZoomCompact => 'Small';

  @override
  String get uiZoomStandard => 'Standard';

  @override
  String get uiZoomComfortable => 'Large';

  @override
  String get uiZoomCustom => 'Custom';

  @override
  String get uiZoomCustomHint => '50–200';

  @override
  String get markdownOpenModeTitle => 'Open Markdown as';

  @override
  String get markdownOpenModeDescription =>
      'Default view when opening .md files in the editor. Remember lasts for this app session only.';

  @override
  String get markdownOpenModePreview => 'Preview';

  @override
  String get markdownOpenModeSource => 'Source';

  @override
  String get markdownOpenModeRemember => 'Remember last';

  @override
  String get markdownViewToggleSource => 'Source';

  @override
  String get markdownViewTogglePreview => 'Preview';

  @override
  String get editorPreviewTabsTitle => 'Editor preview tabs';

  @override
  String get editorPreviewTabsDescription =>
      'On: single-click opens reuse one preview tab. Off: every open gets its own tab.';

  @override
  String get editorWordWrap => 'Word Wrap';

  @override
  String get editorWordWrapTitle => 'Word wrap';

  @override
  String get editorWordWrapDescription =>
      'Soft-wrap long lines instead of horizontal scrolling.';

  @override
  String get editorAutoSaveTitle => 'Auto save';

  @override
  String get editorAutoSaveDescription =>
      'When dirty editor buffers save automatically.';

  @override
  String get editorAutoSaveOff => 'Off';

  @override
  String get editorAutoSaveAfterDelay => 'After delay';

  @override
  String get editorAutoSaveFocusChange => 'On tab switch';

  @override
  String get themePresetGraphite => 'Graphite';

  @override
  String get themePresetOcean => 'Ocean';

  @override
  String get themePresetViolet => 'Violet';

  @override
  String get themePresetAmber => 'Amber';

  @override
  String get themePresetForest => 'Forest';

  @override
  String get themePresetTerminal => 'Terminal';

  @override
  String get languageDescription =>
      'Language used for menus, buttons, and labels.';

  @override
  String get cancel => 'Cancel';

  @override
  String get close => 'Close';

  @override
  String get add => 'Add';

  @override
  String get delete => 'Delete';

  @override
  String get appearance => 'Appearance';

  @override
  String get appearanceGroupFonts => 'Fonts and sizes';

  @override
  String get appearanceGroupZoom => 'Display zoom';

  @override
  String get appearanceGroupLanguage => 'Language and region';

  @override
  String get appearanceGroupEditor => 'Editor behavior';

  @override
  String get workspaceEntryModeTitle => 'Startup view';

  @override
  String get workspaceEntryModeDescription =>
      'Where the app opens after launch.';

  @override
  String get workspaceEntryModeHome => 'Home';

  @override
  String get workspaceEntryModeLastWorkspace => 'Last workspace';

  @override
  String get theme => 'Theme';

  @override
  String get themeSystem => 'System';

  @override
  String get themeDark => 'Dark';

  @override
  String get themeLight => 'Light';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get fileTree => 'File Tree';

  @override
  String get sourceControl => 'Source Control';

  @override
  String get gitStagedChanges => 'Staged Changes';

  @override
  String get gitChanges => 'Changes';

  @override
  String get gitNoChanges => 'No changes';

  @override
  String get gitNotARepository => 'This folder is not a Git repository';

  @override
  String get gitDiff => 'Git diff';

  @override
  String get mirrorActionsTitle => 'Terminal actions';

  @override
  String get mirrorScrollToLatest => 'Scroll to latest';

  @override
  String mirrorActionChangedCount(int count) {
    return '$count changed';
  }

  @override
  String get gitNotInstalled =>
      'Git was not found. Install Git to use source control.';

  @override
  String get gitCommit => 'Commit';

  @override
  String gitCommitMessageHint(String branch) {
    return 'Message (commit to \"$branch\")';
  }

  @override
  String get gitStage => 'Stage changes';

  @override
  String get gitUnstage => 'Unstage changes';

  @override
  String get gitStageAll => 'Stage all changes';

  @override
  String get gitUnstageAll => 'Unstage all changes';

  @override
  String get gitStageFolder => 'Stage changes in folder';

  @override
  String get gitUnstageFolder => 'Unstage changes in folder';

  @override
  String get gitChangesViewModeTitle => 'Changes view';

  @override
  String get gitChangesViewModeDescription =>
      'How the Source Control panel lists changed files.';

  @override
  String get gitChangesViewModeTree => 'Tree';

  @override
  String get gitChangesViewModeFlat => 'Flat';

  @override
  String get gitViewModeTreeTooltip => 'Tree view';

  @override
  String get gitViewModeFlatTooltip => 'Flat list';

  @override
  String get scmGitTabTooltip => 'Git';

  @override
  String get scmSvnTabTooltip => 'SVN';

  @override
  String get treeExpandAllFolders => 'Expand all folders';

  @override
  String get treeCollapseAllFolders => 'Collapse all folders';

  @override
  String get gitDiscard => 'Discard changes';

  @override
  String get gitDiscardConfirmTitle => 'Discard changes?';

  @override
  String gitDiscardConfirmBody(String path) {
    return 'Discard all changes in $path? This cannot be undone.';
  }

  @override
  String get gitPush => 'Push';

  @override
  String get gitPull => 'Pull';

  @override
  String get gitRefresh => 'Refresh';

  @override
  String get gitSwitchBranch => 'Switch branch';

  @override
  String get gitCreateBranch => 'Create branch';

  @override
  String get gitNewBranchHint => 'New branch name';

  @override
  String gitError(String message) {
    return 'Git: $message';
  }

  @override
  String get svnNotInstalled =>
      'SVN was not found. Install a Subversion client to manage this working copy.';

  @override
  String get svnUpdate => 'Update from repository';

  @override
  String get svnRefresh => 'Refresh';

  @override
  String get svnCommit => 'Commit';

  @override
  String get svnCommitHint => 'Commit message';

  @override
  String get svnCommitNothingSelected => 'Nothing selected to commit';

  @override
  String svnSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get svnSelectAll => 'Select all changes';

  @override
  String get svnClearSelection => 'Clear selection';

  @override
  String get svnNoChanges => 'No changes';

  @override
  String get svnOpenDiff => 'Open diff';

  @override
  String get svnRevertTitle => 'Revert changes?';

  @override
  String get svnRevertAction => 'Revert';

  @override
  String svnRevertBody(int count) {
    return 'Revert local changes in $count file(s)? This cannot be undone.';
  }

  @override
  String get svnAdd => 'Add to version control';

  @override
  String svnExternals(int count) {
    return 'Externals ($count)';
  }

  @override
  String gitAheadBehind(int ahead, int behind) {
    return '↑$ahead ↓$behind';
  }

  @override
  String get filterFiles => 'Filter files';

  @override
  String get workspaces => 'Workspaces';

  @override
  String get newWorkspace => 'New Workspace';

  @override
  String get homeWorkspaceMainWindow => 'Workspace';

  @override
  String get windowControlMinimize => 'Minimize';

  @override
  String get windowControlMaximize => 'Maximize';

  @override
  String get windowControlRestore => 'Restore';

  @override
  String get windowControlClose => 'Close';

  @override
  String get windowControlAlwaysOnTop => 'Always on top';

  @override
  String get homeWorkspaceMyFavorites => 'My favorites';

  @override
  String get homeWorkspaceRecentVisits => 'Recent';

  @override
  String get homeWorkspaceAllWorkspaces => 'All workspaces';

  @override
  String get homeWorkspaceNoData => 'No data yet';

  @override
  String get homeWorkspaceRecentlyClosed => 'Recently closed';

  @override
  String get homeWorkspaceRecentlyClosedEmpty =>
      'No recently closed workspaces';

  @override
  String get homeWorkspaceSessionsLabel => 'sessions';

  @override
  String get homeWorkspaceEmptyWorkspaces => 'No workspaces in this team yet';

  @override
  String get homeWorkspaceEmptyWorkspacesHint =>
      'Create or import a workspace to get started';

  @override
  String get homeWorkspaceWorkspaceSort => 'Sort workspaces';

  @override
  String get homeWorkspaceWorkspaceSortRecentlyUpdated => 'Recently updated';

  @override
  String get homeWorkspaceWorkspaceSortNameAsc => 'Name (A–Z)';

  @override
  String get homeWorkspaceWorkspaceSortNameDesc => 'Name (Z–A)';

  @override
  String get homeWorkspaceWorkspaceSortCreatedDesc => 'Date created';

  @override
  String get homeWorkspaceWorkspaceSortSessionCountDesc => 'Session count';

  @override
  String get homeWorkspaceNewWorkspaceSubtitle =>
      'Choose a working directory and name your workspace.';

  @override
  String get homeWorkspaceNewWorkspaceDirectoryLabel => 'Workspace directory';

  @override
  String get homeWorkspaceNewWorkspaceChooseDirectory => 'Choose folder';

  @override
  String get homeWorkspaceNewWorkspaceDirectoryHint =>
      'No directory selected yet';

  @override
  String get homeWorkspaceNewWorkspaceNameHint => 'Defaults to the folder name';

  @override
  String get homeWorkspaceCreateWorkspace => 'Create workspace';

  @override
  String get homeWorkspaceCloseWorkspaceTitle => 'Close workspace?';

  @override
  String homeWorkspaceCloseWorkspaceMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Closing this tab will end $count running sessions in this workspace.',
      one: 'Closing this tab will end 1 running session in this workspace.',
    );
    return '$_temp0';
  }

  @override
  String get homeWorkspaceCloseWorkspaceConfirm => 'Close & end sessions';

  @override
  String get homeWorkspaceWorkspaceManagement => 'Workspace management';

  @override
  String get homeWorkspaceConversationsSection => 'Conversations';

  @override
  String get homeWorkspaceWorkspaceSettings => 'Workspace settings';

  @override
  String get homeWorkspaceWorkspaceSettingsBasicInfo => 'Basic information';

  @override
  String get homeWorkspaceWorkspaceId => 'Workspace ID';

  @override
  String get deleteWorkspaceSubtitle =>
      'Deletes this workspace and all conversations in it. This cannot be undone.';

  @override
  String get homeWorkspaceNewConversation => 'New Conversation';

  @override
  String get workbenchStripNewMenuTooltip => 'New';

  @override
  String get newTabTitle => 'New tab';

  @override
  String get newTabSearch => 'Search agents or terminal';

  @override
  String get newTabPlainShell => 'Plain terminal';

  @override
  String get newTabNoMatches => 'No matching options';

  @override
  String get newTabSaveFailed =>
      'Could not save the new tab preference. Your choice still applies this time.';

  @override
  String get homeWorkspaceOpenWorkspaceInNewTab => 'Open in new tab';

  @override
  String get homeWorkspaceFavoriteWorkspace => 'Favorite workspace';

  @override
  String get homeWorkspaceUnfavoriteWorkspace => 'Remove from favorites';

  @override
  String get homeWorkspaceRenameWorkspace => 'Rename workspace';

  @override
  String get homeWorkspaceCloneWorkspace => 'Clone workspace';

  @override
  String homeWorkspaceCloneWorkspaceDisplayName(Object name) {
    return '$name (copy)';
  }

  @override
  String homeWorkspaceCloneWorkspaceSuccess(Object name) {
    return 'Cloned \"$name\".';
  }

  @override
  String get homeWorkspaceCloneWorkspaceFailed => 'Could not clone workspace';

  @override
  String get create => 'Create';

  @override
  String get workspacePrimaryPathNotSelected => 'No primary directory selected';

  @override
  String get defaultNewChatSessionTitle => 'New Chat';

  @override
  String get sessionStarting => 'Starting session…';

  @override
  String get sessionRetryButton => 'Try again';

  @override
  String get copyFolderPath => 'Copy Folder Path';

  @override
  String pathCopied(String path) {
    return 'Path copied: $path';
  }

  @override
  String get addWorkspaceDirectory => 'Add directory';

  @override
  String get workspaceDisplayName => 'Display name';

  @override
  String get workspaceIcon => 'Icon';

  @override
  String get workspaceNavUngrouped => 'Ungrouped';

  @override
  String get workspaceNavNewGroup => 'New group';

  @override
  String get workspaceNavAgentWorking => 'Agent working';

  @override
  String get workspaceNavAgentWaiting => 'Waiting for your approval';

  @override
  String get workspaceNavAgentInterrupted => 'Turn interrupted';

  @override
  String get workspaceNavAgentDone => 'Turn finished';

  @override
  String get workspaceNavGroupNameHint => 'Group name';

  @override
  String get workspaceGroupRename => 'Rename group';

  @override
  String get workspaceGroupDelete => 'Delete group';

  @override
  String get workspaceGroupAccentColor => 'Group color';

  @override
  String get workspaceMoveToGroup => 'Move to group';

  @override
  String get workspaceRemoveFromGroup => 'Remove from group';

  @override
  String get workspaceDefaultTerminal => 'Default terminal';

  @override
  String get workspaceDefaultTerminalGlobal => 'Global default';

  @override
  String get workspaceAccentColor => 'Accent color';

  @override
  String get workspaceMoveUp => 'Move up';

  @override
  String get workspaceMoveDown => 'Move down';

  @override
  String get workspaceIconPickerTitle => 'Choose workspace icon';

  @override
  String get workspaceIconUseDefault => 'Use default';

  @override
  String get workspaceIconUpload => 'Upload icon';

  @override
  String get workspaceSessionCount => 'Sessions';

  @override
  String get workspaceCreatedAt => 'Created';

  @override
  String get workspaceUpdatedAt => 'Updated';

  @override
  String get workspaceDirectoryAlreadyAdded =>
      'This directory is already in the workspace.';

  @override
  String get workspaceQuickOpenScope => 'Quick-open search scope';

  @override
  String get workspaceQuickOpenScopeSubtitle =>
      'Ctrl+P indexes the workspace folders. Exclude large directories from the index, or restore subdirectories under an excluded one. Paths are relative to the workspace folder.';

  @override
  String get workspaceQuickOpenScopeExcludedTitle => 'Excluded directories';

  @override
  String get workspaceQuickOpenScopeExcludedHint =>
      'These directories never enter the quick-open index.';

  @override
  String get workspaceQuickOpenScopeIncludedTitle => 'Restored directories';

  @override
  String get workspaceQuickOpenScopeIncludedHint =>
      'Subdirectories under an excluded directory that stay searchable.';

  @override
  String get workspaceQuickOpenScopeEmpty => 'Nothing configured yet.';

  @override
  String get workspaceQuickOpenScopeAddPathHint =>
      'Relative path, e.g. common/convertor';

  @override
  String get workspaceQuickOpenScopeBrowse => 'Browse';

  @override
  String get workspaceQuickOpenScopeDuplicate =>
      'This directory is already in the list.';

  @override
  String get workspaceQuickOpenScopeOrphanInclude =>
      'Not under any excluded directory — this rule has no effect.';

  @override
  String get workspaceQuickOpenScopeIncludeMatchesExclude =>
      'Identical to an excluded directory — it stays excluded.';

  @override
  String get workspaceQuickOpenScopeOutsideRoot =>
      'The picked directory is outside the workspace folder.';

  @override
  String get workspaceQuickOpenScopeNoFolder =>
      'The workspace has no folder to browse.';

  @override
  String get workspaceQuickOpenScopeAutoSave => 'Changes save immediately.';

  @override
  String get workspaceQuickOpenScopeExport => 'Export';

  @override
  String get workspaceQuickOpenScopeImport => 'Import';

  @override
  String get workspaceQuickOpenScopeExportSuccess => 'Search scope exported.';

  @override
  String get workspaceQuickOpenScopeExportFailed =>
      'Couldn\'t export the search scope.';

  @override
  String get workspaceQuickOpenScopeImportSuccess => 'Search scope imported.';

  @override
  String get workspaceQuickOpenScopeImportInvalid =>
      'Not a valid search-scope file.';

  @override
  String workspaceQuickOpenScopeSaveFailed(String error) {
    return 'Couldn\'t save the search scope: $error';
  }

  @override
  String get remoteDirectoryBrowserTitle => 'Browse remote directory';

  @override
  String get remoteDirectoryBrowserUpOneLevel => 'Up one level';

  @override
  String get remoteDirectoryBrowserUseThisDirectory => 'Use this directory';

  @override
  String get remoteDirectoryBrowserTypePathLabel => 'Or type a path';

  @override
  String get remoteDirectoryBrowserTypePathHint => '~/work/workspace';

  @override
  String get remoteDirectoryBrowserUseTypedPath => 'Use path';

  @override
  String get remoteDirectoryBrowserError =>
      'Couldn\'t open the remote directory. You can still type a path below.';

  @override
  String get remoteDirectoryBrowserEmpty => 'No subdirectories here';

  @override
  String get fuzzyDirectoryPickerTitle => 'Choose a directory';

  @override
  String get fuzzyDirectoryPickerFilterHint => 'Fuzzy-search folders here';

  @override
  String get fuzzyDirectoryPickerNoMatch => 'No folders match';

  @override
  String get fuzzyDirectoryPickerError => 'Failed to list this directory';

  @override
  String get deleteWorkspace => 'Delete Workspace';

  @override
  String deleteWorkspaceConfirm(String name) {
    return 'Delete workspace \"$name\" and all its sessions? This cannot be undone.';
  }

  @override
  String get renameConversation => 'Rename conversation';

  @override
  String get deleteConversation => 'Delete conversation';

  @override
  String get pinConversation => 'Pin conversation';

  @override
  String get unpinConversation => 'Unpin conversation';

  @override
  String get renameConversationTitle => 'Rename Conversation';

  @override
  String get conversationName => 'Conversation name';

  @override
  String get renameTerminalTab => 'Rename terminal';

  @override
  String get renameTerminalTabTitle => 'Rename Terminal';

  @override
  String get terminalName => 'Terminal name';

  @override
  String get closeTab => 'Close';

  @override
  String get closeOtherTabs => 'Close Others';

  @override
  String get closeRightTabs => 'Close to the Right';

  @override
  String get session => 'Session';

  @override
  String get sessionPageSubtitle =>
      'Configure shell session launch, terminal behavior, and storage backend.';

  @override
  String get sshProfilesSettingsTitle => 'SSH servers';

  @override
  String get sshProfilesPageTitle => 'SSH remote hosts';

  @override
  String get sshProfilesPageSubtitle =>
      'Connect to existing machines over SSH for files, terminals, Git, and workspaces.';

  @override
  String get sshProfilesTargetsTitle => 'Targets';

  @override
  String get sshProfilesTargetsSubtitle =>
      'Add a remote host to connect from KiteTerm.';

  @override
  String get sshProfilesImport => 'Import';

  @override
  String get sshProfilesImportUnavailable =>
      'Import from ~/.ssh/config is not available yet.';

  @override
  String get sshProfilesAddTarget => 'Add target';

  @override
  String get sshProfilesEmpty => 'No SSH targets configured.';

  @override
  String get sshProfileStatusDisconnected => 'Disconnected';

  @override
  String get sshProfileStatusConnecting => 'Connecting…';

  @override
  String get sshProfileStatusConnected => 'Connected';

  @override
  String get sshProfileStatusError => 'Error';

  @override
  String get sshProfileStatusReconnecting => 'Reconnecting…';

  @override
  String get sshProfileStatusAuthFailed => 'Authentication failed';

  @override
  String get sshProfileTest => 'Test';

  @override
  String get sshProfileConnect => 'Connect';

  @override
  String get sshProfileDisconnect => 'Disconnect';

  @override
  String get sshProfileEdit => 'Edit';

  @override
  String get sshProfileDelete => 'Delete';

  @override
  String get sshProfileRefresh => 'Refresh';

  @override
  String get sshProfileTestSuccess => 'Connection successful';

  @override
  String get sshProfileTestFailedHostKey => 'Host key was not trusted';

  @override
  String get sshProfileTestFailedAuth => 'Authentication failed';

  @override
  String sshProfileTestFailedAborted(String detail) {
    return 'Connection closed before login: $detail';
  }

  @override
  String sshProfileTestFailedDetail(String detail) {
    return 'Connection test failed: $detail';
  }

  @override
  String sshProfileConnectSuccess(String host) {
    return 'Connected to $host';
  }

  @override
  String get sshHostKeyUnknownTitle => 'Verify SSH host key';

  @override
  String sshHostKeyUnknownBody(String host) {
    return 'KiteTerm has not seen $host before. Confirm the fingerprint matches this machine before trusting it.';
  }

  @override
  String get sshHostKeyMismatchTitle => 'SSH host key changed';

  @override
  String sshHostKeyMismatchBody(String host) {
    return 'The host key for $host does not match the one KiteTerm saved earlier. This can happen after a reinstall — or if someone is intercepting the connection.';
  }

  @override
  String get sshHostKeyFingerprintLabel => 'Fingerprint';

  @override
  String get sshHostKeyPreviousFingerprintLabel => 'Previously trusted';

  @override
  String sshHostKeyKeyTypeLabel(String keyType) {
    return 'Key type: $keyType';
  }

  @override
  String get sshHostKeyTrust => 'Trust and continue';

  @override
  String get sshHostKeyReplaceTrust => 'Replace and trust';

  @override
  String get sshProfileFormTitleNew => 'New SSH target';

  @override
  String get sshProfileFormTitleEdit => 'Edit SSH target';

  @override
  String get sshProfileFormLabel => 'Label';

  @override
  String get sshProfileFormLabelHint => 'My server';

  @override
  String get sshProfileFormHost => 'Host or alias';

  @override
  String get sshProfileFormHostHint => 'server, deploy@server:2222';

  @override
  String get sshProfileFormUsername => 'Username';

  @override
  String get sshProfileFormUsernameHint => 'deploy';

  @override
  String get sshProfileFormPort => 'Port';

  @override
  String get sshProfileFormPortInvalid => 'Port must be between 1 and 65535';

  @override
  String get sshProfileFormIdentityFile => 'Identity file';

  @override
  String get sshProfileFormIdentityFileHint => '~/.ssh/id_ed25519';

  @override
  String get sshProfileFormIdentityFileHelper =>
      'Optional. Reads the private key from disk when set.';

  @override
  String get sshProfileFormIdentityFileBrowse => 'Browse…';

  @override
  String get sshProfileFormIdentityFileMissing => 'Identity file not found';

  @override
  String get sshProfileFormPassphrase => 'Key passphrase';

  @override
  String get sshProfileFormPassphraseHint => 'Optional';

  @override
  String get sshProfileFormPassword => 'Password';

  @override
  String get sshProfileFormPasswordHint => 'Use when no identity file is set';

  @override
  String get sshProfileFormPasswordHintEdit =>
      'Leave empty to keep saved password';

  @override
  String get sshProfileFormPasswordHelper =>
      'Optional if an identity file is provided.';

  @override
  String get sshProfileFormCredentialRequired =>
      'Provide an identity file or password.';

  @override
  String get sshProfileFormFieldRequired => 'Required';

  @override
  String get sshProfileSelectorManage => 'Manage SSH servers…';

  @override
  String get sshDefaultWorkingDirectoryTitle => 'SSH default working directory';

  @override
  String get sshDefaultWorkingDirectorySubtitle =>
      'Remote working directory used when the SSH launch has no workspace path; leave empty to skip changing directory.';

  @override
  String get cliExecutablePathReset => 'Reset';

  @override
  String get terminalFind => 'Find in terminal';

  @override
  String get terminalFindNoResults => 'No results';

  @override
  String get terminalDropCrossMachineRejected =>
      'Can\'t drop a local file onto a remote terminal';

  @override
  String get editorSave => 'Save';

  @override
  String get editorCut => 'Cut';

  @override
  String get editorCopy => 'Copy';

  @override
  String get editorCopyAsAiContext => 'Copy as AI context';

  @override
  String get editorPaste => 'Paste';

  @override
  String get editorSelectAll => 'Select all';

  @override
  String get editorUndoEdit => 'Undo';

  @override
  String get editorRedoEdit => 'Redo';

  @override
  String get editorSendToAgent => 'Send to agent';

  @override
  String get editorCopyPathWithLines => 'Copy path with line numbers';

  @override
  String get agentReferenceSent => 'Reference sent to the active terminal';

  @override
  String get agentReferenceNoSession =>
      'No running session terminal in this workspace';

  @override
  String get agentReferenceNoRoot =>
      'This file is outside the workspace folders';

  @override
  String get agentReferenceCrossMachine =>
      'This file lives on a different machine than the terminal';

  @override
  String get editorRevertChanges => 'Revert changes';

  @override
  String get editorUnsavedChangesTitle => 'Unsaved changes';

  @override
  String editorUnsavedChangesDiscardMultiple(int count) {
    return 'Discard unsaved changes in $count file(s)?';
  }

  @override
  String get editorDiscard => 'Discard';

  @override
  String get editorNotReady => 'Editor not ready';

  @override
  String get editorGotoLineTitle => 'Go to Line';

  @override
  String get editorGotoSymbolTitle => 'Go to Symbol';

  @override
  String get editorGotoSymbolHint => 'Filter symbols…';

  @override
  String get editorGotoSymbolNone => 'No symbols found in this file.';

  @override
  String editorGotoLineRangeHint(int total) {
    return 'Enter a line number between 1 and $total';
  }

  @override
  String get editorGotoLineSubmit => 'Go';

  @override
  String get editorBinaryFileHint =>
      'Binary files open with the system default app.';

  @override
  String get editorFileNotFound => 'File not found';

  @override
  String get editorFileTooLarge =>
      'File is too large to edit in KiteTerm (max 2 MB).';

  @override
  String get editorImageTooLarge =>
      'Image is too large to preview in KiteTerm (max 25 MB).';

  @override
  String get editorImageDecodeFailed => 'Could not decode this image.';

  @override
  String get editorCouldNotReadFile => 'Could not read file';

  @override
  String get editorFileReadOnly => 'File is read-only';

  @override
  String get editorFindHint => 'Find';

  @override
  String get editorReplaceHint => 'Replace with';

  @override
  String get editorFindToggleReplace => 'Toggle replace';

  @override
  String get editorFindPrevious => 'Previous match';

  @override
  String get editorFindNext => 'Next match';

  @override
  String get editorFindClose => 'Close find';

  @override
  String get editorFindReplace => 'Replace';

  @override
  String get editorFindReplaceAll => 'Replace all';

  @override
  String get editorFindNoResults => 'No results';

  @override
  String get editorFindCaseSensitive => 'Match case';

  @override
  String get editorFindRegex => 'Regular expression';

  @override
  String editorSaveFailed(String error) {
    return 'Save failed: $error';
  }

  @override
  String get fileTreeRevealActiveFile => 'Reveal active file';

  @override
  String get fileTreeRevealInTree => 'Reveal in file tree';

  @override
  String get fileTreeRefresh => 'Refresh';

  @override
  String get fileTreeShowFilter => 'Show file filter';

  @override
  String get fileTreeHideFilter => 'Hide file filter';

  @override
  String get fileTreeRevealFailed => 'Cannot reveal this file in the file tree';

  @override
  String get fileTreeOpenWithSystemApp => 'Open with system app';

  @override
  String get fileTreeCopyPath => 'Copy path';

  @override
  String get fileTreeDeleteItemTitle => 'Delete';

  @override
  String fileTreeDeleteItemConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get fileTreeNewFile => 'New File';

  @override
  String get fileTreeNewFolder => 'New Folder';

  @override
  String get fileTreeCreateNameHint => 'Name';

  @override
  String get fileTreeCut => 'Cut';

  @override
  String get fileTreeCopy => 'Copy';

  @override
  String get fileTreePaste => 'Paste';

  @override
  String get fileTreeRename => 'Rename';

  @override
  String get fileTreeRenameTitle => 'Rename';

  @override
  String get fileTreeOpenInFileManager => 'Reveal in File Manager';

  @override
  String get fileTreeOpenInTerminal => 'Open in Terminal';

  @override
  String get fileTreeCopyRelativePath => 'Copy relative path';

  @override
  String get fileTabReloadFromDisk => 'Refresh from disk';

  @override
  String get editorShowBlameBarTitle => 'Blame bar';

  @override
  String get editorShowBlameBarDescription =>
      'Show the caret line\'s git blame in the workspace status bar (applies to all workspaces)';

  @override
  String get editorReloadOnTabActivateTitle => 'Reload on tab activation';

  @override
  String get editorReloadOnTabActivateDescription =>
      'Switching back to a file tab re-reads it from disk when it changed outside the app and has no unsaved edits. Files with unsaved edits are left alone.';

  @override
  String get blameNoHistory => 'No blame available for this line';

  @override
  String get blameNotCommittedYet => 'Not committed yet';

  @override
  String get blameUnknownAuthor => 'Unknown author';

  @override
  String get blameUnknownDate => 'unknown date';

  @override
  String blameLineSummary(String author, String ago, String subject) {
    return '$author ($ago), $subject';
  }

  @override
  String blameLineTooltip(
    String hash,
    String author,
    String email,
    String date,
  ) {
    return '$hash · $author <$email> · $date';
  }

  @override
  String blameTimeDaysAgo(int days) {
    return '$days d ago';
  }

  @override
  String blameTimeMonthsAgo(int months) {
    return '$months mo ago';
  }

  @override
  String blameTimeYearsAgo(int years) {
    return '$years y ago';
  }

  @override
  String get fileTabReloadDone => 'File refreshed';

  @override
  String get fileTabReloadFailed => 'Failed to refresh file';

  @override
  String get fileTabReloadDirtyTitle => 'Unsaved changes';

  @override
  String get fileTabReloadDirtyMessage =>
      'This file has unsaved changes. Refreshing from disk discards them.';

  @override
  String get fileTabReloadDiscard => 'Discard and refresh';

  @override
  String workspaceStatusBarChanges(int count) {
    return '$count changed files';
  }

  @override
  String workspaceStatusBarCaret(int line, int column) {
    return 'Ln $line, Col $column';
  }

  @override
  String get workspaceStatusBarUnsaved => 'Unsaved';

  @override
  String get workspaceStatusBarBlameLoading => 'Loading blame…';

  @override
  String get fileTreeSearchScope => 'Search scope';

  @override
  String get fileTreeSearchScopeExclude => 'Exclude from search scope';

  @override
  String get fileTreeSearchScopeInclude => 'Add to search scope';

  @override
  String get fileTreeSearchScopeRootNotAllowed =>
      'The workspace root itself can\'t be a search-scope rule.';

  @override
  String fileTreeSearchScopeExcluded(String path) {
    return 'Excluded from search scope: $path';
  }

  @override
  String fileTreeSearchScopeIncluded(String path) {
    return 'Added to search scope: $path';
  }

  @override
  String get fileTreePasteDone => 'Pasted';

  @override
  String get fileTreeFileCreated => 'File created';

  @override
  String get fileTreeFolderCreated => 'Folder created';

  @override
  String get fileTreeRenameDone => 'Renamed';

  @override
  String get fileTreeDeleteDone => 'Deleted';

  @override
  String get fileTreeInvalidName => 'Invalid name';

  @override
  String get fileTreeItemExists => 'An item with that name already exists';

  @override
  String get fileTreeSourceMissing => 'The copied item no longer exists';

  @override
  String get fileTreeInvalidPasteTarget => 'Cannot paste here';

  @override
  String get fileTreeOpenInTerminalFailed => 'Could not open a terminal';

  @override
  String get terminalOpenLink => 'Open link';

  @override
  String get terminalExportScrollback => 'Export scrollback…';

  @override
  String get terminalCopySelectHint => 'Shift+drag to copy';

  @override
  String get workspaceTerminalNoWorkingDirectory =>
      'Connect a session to open the shell terminal';

  @override
  String get workspaceTerminalNewSession => 'New terminal';

  @override
  String get workspaceTerminalNewSshSession => 'New SSH Session…';

  @override
  String get workspaceTerminalSettings => 'Settings';

  @override
  String get workspaceTerminalThemeClassicDark => 'Classic dark';

  @override
  String get workspaceTerminalThemeHighContrast => 'High contrast';

  @override
  String get workspaceTerminalSshConnectFailed =>
      'SSH profile not found or connection failed';

  @override
  String get workspaceToolsResolveFailed => 'Could not open workspace tools';

  @override
  String get workspaceToolsResolveFailedHint =>
      'Check that remote machines are reachable, then try again.';

  @override
  String get workspaceTerminalSplitRight => 'Split right';

  @override
  String get workspaceTerminalSplitDown => 'Split down';

  @override
  String get workspaceTerminalLayout => 'Layout';

  @override
  String get workspaceTerminalLayoutSingle => 'Single pane';

  @override
  String get workspaceTerminalLayoutColumns2 => '2 columns';

  @override
  String get workspaceTerminalLayoutColumns3 => '3 columns';

  @override
  String get workspaceTerminalLayoutGrid => '2×2 grid';

  @override
  String get workspaceTerminalLayoutMainStack => 'Main + stack';

  @override
  String get workspaceTerminalEqualize => 'Equalize panes';

  @override
  String get workspaceTerminalZoomPane => 'Zoom pane';

  @override
  String get workspaceTerminalUnzoomPane => 'Unzoom pane';

  @override
  String get workspaceTerminalClosePane => 'Close pane';

  @override
  String get workspaceTerminalClearScreen => 'Clear screen';

  @override
  String get workspaceTerminalSearch => 'Search';

  @override
  String get workspaceTerminalCommandLog => 'Command log';

  @override
  String get workspaceTerminalResumeSessions => 'Resume CLI session';

  @override
  String get workspaceTerminalResumeSessionsEmpty =>
      'No CLI sessions for this directory';

  @override
  String get agentCliFamilyClaude => 'Claude Code';

  @override
  String get agentCliFamilyQoder => 'Qoder';

  @override
  String get agentCliFamilyCodex => 'Codex';

  @override
  String get agentCliFamilyOpencode => 'OpenCode';

  @override
  String get agentCliFamilyOhMyPi => 'Oh My Pi';

  @override
  String get agentCliFamilyPi => 'Pi';

  @override
  String get agentCliSessionsAllAgents => 'All agents';

  @override
  String get commandLogTitle => 'Command log';

  @override
  String get commandLogRefresh => 'Refresh';

  @override
  String get commandLogOpenFolder => 'Open log folder';

  @override
  String get commandLogClose => 'Close';

  @override
  String get commandLogAllWorkspaces => 'All workspaces';

  @override
  String get commandLogAllSurfaces => 'All tabs';

  @override
  String get commandLogAllPanes => 'All panes';

  @override
  String get commandLogSearchHint => 'Search command or directory';

  @override
  String get commandLogClearFilters => 'Clear filters';

  @override
  String get commandLogColumnTime => 'Time';

  @override
  String get commandLogColumnWorkspace => 'Workspace';

  @override
  String get commandLogColumnSurface => 'Tab';

  @override
  String get commandLogColumnPane => 'Pane';

  @override
  String get commandLogColumnCommand => 'Command';

  @override
  String get commandLogColumnDirectory => 'Directory';

  @override
  String get commandLogColumnExitCode => 'Exit';

  @override
  String get commandLogColumnDuration => 'Duration';

  @override
  String get commandLogEmpty =>
      'No commands recorded yet. Commands are logged once the shell reports prompt markers (OSC 133).';

  @override
  String get commandLogNoMatches => 'No commands match the current filters';

  @override
  String commandLogEntryCount(int count) {
    return '$count entries';
  }

  @override
  String commandLogSkippedLines(int count) {
    return '$count unreadable lines skipped';
  }

  @override
  String get commandLogCopyCommand => 'Copy command';

  @override
  String get commandLogCopied => 'Command copied';

  @override
  String get commandLogInsertIntoPane => 'Insert into pane';

  @override
  String get commandLogRunInPane => 'Run in pane';

  @override
  String get commandHistoryTitle => 'Command history';

  @override
  String commandHistoryPaneTitle(String pane) {
    return 'Command history · Pane $pane';
  }

  @override
  String get commandHistorySearchHint => 'Search commands';

  @override
  String get commandHistoryHint => 'Enter = run, Shift+Enter = insert';

  @override
  String get commandHistoryEmpty =>
      'No command history found yet for this pane.';

  @override
  String get commandHistoryNoMatches => 'No commands match your search';

  @override
  String commandHistoryCount(int count) {
    return '$count commands';
  }

  @override
  String get commandHistoryCopy => 'Copy';

  @override
  String get commandHistoryCopied => 'Command copied';

  @override
  String get commandHistoryInsert => 'Insert';

  @override
  String get commandHistoryRun => 'Run';

  @override
  String get commandHistoryClose => 'Close';

  @override
  String get newPaneModeTitle => 'Default mode for new windows';

  @override
  String get newPaneModeDescription =>
      'What a new terminal window or split starts as. Terminal is a plain shell; chat runs an agent CLI and shows the session it writes as a conversation. Open windows are unaffected.';

  @override
  String get newPaneModeTerminal => 'Terminal';

  @override
  String get newPaneModeChat => 'Chat';

  @override
  String get chatAgentCommandTitle => 'Chat command';

  @override
  String get chatAgentCommandDescription =>
      'Use a CLI command or choose native chat with pi --mode rpc, codex app-server, claude --print --output-format stream-json, opencode acp or omp acp. Native chats use a separate shell.';

  @override
  String get hostSettingsSectionTitle => 'Desktop settings';

  @override
  String hostSettingsRowSubtitle(String url) {
    return '$url · new-window mode and chat command';
  }

  @override
  String get hostSettingsConnecting => 'Connecting to the desktop…';

  @override
  String get hostSettingsUnreachable =>
      'Cannot reach this desktop. Check that it is on the same network and pairing is enabled.';

  @override
  String get hostPaneDefaultsTitle => 'Desktop window defaults';

  @override
  String get hostPaneDefaultsModeDescription =>
      'What the desktop makes of a new window or split. Only affects windows opened afterwards.';

  @override
  String get hostPaneDefaultsCommandDescription =>
      'Typed into a chat window once it is up, run by its own shell, e.g. claude or bash -lc pi.';

  @override
  String get hostPaneDefaultsFootnote =>
      'These live on the desktop, and its own settings screen shows the same values. Open windows are unaffected.';

  @override
  String get hostPaneDefaultsSaved => 'Saved to the desktop';

  @override
  String get hostPaneDefaultsFailed =>
      'Could not save; reloaded the desktop\'s current values';

  @override
  String get terminalScrollbackLinesTitle => 'Terminal scrollback lines';

  @override
  String get terminalScrollbackLinesDescription =>
      'Maximum lines kept in each session terminal buffer';

  @override
  String get terminalLinkClickOpensInAppTitle => 'Open terminal links in app';

  @override
  String get terminalLinkClickOpensInAppDescription =>
      'Left-click links and file paths to open them in KiteTerm instead of the running program. Ctrl/Cmd-click always opens in app.';

  @override
  String terminalParkedSendPending(String content) {
    return 'Sent, awaiting receipt: $content';
  }

  @override
  String get terminalParkedSendDismiss => 'Dismiss';

  @override
  String get terminalMirrorTakeoverTitle => 'A phone is using this terminal';

  @override
  String terminalMirrorTakeoverHint(int cols, int rows) {
    return '$cols×$rows · this pane restores when the phone disconnects';
  }

  @override
  String get mailbox => 'Mailbox';

  @override
  String get openExistingSessionStartsTerminalTitle =>
      'Open existing sessions in terminal';

  @override
  String get openExistingSessionStartsTerminalDescription =>
      'When enabled, opening a saved session connects the terminal immediately. When off (default), open the Chat view first; send from Chat to start the terminal.';

  @override
  String get simpleModeDefaultFullAccessTitle =>
      'Simple mode default: full access';

  @override
  String get simpleModeDefaultFullAccessDescription =>
      'When enabled (default), new Simple-mode compose landing starts with full access permissions. Workspace chip choices still override and persist per workspace.';

  @override
  String get notifyOnSessionIdleTitle => 'Agent idle system notification';

  @override
  String get notifyOnSessionIdleDescription =>
      'When a terminal finishes a burst of output and goes idle (agent turn done), show an OS notification in addition to the in-app notification center.';

  @override
  String get notifyOnPtyIdleTitle => 'Notify on terminal output going quiet';

  @override
  String get notifyOnPtyIdleDescription =>
      'Off by default. For terminals whose agent reports nothing, guess a finished turn from PTY output falling quiet. It also fires for long commands like builds and test runs. Agents that report through the status hook notify exactly, without this.';

  @override
  String get barkPushSectionTitle => 'Phone push (Bark)';

  @override
  String get barkPushSectionSubtitle =>
      'Reaches your phone even when it is not connected to this desktop. Carries the workspace name and the tab title so several agents stay apart.';

  @override
  String get barkPushModeTitle => 'Push agent notices to Bark';

  @override
  String get barkPushModeDescription =>
      'Sends turn finished, waiting for permission, and interrupted.';

  @override
  String get barkPushMobileInputOnlyTitle => 'Only phone-typed turns';

  @override
  String get barkPushMobileInputOnlyDescription =>
      'Push only when the turn\'s last input was typed on a paired phone; desktop input means you are at the desk';

  @override
  String get barkPushModeOff => 'Off';

  @override
  String get barkPushScheduleTitle => 'Push schedule';

  @override
  String get barkPushScheduleDescription =>
      'Filter pushes by weekday and local time window. Filtered notices are dropped, not queued.';

  @override
  String get barkPushScheduleModeOff => 'Off';

  @override
  String get barkPushScheduleModeAllow => 'Allowlist';

  @override
  String get barkPushScheduleModeBlock => 'Blocklist';

  @override
  String get barkPushScheduleDaysLabel => 'Days';

  @override
  String get barkPushScheduleTimeLabel => 'Time window';

  @override
  String get barkPushScheduleStartTime => 'Start time';

  @override
  String get barkPushScheduleEndTime => 'End time';

  @override
  String get barkPushScheduleOvernightHint =>
      'The window runs past midnight, and the days are its start day.';

  @override
  String get barkPushModeDisconnected => 'Only when no phone is connected';

  @override
  String get barkPushModeAlways => 'Always';

  @override
  String get barkPushServerTitle => 'Bark server';

  @override
  String get barkPushServerDescription =>
      'Leave as the default unless you self-host. Origin only — no /push path.';

  @override
  String get barkPushDeviceKeyTitle => 'Device key';

  @override
  String get barkPushDeviceKeyDescription =>
      'From the Bark app\'s home screen. Stored in the system keychain, not in preferences.';

  @override
  String get barkPushTest => 'Send test';

  @override
  String get barkPushTestOk => 'Test push delivered.';

  @override
  String get barkPushTestFailed => 'Test push failed';

  @override
  String get barkPushTestTitle => 'KiteTerm';

  @override
  String get barkPushTestBody => 'Push channel works.';

  @override
  String get notifyWhileWatchingTitle => 'Notify even while watching';

  @override
  String get notifyWhileWatchingDescription =>
      'When enabled (default), notify even if the app is focused and you are looking at the very terminal that reported. Turn off to stay undisturbed about the terminal you are already watching.';

  @override
  String get sessionIdleNotificationTitle => 'Agent ready';

  @override
  String get sessionIdleNotificationSubtitle => 'Ready for your next message';

  @override
  String get agentDoneNotificationTitle => 'Agent finished';

  @override
  String get agentDoneNotificationBody =>
      'The agent completed its turn and is ready for you.';

  @override
  String get agentInterruptedNotificationTitle => 'Agent interrupted';

  @override
  String get agentInterruptedNotificationBody =>
      'The agent\'s turn was cancelled.';

  @override
  String get agentWaitingNotificationTitle => 'Agent needs approval';

  @override
  String get agentWaitingNotificationBody =>
      'The agent is waiting for your authorization to continue.';

  @override
  String get credentialPushOptInTitle => 'Push credentials to this machine';

  @override
  String get credentialPushOptInSubtitle =>
      'Provider keys for remote member authentication.';

  @override
  String get credentialPushConfirmTitle => 'Push credentials to remote host?';

  @override
  String credentialPushConfirmBody(Object host) {
    return 'Provider keys will be written to the remote host $host. Only enable this for machines you trust. Rotating a key requires re-pushing to every opted-in machine.';
  }

  @override
  String get credentialPushConfirmAction => 'Push credentials';

  @override
  String get rootSandboxEnvOptInTitle => 'Inject IS_SANDBOX for root';

  @override
  String get rootSandboxEnvOptInSubtitle =>
      'Keep skip-permissions when Claude runs as root.';

  @override
  String get rootSandboxEnvConfirmTitle => 'Enable root sandbox env?';

  @override
  String rootSandboxEnvConfirmBody(Object host) {
    return 'KiteTerm will set IS_SANDBOX=1 when launching Claude as root on $host, keeping --dangerously-skip-permissions. Only enable on machines you trust.';
  }

  @override
  String get rootSandboxEnvConfirmAction => 'Enable';

  @override
  String get workspaceFoldersSectionTitle => 'Directories & machines';

  @override
  String get workspaceFoldersEditorHint =>
      'Set machine and path per directory. All local = local workspace; all one remote = project-remote; cross-machine = mixed (member-remote).';

  @override
  String get workspaceFoldersMixedTargetsLockedHint =>
      'Mixed workspace: folder machines are fixed. Add paths on existing machines above; use Assign to change member machine assignment.';

  @override
  String get workspaceFoldersPersonalTargetsLockedHint =>
      'Personal identity cannot change folder machines. Switch to a team identity to configure machines and directories.';

  @override
  String get workspaceTopologyLocal => 'Local workspace';

  @override
  String get workspaceTopologyRemote => 'Remote workspace';

  @override
  String get workspaceTopologyMixed => 'Mixed workspace';

  @override
  String get workspaceTypeLabel => 'Type';

  @override
  String get mixedWorkspaceCreateSessionBlocked =>
      'Confirm machine assignment in Team Settings before starting a conversation in this mixed workspace.';

  @override
  String get mixedWorkspaceSessionLaunchBlocked =>
      'Machine assignment for this conversation is no longer valid. Confirm assignment in Team Settings and start a new conversation.';

  @override
  String get sessionLaunchMissingWorkspace =>
      'Workspace not found for this session.';

  @override
  String get sessionLaunchMissingTeamMember =>
      'Team member is not available. Select a team and try again.';

  @override
  String get workspaceFolderTargetLabel => 'Machine';

  @override
  String get workspaceFoldersPickTarget => 'Choose machine';

  @override
  String get workspaceDeadTargetBadge => 'Missing machine';

  @override
  String get workspaceDeadTargetRemap => 'Remap…';

  @override
  String get workspaceDeadTargetRemapTitle => 'Remap machine';

  @override
  String workspaceDeadTargetRemapBody(String from) {
    return 'Replace $from with another machine. Directory paths are not changed — they must already exist on the destination.';
  }

  @override
  String get workspaceDeadTargetRemapPickFrom => 'Dead machine';

  @override
  String get workspaceDeadTargetRemapPickTo => 'Replacement machine';

  @override
  String get workspaceDeadTargetRemapConfirm => 'Remap';

  @override
  String get workspaceDeadTargetRemapNothing => 'Nothing to remap.';

  @override
  String get workspaceDeadTargetRemapFailed => 'Could not remap machine.';

  @override
  String get workspaceDeadTargetRemapFromLaunch => 'Remap machine…';

  @override
  String get homeTargetTitle => 'Home device';

  @override
  String get homeTargetSubtitle =>
      'Where KiteTerm stores teams, workspaces, and config (the control plane). Switching uses a separate data tree; nothing is migrated automatically.';

  @override
  String bootstrapStartupFailed(String error) {
    return 'Startup failed: $error';
  }

  @override
  String get bootstrapUseNativeStorageInstead =>
      'Use Windows local storage instead';

  @override
  String get providers => 'PROVIDERS';

  @override
  String providerListModelCount(int count) {
    return '$count models';
  }

  @override
  String get proxyOnShort => 'Proxy on';

  @override
  String get proxyOffShort => 'Proxy off';

  @override
  String get type => 'Type';

  @override
  String get proxy => 'Proxy';

  @override
  String get reveal => 'Reveal';

  @override
  String get hide => 'Hide';

  @override
  String get claudeLaunchCredentialsMissingWarning =>
      'Claude Official credentials are missing for this team provider. Sign in from Providers settings.';

  @override
  String get api => 'api';

  @override
  String get account => 'account';

  @override
  String get models => 'Models';

  @override
  String get enabled => 'Enabled';

  @override
  String get edit => 'Edit';

  @override
  String get name => 'Name';

  @override
  String get summary => 'Summary';

  @override
  String get validation => 'Validation';

  @override
  String get validate => 'Validate';

  @override
  String get back => 'Back';

  @override
  String get members => 'Members';

  @override
  String get configure => 'Configure';

  @override
  String get teamConfig => 'Team Config';

  @override
  String get teamSettings => 'Team Settings';

  @override
  String get confirm => 'Confirm';

  @override
  String get dangerZone => 'Danger zone';

  @override
  String get memberName => 'Member name';

  @override
  String get provider => 'Provider';

  @override
  String get model => 'Model';

  @override
  String get agent => 'Agent preset';

  @override
  String get prompt => 'Prompt';

  @override
  String get appProviderClaudeAuthTokenDefault =>
      'ANTHROPIC_AUTH_TOKEN (default)';

  @override
  String get appProviderClaudeAuthApiKey => 'ANTHROPIC_API_KEY';

  @override
  String get appProviderToolFlashskyai => 'FlashskyAI';

  @override
  String get appProviderToolCodex => 'Codex';

  @override
  String get appProviderToolClaude => 'Claude Code';

  @override
  String get appProviderToolOpencode => 'OpenCode';

  @override
  String get appProviderToolCursor => 'Cursor';

  @override
  String get notes => 'Notes';

  @override
  String get aboutTitle => 'About';

  @override
  String get aboutPageSubtitle => 'KiteTerm version and application updates.';

  @override
  String get aboutGitHub => 'GitHub';

  @override
  String get aboutCurrentVersion => 'Current version';

  @override
  String get aboutVersionLoading => 'Loading…';

  @override
  String get appUpdateCheck => 'Check for updates';

  @override
  String get appUpdateAutoCheck => 'Auto-check for updates';

  @override
  String get appUpdateAutoCheckHint =>
      'Check GitHub for a newer version each time the app starts.';

  @override
  String get appUpdateSkipVersion => 'Skip this version';

  @override
  String get appUpdateDownloadInstall => 'Download and install';

  @override
  String get appUpdateUpToDate => 'You are on the latest version.';

  @override
  String get appUpdateDownloading => 'Downloading update…';

  @override
  String get appUpdateInstalling => 'Installing update…';

  @override
  String get appUpdateViewRelease => 'View release on GitHub';

  @override
  String get appUpdateViewReleases => 'Releases';

  @override
  String appUpdateNewVersion(String version) {
    return 'Version $version available';
  }

  @override
  String get appUpdateDialogTitle => 'New version available';

  @override
  String get appUpdateLatestVersion => 'Latest version';

  @override
  String get appUpdateChangelogTitle => 'What\'s new';

  @override
  String get appUpdateChangelogDefaultSection => 'Updates';

  @override
  String get appUpdateLater => 'Later';

  @override
  String get appUpdateDownloadInBackground => 'Download in background';

  @override
  String get onboardingSkip => 'Skip';

  @override
  String get onboardingPrevious => 'Previous';

  @override
  String get onboardingNext => 'Next';

  @override
  String get onboardingGetStarted => 'Get started';

  @override
  String get onboardingAppearanceTitle => 'Choose language and appearance';

  @override
  String get onboardingAppearanceSubtitle =>
      'You can change these later in Settings → Layout.';

  @override
  String get onboardingSshTitle => 'Configure SSH connection';

  @override
  String get onboardingSshSubtitle =>
      'Android runs AI CLIs on a remote host over SSH.';

  @override
  String get onboardingRerunSetup => 'Run setup wizard again';

  @override
  String get debugLogTitle => 'Debug log';

  @override
  String get debugLogWriteToFile => 'Write log to file';

  @override
  String get debugLogWriteToFileHint =>
      'Off by default. Turn this on before reproducing a problem, then copy the log from here.';

  @override
  String get debugLogDisabledHint =>
      'File logging is off, so nothing has been written. Turn it on above, reproduce the problem, then come back.';

  @override
  String get debugLogNoFile => 'No log file yet';

  @override
  String get debugLogCopyAll => 'Copy the whole log';

  @override
  String get debugLogCopied => 'Log copied';

  @override
  String get logViewerTitle => 'Logs';

  @override
  String get logViewerSubtitle =>
      'Application and error logs under your KiteTerm app data folder.';

  @override
  String get logViewerSearchHint => 'Search logs…';

  @override
  String get logViewerWrapLines => 'Wrap lines';

  @override
  String get logViewerReverseOrder => 'Newest first';

  @override
  String get logViewerCompactView => 'Compact view';

  @override
  String logViewerLineCount(int count) {
    return '$count lines';
  }

  @override
  String get logViewerActionsMenu => 'More actions';

  @override
  String get logViewerRefresh => 'Refresh';

  @override
  String get logViewerCopyPath => 'Copy log path';

  @override
  String get logViewerClearOld => 'Remove old logs';

  @override
  String get logViewerEmpty => 'No log files yet';

  @override
  String get logViewerEmptyHint => 'Logs are created while the app runs.';

  @override
  String get logViewerPendingTitle => 'Logs not on disk yet';

  @override
  String get logViewerPendingBody =>
      'Buffered entries waiting for file logging:';

  @override
  String logViewerLoadFilesFailed(String error) {
    return 'Failed to list logs: $error';
  }

  @override
  String logViewerReadFailed(String error) {
    return 'Failed to read log: $error';
  }

  @override
  String get logViewerClearDone => 'Old log files removed';

  @override
  String logViewerClearFailed(String error) {
    return 'Cleanup failed: $error';
  }

  @override
  String logViewerPathCopied(String name) {
    return 'Copied path: $name';
  }

  @override
  String get initErrorTitle => 'Startup failed';

  @override
  String get initErrorDetails => 'Error details';

  @override
  String get initErrorStackTrace => 'Stack trace';

  @override
  String get initErrorPendingLogs => 'Pending logs';

  @override
  String get initErrorViewLogs => 'View logs';

  @override
  String get initErrorCopyReport => 'Copy report';

  @override
  String get initErrorCopy => 'Copy';

  @override
  String get initErrorCopied => 'Copied';

  @override
  String get initErrorStackEmpty => 'Stack trace is empty.';

  @override
  String initErrorVersion(String version, String build) {
    return 'Version $version ($build)';
  }

  @override
  String get diffIgnoreWhitespace => 'Ignore whitespace';

  @override
  String get diffPreviousChange => 'Previous change';

  @override
  String get diffNextChange => 'Next change';

  @override
  String get diffViewSideBySide => 'Side by side';

  @override
  String get diffViewUnified => 'Unified';

  @override
  String get diffOpenSourceFile => 'Open source file';

  @override
  String get diffShowAllLines => 'Show all lines';

  @override
  String get diffNoChanges => 'No changes';

  @override
  String get fileDiffToggleFile => 'File';

  @override
  String get fileDiffToggleDiff => 'Diff';

  @override
  String diffChangeCounter(int current, int total) {
    return '$current / $total';
  }

  @override
  String get notificationCenterTitle => 'Notifications';

  @override
  String get notificationEmpty => 'No notifications';

  @override
  String get notificationMarkAllRead => 'Mark all as read';

  @override
  String get notificationClearAll => 'Clear';

  @override
  String get notificationMarkRead => 'Mark as read';

  @override
  String get notificationDelete => 'Delete';

  @override
  String notificationSourceTerminal(String code) {
    return 'Terminal OSC $code';
  }

  @override
  String get notificationSourceAgent => 'Agent';

  @override
  String get notificationTimeJustNow => 'Just now';

  @override
  String notificationTimeMinutesAgo(int minutes) {
    return '$minutes min ago';
  }

  @override
  String notificationTimeHoursAgo(int hours) {
    return '$hours h ago';
  }

  @override
  String notificationTimeDaysAgo(int days) {
    return '$days d ago';
  }

  @override
  String get toolchainGit => 'Git';

  @override
  String get toolchainNode => 'Node.js';

  @override
  String get worktreeCreateTitle => 'New worktree';

  @override
  String get worktreeBranchLabel => 'Branch name';

  @override
  String get worktreeModeNewBranch => 'New branch';

  @override
  String get worktreeModeExistingBranch => 'Existing branch';

  @override
  String get worktreeBaseRefLabel => 'Base (optional)';

  @override
  String get worktreeBaseRefHint => 'Defaults to current HEAD';

  @override
  String get worktreePathLabel => 'Location';

  @override
  String get worktreeStartConversation =>
      'Start a conversation here after creating';

  @override
  String get worktreeCreateAction => 'Create';

  @override
  String worktreeCreateFailed(Object error) {
    return 'Failed to create worktree: $error';
  }

  @override
  String get worktreeNewWorktreeTooltip => 'New worktree';

  @override
  String get worktreeRefreshTooltip => 'Refresh worktrees';

  @override
  String get shortcutsWorkspaceNextTab => 'Next Workspace Tab';

  @override
  String get shortcutsWorkspacePrevTab => 'Previous Workspace Tab';

  @override
  String get shortcutsWorkspaceCloseTab => 'Close Workspace Tab';

  @override
  String get shortcutsWorkspaceReopenClosed => 'Reopen Closed Workspace Tab';

  @override
  String get shortcutsQuickOpen => 'Quick Open';

  @override
  String get shortcutsContentFind => 'Find in File or Terminal';

  @override
  String get shortcutsEditorGotoLine => 'Go to Line in Editor';

  @override
  String get shortcutsEditorGotoSymbol => 'Go to Symbol in Editor';

  @override
  String get shortcutsSearchInFiles => 'Search in Files';

  @override
  String get quickOpenSearchHint => 'Search sessions or files…';

  @override
  String get quickOpenIndexing => 'Indexing files…';

  @override
  String get quickOpenRecentSessions => 'Recent sessions';

  @override
  String get workspaceNavSearchHint => 'Search workspaces';

  @override
  String get quickOpenRecent => 'Recently opened';

  @override
  String get quickOpenEmptyRecent => 'Start typing to search sessions or files';

  @override
  String get quickOpenNoResults => 'No matching sessions or files';

  @override
  String quickOpenTruncated(int count) {
    return 'Large workspace — showing the first $count files';
  }

  @override
  String get shortcutsStripNextTab => 'Next Tab';

  @override
  String get shortcutsStripPrevTab => 'Previous Tab';

  @override
  String get shortcutsSessionNewTab => 'New Terminal';

  @override
  String get shortcutsSessionCloseTab => 'Close Session Tab';

  @override
  String shortcutsStripFocusTab(int n) {
    return 'Go to Tab $n';
  }

  @override
  String get shortcutsToggleSidebar => 'Toggle Sidebar';

  @override
  String get shortcutsTogglePanel => 'Toggle Terminal Panel';

  @override
  String get shortcutsToggleSecondarySidebar => 'Toggle Secondary Sidebar';

  @override
  String get shortcutsZoomIn => 'Zoom In';

  @override
  String get shortcutsZoomOut => 'Zoom Out';

  @override
  String get shortcutsZoomReset => 'Reset Zoom';

  @override
  String get shortcutsComposeSubmit => 'Send Message';

  @override
  String get shortcutsComposeNewline => 'Insert Newline';

  @override
  String get shortcutsShowCheatsheet => 'Show Keyboard Shortcuts';

  @override
  String get shortcutsCategoryNavigation => 'Navigation';

  @override
  String get shortcutsCategoryTabs => 'Tabs';

  @override
  String get shortcutsCategoryView => 'View';

  @override
  String get shortcutsCategoryZoom => 'Zoom';

  @override
  String get shortcutsCategoryCompose => 'Compose';

  @override
  String get shortcutsCategoryMeta => 'General';

  @override
  String get shortcutsCategoryTerminal => 'Terminal';

  @override
  String get shortcutsSettingsTitle => 'Keyboard Shortcuts';

  @override
  String get shortcutsPageSubtitle =>
      'View and customize keyboard shortcuts for navigation, tabs, zoom, and compose.';

  @override
  String get shortcutsSearchHint => 'Search shortcuts';

  @override
  String get shortcutsChangeAction => 'Change…';

  @override
  String get shortcutsResetAction => 'Reset to Default';

  @override
  String get shortcutsUnbindAction => 'Unbind';

  @override
  String get shortcutsNotSet => 'Not set';

  @override
  String get shortcutsResetAll => 'Reset All';

  @override
  String get shortcutsResetAllConfirmTitle => 'Reset All Shortcuts?';

  @override
  String get shortcutsResetAllConfirmMessage =>
      'This restores every keyboard shortcut to its default binding.';

  @override
  String get shortcutsExport => 'Export…';

  @override
  String get shortcutsImport => 'Import…';

  @override
  String get shortcutsExportSuccess => 'Shortcuts exported.';

  @override
  String get shortcutsExportFailed => 'Couldn\'t export shortcuts.';

  @override
  String get shortcutsImportSuccess => 'Shortcuts imported.';

  @override
  String get shortcutsImportInvalidFile =>
      'That file isn\'t a valid shortcuts export.';

  @override
  String get shortcutsImportConflictTitle => 'Replace Conflicting Shortcuts?';

  @override
  String shortcutsImportConflictMessage(int count) {
    return 'The imported shortcuts conflict with $count existing binding(s). Replace them?';
  }

  @override
  String get shortcutsCheatsheetButton => 'View Cheatsheet';

  @override
  String get shortcutsCheatsheetTitle => 'Keyboard Shortcuts';

  @override
  String get shortcutsCheatsheetEmpty => 'No shortcuts match your search.';

  @override
  String get shortcutsPressShortcutTitle => 'Press a Shortcut';

  @override
  String get shortcutsPressShortcutHint =>
      'Press a key combination to bind it. Press Escape to cancel, Backspace to unbind.';

  @override
  String get shortcutsPressShortcutUnsupportedKey =>
      'That key can\'t be bound.';

  @override
  String shortcutsConflictMessage(String title) {
    return 'Already used by \"$title\".';
  }

  @override
  String get shortcutsReplaceAction => 'Replace';

  @override
  String get shortcutsConflictBadgeTooltip => 'Conflicts with another shortcut';

  @override
  String get runAction => 'Run';

  @override
  String get runStop => 'Stop';

  @override
  String get runRestart => 'Restart';

  @override
  String get runNewInstance => 'New instance';

  @override
  String get runDebug => 'Debug';

  @override
  String get runBuild => 'Build';

  @override
  String get runSelectConfiguration => 'Select configuration';

  @override
  String runCompoundConfiguration(String name) {
    return '$name (compound)';
  }

  @override
  String runSuggestedConfiguration(String name) {
    return '$name (Suggested)';
  }

  @override
  String get runConfigurationTooltip => 'Run configuration';

  @override
  String get runAlreadyRunningTitle => 'Configuration already running';

  @override
  String get runAlreadyRunningMessage =>
      'Restart the running session, or start a new instance?';

  @override
  String get runStopSessionTitle => 'Stop running session?';

  @override
  String runStopSessionMessage(String name) {
    return '\"$name\" is still running. Stop it and close this tab?';
  }

  @override
  String get runStopAndClose => 'Stop and close';

  @override
  String get runNoSessions => 'No run sessions';

  @override
  String get runClearExited => 'Clear exited sessions';

  @override
  String get runLoadingOutput => 'Loading run output…';

  @override
  String get runEmptyOutputHint => 'Run a configuration to see output here';

  @override
  String runTypeUnknown(String type) {
    return 'Unknown launch type: $type';
  }

  @override
  String runTypeUnavailable(String type) {
    return 'Launch type \"$type\" is not available on this target';
  }

  @override
  String runTypeUnavailableRemote(String type) {
    return 'Launch type \"$type\" is not available on remote targets';
  }

  @override
  String get runConfigureLaunchItems => 'Configure launch configurations';

  @override
  String get runConfigurationsEmpty => 'No launch configurations yet';

  @override
  String get runEditConfigurations => 'Edit configuration';

  @override
  String get runAddConfiguration => 'Add configuration';

  @override
  String get runDeleteConfiguration => 'Delete';

  @override
  String runDeleteConfigurationConfirm(String name) {
    return 'Delete configuration \"$name\"?';
  }

  @override
  String get runStopAndDelete => 'Stop and delete';

  @override
  String get runApply => 'Apply';

  @override
  String get runDiscard => 'Discard';

  @override
  String get runDiscardChangesTitle => 'Discard changes?';

  @override
  String get runDiscardChangesMessage =>
      'You have unsaved changes to this configuration. Apply them, discard them, or cancel?';

  @override
  String get runSelectFolder => 'Select folder';

  @override
  String get runConfigurationName => 'Name';

  @override
  String get runConfigurationType => 'Type';

  @override
  String get runTypeShellScript => 'Shell Script';

  @override
  String get runFieldCommand => 'Command';

  @override
  String get runFieldArgs => 'Arguments';

  @override
  String get runFieldEnv => 'Environment variables';

  @override
  String get runFieldCwd => 'Working directory';

  @override
  String get runFieldShell => 'Run in shell';

  @override
  String get runFieldScriptPath => 'Script path';

  @override
  String get runFieldScriptText => 'Script text';

  @override
  String get runFieldExecute => 'Execute';

  @override
  String get runFieldScriptOptions => 'Script options';

  @override
  String get runFieldInterpreterPath => 'Interpreter path';

  @override
  String get runFieldInterpreterOptions => 'Interpreter options';

  @override
  String get runFieldExecuteInTerminal => 'Execute in the terminal';

  @override
  String get runFieldAllowMultipleInstances => 'Allow multiple instances';

  @override
  String get runFieldActivateToolWindow => 'Activate tool window';

  @override
  String get runFieldFocusToolWindow => 'Focus tool window';

  @override
  String get runExecuteScriptFile => 'Script file';

  @override
  String get runExecuteScriptText => 'Script text';

  @override
  String get runValidationEnvMustBeStringMap =>
      'Environment must be a map of strings';

  @override
  String get runValidationCwdMustBeString =>
      'Working directory must be a string';

  @override
  String get runValidationConfigurationMustBeMap =>
      'Configuration must be a map';

  @override
  String get runValidationExecuteRequired => 'Execute mode is required';

  @override
  String get runValidationExecuteInvalid =>
      'Execute must be Script file or Script text';

  @override
  String get runValidationScriptPathRequired => 'Script path is required';

  @override
  String get runValidationScriptTextRequired => 'Script text is required';

  @override
  String get runValidationInterpreterPathMustBeString =>
      'Interpreter path must be a string';

  @override
  String get runValidationExecuteInTerminalMustBeBoolean =>
      'Execute in the terminal must be a boolean';

  @override
  String get runValidationAllowMultipleInstancesMustBeBoolean =>
      'Allow multiple instances must be a boolean';

  @override
  String get runValidationActivateToolWindowMustBeBoolean =>
      'Activate tool window must be a boolean';

  @override
  String get runValidationFocusToolWindowMustBeBoolean =>
      'Focus tool window must be a boolean';

  @override
  String get shortcutsRunSelected => 'Run Selected Configuration';

  @override
  String get shortcutsRunStop => 'Stop Run';

  @override
  String get shortcutsRunRestart => 'Restart Run';

  @override
  String get shortcutsCategoryRun => 'Run';

  @override
  String get shortcutsCommandPalette => 'Command Palette';

  @override
  String get commandPaletteSearchHint => 'Type a command…';

  @override
  String get commandPaletteEmpty => 'No matching commands';

  @override
  String get shortcutsTerminalSplitRight => 'Split Terminal Right';

  @override
  String get shortcutsTerminalSplitDown => 'Split Terminal Down';

  @override
  String get shortcutsTerminalFocusNextPane => 'Focus Next Pane';

  @override
  String get shortcutsTerminalFocusPrevPane => 'Focus Previous Pane';

  @override
  String get shortcutsTerminalFocusPaneLeft => 'Focus Pane Left';

  @override
  String get shortcutsTerminalFocusPaneRight => 'Focus Pane Right';

  @override
  String get shortcutsTerminalFocusPaneUp => 'Focus Pane Up';

  @override
  String get shortcutsTerminalFocusPaneDown => 'Focus Pane Down';

  @override
  String get shortcutsTerminalZoomPane => 'Toggle Pane Zoom';

  @override
  String get shortcutsTerminalToggleView => 'Switch Between Terminal and Chat';

  @override
  String get shortcutsTerminalEqualizePanes => 'Equalize Panes';

  @override
  String get shortcutsTerminalClosePane => 'Close Pane';

  @override
  String get shortcutsTerminalLayoutSingle => 'Layout: Single';

  @override
  String get shortcutsTerminalLayoutColumns2 => 'Layout: Two Columns';

  @override
  String get shortcutsTerminalLayoutColumns3 => 'Layout: Three Columns';

  @override
  String get shortcutsTerminalLayoutGrid => 'Layout: Grid';

  @override
  String get shortcutsTerminalLayoutMainStack => 'Layout: Main + Stack';

  @override
  String get shortcutsTerminalCommandLog => 'Show command log';

  @override
  String get shortcutsTerminalCommandHistory => 'Show command history';

  @override
  String get terminalColorSchemeTitle => 'Terminal color scheme';

  @override
  String get terminalColorSchemeDescription =>
      'Manage imported themes and tweak individual colors on top of the selected theme.';

  @override
  String terminalColorSchemeByAuthor(String author) {
    return 'by $author';
  }

  @override
  String get terminalColorPreviewTitle => 'Preview';

  @override
  String get terminalUseCustomColorsTitle => 'Use custom colors';

  @override
  String get terminalUseCustomColorsDescription =>
      'Override individual palette slots on top of the selected scheme.';

  @override
  String get terminalCustomColorsSectionTitle => 'Custom colors';

  @override
  String get terminalColorResetAll => 'Reset all';

  @override
  String get terminalColorResetSlot => 'Reset to scheme color';

  @override
  String get terminalColorInvalidHex => 'Enter #RRGGBB or #AARRGGBB';

  @override
  String get terminalSlotBackground => 'Background';

  @override
  String get terminalSlotForeground => 'Foreground';

  @override
  String get terminalSlotCursor => 'Cursor';

  @override
  String get terminalSlotSelection => 'Selection';

  @override
  String get terminalSlotSearchHit => 'Search match';

  @override
  String get terminalSlotSearchHitCurrent => 'Current match';

  @override
  String get terminalSlotSearchHitFg => 'Match text';

  @override
  String get terminalSlotAccent => 'Accent';

  @override
  String terminalSlotAnsiLabel(String index) {
    return 'ANSI $index';
  }

  @override
  String get terminalThemeImportAction => 'Import theme…';

  @override
  String get terminalThemeImportTitle => 'Import terminal theme';

  @override
  String get terminalThemeImportDescription =>
      'Paste an Alacritty TOML or Ghostty config below, or choose a file.';

  @override
  String get terminalThemeImportNameLabel => 'Theme name';

  @override
  String get terminalThemeImportSourceLabel => 'Theme file contents';

  @override
  String get terminalThemeImportChooseFile => 'Choose file…';

  @override
  String get terminalThemeImportConfirm => 'Import';

  @override
  String get terminalThemeImportFileReadFailed => 'Could not read that file.';

  @override
  String get terminalThemeImportEmptySource =>
      'Paste the theme contents first.';

  @override
  String get terminalThemeImportErrorFormat =>
      'Unrecognized format — expected Alacritty TOML ([colors.primary]) or Ghostty key = value lines.';

  @override
  String get terminalThemeImportErrorBackground =>
      'No usable background color in that file.';

  @override
  String get terminalThemeImportErrorForeground =>
      'No usable foreground color in that file.';

  @override
  String get terminalThemeImportErrorAnsi =>
      'Missing the normal ANSI colors (0-7).';

  @override
  String get terminalThemeImportSaveFailed =>
      'Could not save the imported theme.';

  @override
  String terminalThemeImportSuccess(String name) {
    return 'Imported “$name”.';
  }

  @override
  String terminalThemeImportDerived(String slots) {
    return 'Derived from the palette: $slots';
  }

  @override
  String get terminalColorSchemeGroupImported => 'Imported';

  @override
  String get terminalThemeDeleteTooltip => 'Delete imported theme';

  @override
  String get terminalThemeDeleteConfirmTitle => 'Delete imported theme?';

  @override
  String terminalThemeDeleteConfirmMessage(String name) {
    return '“$name” will be removed. Terminals using it fall back to the adaptive scheme.';
  }

  @override
  String get terminalThemeDeleteFailed => 'Could not delete that theme.';

  @override
  String get pairingSettingsTitle => 'Device Pairing';

  @override
  String get pairingPageSubtitle =>
      'Pair a phone over your LAN to mirror and control this desktop\'s terminals.';

  @override
  String get pairingHostDesktopOnly =>
      'Device pairing host is available on desktop only.';

  @override
  String get pairingEnableTitle => 'Allow phones to pair over LAN';

  @override
  String get pairingEnableSubtitle =>
      'Phones on the same network can mirror and control this desktop\'s terminal sessions after scanning a QR code.';

  @override
  String get pairingLocalAddressTitle => 'This computer’s address';

  @override
  String get pairingLocalAddressHint =>
      'Phones must be able to reach this address over Wi-Fi or Tailscale.';

  @override
  String get pairingLocalAddressAll => 'All interfaces';

  @override
  String pairingLocalAddressEntry(String ip, String name) {
    return '$ip ($name)';
  }

  @override
  String get pairingLocalAddressCustom => 'Add custom address…';

  @override
  String get pairingLocalAddressCustomTitle => 'Custom address';

  @override
  String get pairingLocalAddressCustomHint =>
      'An IP or hostname the phone can reach';

  @override
  String get pairingLocalAddressInvalid =>
      'Enter a valid IP address or hostname.';

  @override
  String get pairingLocalAddressRefresh => 'Refresh addresses';

  @override
  String get pairingScanToPair => 'Scan to pair';

  @override
  String get pairingNewCode => 'New code';

  @override
  String get pairingGeneratingCode => 'Generating pairing code…';

  @override
  String get pairingEnterAddressManually =>
      'Or enter one of these addresses manually:';

  @override
  String get pairingNoLanAddress => 'No LAN address detected.';

  @override
  String get pairingPairedDevices => 'Paired devices';

  @override
  String get pairingNoDevicesYet => 'No devices paired yet.';

  @override
  String get pairingRevoke => 'Revoke';

  @override
  String get pairingDesktops => 'Desktops';

  @override
  String get pairingScan => 'Scan';

  @override
  String get pairingRemove => 'Remove';

  @override
  String get pairingNoPairedDesktops => 'No paired desktops yet.';

  @override
  String get pairingEmptyHint =>
      'Open KiteTerm on your desktop, enable device pairing, and scan the QR code it shows.';

  @override
  String get pairingScanQrCode => 'Scan QR code';

  @override
  String get pairingWaitingForConnection => 'Waiting for connection…';

  @override
  String get pairingEnterManually => 'Enter manually';

  @override
  String get pairingPointAtQr =>
      'Point at the QR code shown in KiteTerm on your desktop.';

  @override
  String get pairingEnterPairingCode => 'Enter pairing code';

  @override
  String get pairingCodeHint => 'teampilot://pair?code=… or the raw code';

  @override
  String get pairingInvalidCode => 'Not a valid pairing code or link.';

  @override
  String get pairingPair => 'Pair';

  @override
  String get pairingConfirmTitle => 'Pair with desktop';

  @override
  String get pairingRetry => 'Retry';

  @override
  String get pairingConnect => 'Connect';

  @override
  String get pairingConnecting => 'Connecting…';

  @override
  String get pairingConnectionLost => 'Connection lost — reconnecting…';

  @override
  String get mobileReconnecting => 'Reconnecting…';

  @override
  String get mobileRetryNow => 'Retry now';

  @override
  String mobileLivePanes(int count) {
    return '$count live panes';
  }

  @override
  String get mobilePaneActions => 'Pane actions';

  @override
  String get mobileSwitchPane => 'Switch pane';

  @override
  String get mobileResumePane => 'Resume last pane';

  @override
  String get mobileTerminalEnter => 'Enter';

  @override
  String get mobilePinned => 'Pinned';

  @override
  String get mobilePinWorkspace => 'Pin on this device';

  @override
  String get mobileUnpinWorkspace => 'Unpin on this device';

  @override
  String get mobilePinFailed => 'Could not save pinned workspaces.';

  @override
  String get mobileOfflineReadOnly => 'Offline · Read only';

  @override
  String get pairingReconnected => 'Reconnected to the desktop.';

  @override
  String get pairingFailed => 'Pairing failed.';

  @override
  String get pairingReadyHint =>
      'Ready to pair. Make sure this phone and the desktop are on the same network, then tap Connect.';

  @override
  String get pairingDesktopFallback => 'Desktop';

  @override
  String get mobileTabActivity => 'Activity';

  @override
  String get moreActions => 'More';

  @override
  String get pairingDisconnect => 'Disconnect';

  @override
  String get pairingPairDesktop => 'Pair a desktop';

  @override
  String get pairingSearchWorkspaces => 'Search workspaces';

  @override
  String get pairingOnlyOnline => 'Only online';

  @override
  String get pairingNoMatchingWorkspaces => 'No workspaces match.';

  @override
  String get pairingRefresh => 'Refresh';

  @override
  String get pairingNoWorkspaces => 'No workspaces on this desktop.';

  @override
  String get pairingNoTerminalSelected => 'No terminal open';

  @override
  String get pairingSelectTerminalHint =>
      'Pick a terminal from the list to mirror it here.';

  @override
  String get pairingWorkspaces => 'Workspaces';

  @override
  String get pairingLiveBadge => 'Live';

  @override
  String get pairingOfflineBadge => 'Offline';

  @override
  String get pairingActivating => 'Activating…';

  @override
  String get pairingActivateFailed => 'Could not activate that session.';

  @override
  String get pairingFallbackOpenedTerminal =>
      'Chat session unavailable — opened a workspace terminal instead.';

  @override
  String get pairingFromAlbum => 'Pick from album';

  @override
  String get pairingNoQrInImage => 'No pairing QR code found in that image.';

  @override
  String get pairingManualCodeLabel =>
      'Or copy this pairing code into the phone:';

  @override
  String get pairingCopyCode => 'Copy code';

  @override
  String get pairingMirrorCopySelection => 'Copy';

  @override
  String get pairingCodeCopied => 'Pairing code copied.';

  @override
  String get pairingCodeTtlHint =>
      'This code stays valid for about 15 minutes. If pairing fails with an invalid-token error, tap New code and pair again.';

  @override
  String pairingLastConnected(String time) {
    return 'Last connected $time';
  }

  @override
  String get pairingLanLabel => 'LAN';

  @override
  String get pairingStepProgressTitle => 'Connection progress';

  @override
  String get pairingStageConnect => 'Reach the desktop';

  @override
  String get pairingStageConnectNote => 'Dialing its LAN address';

  @override
  String get pairingStageSecureChannel => 'Secure the channel';

  @override
  String get pairingStageSecureChannelNote => 'Key exchange, host key pinned';

  @override
  String get pairingStageAuthenticate => 'Check the pairing code';

  @override
  String get pairingStageAuthenticateNote => 'Register this device';

  @override
  String get pairingStageLoadWorkspaces => 'Sync workspaces';

  @override
  String get pairingStageLoadWorkspacesNote =>
      'Fetch sessions and live terminals';

  @override
  String get pairingConnectionLogTitle => 'Connection log';

  @override
  String pairingLogLineCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines',
      one: '$count line',
    );
    return '$_temp0';
  }

  @override
  String get pairingConnectedBadge => 'Connected';

  @override
  String pairingRemovedUndo(String name) {
    return 'Removed $name';
  }

  @override
  String get pairingUndo => 'Undo';

  @override
  String get pairingOpenTerminalHere => 'Open a terminal here';

  @override
  String get pairingNewTerminalHere => 'New terminal';

  @override
  String get mobileWorkbench => 'Workspace tools';

  @override
  String get mobileSessions => 'Panes';

  @override
  String get mobileAgents => 'Agents';

  @override
  String get mobileFiles => 'Files';

  @override
  String get mobileGit => 'Git';

  @override
  String get mobileHistory => 'History';

  @override
  String get mobileNewChat => 'New chat';

  @override
  String get mobileLaunchHint =>
      'Opens a new pane on the desktop with the selected CLI. Window defaults stay unchanged.';

  @override
  String get mobileRename => 'Rename pane';

  @override
  String get mobileToChat => 'Show chat';

  @override
  String get mobileToTerminal => 'Show terminal';

  @override
  String get mobileReload => 'Refresh';

  @override
  String get mobileWorkbenchFailed =>
      'Desktop action unavailable. Refresh the pane or update KiteTerm on the desktop.';

  @override
  String get mobileFileFailed =>
      'Cannot open this item. Preview supports accessible UTF-8 text files up to 128 KiB in this folder.';

  @override
  String get mobileLimited =>
      'Showing a limited list. Narrow the scope on the desktop to see more.';

  @override
  String get mobileNoFiles => 'No files to display';

  @override
  String get mobileFindFile => 'Filter this folder';

  @override
  String get mobileEditFile => 'Edit file';

  @override
  String get mobileDiscardEdit => 'Discard your unsaved edits?';

  @override
  String get mobileSaveError =>
      'Save failed. The file may have changed on the desktop. Copy your edits before reopening it.';

  @override
  String get mobileParent => 'Parent folder';

  @override
  String mobileTasksSent(Object sent, Object total) {
    return 'Started $sent of $total tasks';
  }

  @override
  String mobileGitConfirm(Object action) {
    return '$action on the desktop for this file?';
  }

  @override
  String get mobileHistorySearch => 'Search recent messages in this directory';

  @override
  String get mobileTaskHistory => 'Recent runs';

  @override
  String get mobileJobRemove => 'Remove this schedule from the desktop?';

  @override
  String get mobileRefreshNeeded => 'This pane is no longer active.';

  @override
  String get pairingCreate => 'Create';

  @override
  String get pairingNewWorkspace => 'New workspace';

  @override
  String get pairingNewGroup => 'New group';

  @override
  String get pairingNewGroupNameHint => 'e.g. Client work';

  @override
  String get pairingNewGroupNameLabel => 'Group name';

  @override
  String get pairingNewGroupHelp =>
      'Created on the paired desktop — it appears there right away.';

  @override
  String get pairingNewGroupDuplicate =>
      'A group with that name already exists. Pick another.';

  @override
  String get pairingCreating => 'Creating…';

  @override
  String get pairingGroupCreateFailed => 'Could not create the group.';

  @override
  String get pairingWorkspaceCreateFailed => 'Could not create the workspace.';

  @override
  String pairingDeleteWorkspaceMessage(Object name) {
    return 'Deletes all sessions and terminals of \"$name\" on the desktop too. This cannot be undone.';
  }

  @override
  String get pairingCloseTerminal => 'Close terminal';

  @override
  String pairingCloseTerminalMessage(Object name) {
    return 'Close \"$name\"? The process running in it will be terminated.';
  }

  @override
  String get pairingDeleteFailed => 'Delete failed';

  @override
  String get pairingDeleting => 'Deleting…';

  @override
  String get pairingNewWorkspaceFolderLabel => 'Folder';

  @override
  String get pairingNewWorkspaceNameLabel => 'Name';

  @override
  String get pairingNewWorkspaceNameHint => 'Defaults to the folder name';

  @override
  String pairingNewWorkspaceNameHintFolder(String name) {
    return 'Defaults to the folder name ($name)';
  }

  @override
  String get pairingNewWorkspaceSubtitle =>
      'A workspace points at a folder on the host; sessions start inside it.';

  @override
  String get pairingNewWorkspaceFolderHelp =>
      'Pick a folder on the host, not one on this phone.';

  @override
  String get pairingNewWorkspaceFolderPicked =>
      'Sessions will start in this folder.';

  @override
  String get pairingNoFolderSelected => 'No folder selected';

  @override
  String get pairingFieldRequired => 'Required';

  @override
  String get pairingFieldOptional => 'Optional';

  @override
  String get pairingNewWorkspaceGroupLabel => 'Group';

  @override
  String get pairingBrowseFolder => 'Browse';

  @override
  String get pairingSelectFolderFirst => 'Pick a folder first.';

  @override
  String get pairingSelectThisFolder => 'Select this folder';

  @override
  String get pairingParentDirectory => 'Parent directory';

  @override
  String get pairingBrowseTitle => 'Choose a folder';

  @override
  String get pairingBrowseEmpty => 'No subfolders here.';

  @override
  String get pairingBrowseFailed => 'Could not list this folder.';

  @override
  String get pairingBrowseThisComputer => 'This computer';

  @override
  String get pairingBrowseCurrentDrive => 'Current';

  @override
  String pairingBrowseTitleOn(String target) {
    return 'Choose a folder on $target';
  }

  @override
  String get pairingChangesFailed => 'Could not read changes from the desktop.';

  @override
  String pairingChangesBranch(String branch) {
    return 'on $branch';
  }

  @override
  String get pairingDiffEmpty => 'No diff for this file.';

  @override
  String get pairingDiffFailed => 'Could not load the diff.';

  @override
  String get pairingNewWorkspaceTargetLabel => 'Machine';

  @override
  String get mobileToolbarHideKeyboard => 'Hide keyboard';

  @override
  String get mobileToolbarCustomize => 'Customize keys';

  @override
  String mobileToolbarVisibleGroups(int count) {
    return 'Visible groups: $count';
  }

  @override
  String get mobileToolbarMostUsed => 'Most used';

  @override
  String get mobileToolbarReorderHint =>
      'Drag to reorder. The first groups appear first on the bar.';

  @override
  String get mobileToolbarReset => 'Reset to default';

  @override
  String get mobileToolbarGroupArrows => 'Arrows';

  @override
  String get mobileToolbarGroupClipboard => 'Clipboard';

  @override
  String get mobileToolbarGroupTerminalCtrl => 'Terminal control';

  @override
  String get mobileToolbarGroupSignals => 'Signals';

  @override
  String get mobileToolbarGroupSymbols1 => 'Symbols 1';

  @override
  String get mobileToolbarGroupNavigation => 'Navigation';

  @override
  String get mobileToolbarGroupEditing => 'Editing';

  @override
  String get mobileToolbarGroupSearch => 'Search';

  @override
  String get mobileToolbarGroupPunctuation => 'Punctuation';

  @override
  String get mobileToolbarGroupSymbols2 => 'Symbols 2';

  @override
  String get mobileToolbarGroupBrackets1 => 'Brackets 1';

  @override
  String get mobileToolbarGroupBrackets2 => 'Brackets 2';

  @override
  String get mobileToolbarGroupFkeys1 => 'F1–F4';

  @override
  String get mobileToolbarGroupFkeys2 => 'F5–F8';

  @override
  String get mobileToolbarGroupFkeys3 => 'F9–F12';

  @override
  String get mobileToolbarGroupAdvanced => 'Advanced control';

  @override
  String get mobileComposerHint => 'Type a command';

  @override
  String get mobileComposerOpen => 'Compose text';

  @override
  String get mobileComposerClose => 'Close composer';

  @override
  String get mobileComposerSend => 'Send';

  @override
  String get mobileComposerSubmitOn => 'Send with Return';

  @override
  String get mobileComposerSubmitOff => 'Send without Return';

  @override
  String get mobileComposerAttach => 'Attach image or video';

  @override
  String get mobileComposerCancelUpload => 'Cancel upload';

  @override
  String mediaUploadProgress(int percent, int sent, int total) {
    return '$percent% · $sent/$total MB';
  }

  @override
  String get mediaUploadFailed => 'Upload failed';

  @override
  String mediaUploadImageTooLarge(int mb) {
    return 'Image is larger than $mb MB';
  }

  @override
  String mediaUploadVideoTooLarge(int mb) {
    return 'Video is larger than $mb MB';
  }

  @override
  String get mediaUploadUnsupportedType => 'That file type is not supported';

  @override
  String get voiceInputStart => 'Start dictation';

  @override
  String get voiceInputStop => 'Stop dictation';

  @override
  String get voiceInputBadgeSystem => 'SYS';

  @override
  String get voiceInputBadgeVolcengine => 'DOU';

  @override
  String get voiceInputBadgeAliyun => 'ALI';

  @override
  String get voiceInputPermissionDenied =>
      'Microphone access denied. Enable it in system settings.';

  @override
  String get voiceInputFailed => 'Voice input failed';

  @override
  String get voiceInputSettings => 'Voice input';

  @override
  String get voiceInputProvider => 'Recognition service';

  @override
  String get voiceInputProviderSystem => 'System';

  @override
  String get voiceInputProviderVolcengine => 'Doubao (Volcengine)';

  @override
  String get voiceInputProviderAliyun => 'Alibaba Cloud NLS';

  @override
  String get voiceInputLanguage => 'Language';

  @override
  String get voiceInputLanguageDefault => 'System default';

  @override
  String get voiceInputCredentials => 'Credentials';

  @override
  String get voiceInputVolcAppId => 'App ID';

  @override
  String get voiceInputVolcAccessToken => 'Access token';

  @override
  String get voiceInputAliyunAccessKeyId => 'AccessKey ID';

  @override
  String get voiceInputAliyunAccessKeySecret => 'AccessKey secret';

  @override
  String get voiceInputAliyunAppKey => 'App key';

  @override
  String get voiceInputTestConnection => 'Test connection';

  @override
  String voiceInputTestPassed(int ms) {
    return 'Connected in $ms ms';
  }

  @override
  String get voiceInputTestFailed => 'Connection failed';

  @override
  String get voiceInputCloudPrivacyNote =>
      'Audio is sent directly to the cloud provider, not through the encrypted pairing channel.';

  @override
  String get chatPaneAgentStarting =>
      'The agent is starting. Its first message will appear here.';

  @override
  String get mobileChatAdd => 'Add to message';

  @override
  String get mobileTransferUpload => 'Upload file';

  @override
  String get mobileTransferDownload => 'Download to device';

  @override
  String get mobileTransferPick => 'Choose a file to upload';

  @override
  String get mobileTransferHint =>
      'Up to 16 GiB per file. Paused and disconnected transfers keep their progress for 30 minutes.';

  @override
  String get mobileTransferSaving => 'Saving to this device…';

  @override
  String get mobileTransferOffline =>
      'Connection lost. Progress kept; it will continue after reconnecting.';

  @override
  String get mobileTransferPaused => 'Paused';

  @override
  String get mobileTransferPausing => 'Pausing…';

  @override
  String mobileTransferRunning(String action) {
    return '$action…';
  }

  @override
  String get mobileTransferUploadAction => 'Uploading';

  @override
  String get mobileTransferDownloadAction => 'Downloading';

  @override
  String get mobileTransferPause => 'Pause transfer';

  @override
  String get mobileTransferResume => 'Resume transfer';

  @override
  String get mobileTransferCancel => 'Cancel transfer';

  @override
  String get mobileTransferDismiss => 'Dismiss';

  @override
  String mobileTransferComplete(String name, String size) {
    return 'Transferred $name, $size';
  }

  @override
  String mobileTransferSaved(String path) {
    return 'Saved to: $path';
  }

  @override
  String get mobileTransferFailed => 'Transfer failed. Try again.';

  @override
  String get mobileAgentSettings => 'Agent and model';

  @override
  String get mobileAgentLabel => 'Agent';

  @override
  String get mobileAgentEffort => 'Reasoning effort';

  @override
  String mobileEffortName(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'off': 'off',
      'minimal': 'minimal',
      'low': 'low',
      'medium': 'medium',
      'high': 'high',
      'xhigh': 'extra high',
      'max': 'max',
      'other': '$level',
    });
    return '$_temp0';
  }

  @override
  String get mobileAgentDone => 'Done';

  @override
  String get mobileAgentSession => 'Switch to an open session';

  @override
  String get mobileAgentNew => 'Start an agent in this directory';

  @override
  String get mobileAgentSwitchHint =>
      'Each session keeps its own history and draft. Running tasks continue when you switch.';

  @override
  String get mobileAgentBusy =>
      'You can change the model and reasoning effort when this turn ends.';

  @override
  String get mobileAgentPending => 'Waiting for the agent to confirm…';

  @override
  String get mobileAgentUnconfirmed =>
      'The agent has not confirmed the change. Check the current settings.';

  @override
  String get mobileAgentDefault => 'Default';

  @override
  String get mobileAgentCommandSource => 'Agent command';

  @override
  String get mobileAgentAdapterSource => 'Built-in adapter';

  @override
  String get mobileAgentLocalSource => 'App action';

  @override
  String get mobileChatPhoto => 'Photos';

  @override
  String get mobileChatWorkspaceFiles => 'Workspace files';

  @override
  String get mobileChatSkills => 'Skills';

  @override
  String get mobileChatCommands => 'Commands';

  @override
  String get mobileChatJump => 'Jump to latest message';

  @override
  String get mobileChatWorking => 'Working…';

  @override
  String mobileChatElapsed(int seconds) {
    return 'Working for ${seconds}s';
  }

  @override
  String mobileChatMinutesSeconds(int minutes, int seconds) {
    return '${minutes}m ${seconds}s';
  }

  @override
  String mobileToolRunCommands(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ran $count commands',
      one: 'Ran 1 command',
    );
    return '$_temp0';
  }

  @override
  String mobileToolRunTools(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ran $count tools',
      one: 'Ran 1 tool',
    );
    return '$_temp0';
  }

  @override
  String mobileToolRunRunning(Object tool) {
    return 'Running $tool';
  }

  @override
  String get mobileToolRunRunningGeneric => 'Running tool';

  @override
  String mobileToolRunFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count failed',
      one: '1 failed',
    );
    return '$_temp0';
  }

  @override
  String mobileSubagentRanCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Ran $count subagents',
      one: 'Ran 1 subagent',
    );
    return '$_temp0';
  }

  @override
  String get mobileSubagentWorking => 'Subagent running';

  @override
  String mobileSubagentsLive(int count) {
    return '$count subagents';
  }

  @override
  String get mobileToolInterrupted => 'Interrupted';

  @override
  String mobileToolRunInterrupted(int count) {
    return '$count interrupted';
  }

  @override
  String get mobileChatSessions => 'Switch session';

  @override
  String get mobileChatModel => 'Choose model';

  @override
  String get mobileChatEffort => 'Choose reasoning effort';

  @override
  String get mobileChatDraft => 'Type a message';

  @override
  String get mobileChatFileLimit => 'Up to 8 files, 2 MiB total';

  @override
  String get mobileChatAgentCommand => 'Insert agent command';

  @override
  String get chatPaneComposerHint => 'Message the agent…';

  @override
  String get chatPaneComposerNeedsAgent =>
      'Start the agent in the terminal first, then message it here.';

  @override
  String get chatPanePromptUndelivered =>
      'The prompt did not arrive: no agent is running in this terminal, or the chat view is following another window\'s session. The text is back in the box.';

  @override
  String get chatPanePromptUndeliveredAgent =>
      'The prompt did not arrive: the agent never recorded it as a conversation row. Show the terminal to see whether it is waiting on a confirmation or reporting an error. The text is back in the box.';

  @override
  String get chatPaneForeignSession =>
      'This session did not start in this pane, so a prompt may not reach it.';

  @override
  String get chatAttach =>
      'Attach images or text files (up to 8 files, 2 MiB total)';

  @override
  String get chatAttachDesktop =>
      'Choose files, drop them into the chat, or paste a screenshot (up to 8 files, 2 MiB total)';

  @override
  String get chatFileError =>
      'Could not add the selection. Attach up to 8 files totaling 2 MiB. Use UTF-8 text up to 128 KiB per file or images supported by this agent.';

  @override
  String get chatCopyCode => 'Copy code';

  @override
  String get agentBoard => 'Agent dashboard';

  @override
  String get agentBoardEmpty => 'Open a native chat in this workspace first.';

  @override
  String get agentWaiting => 'Waiting for input';

  @override
  String get agentRunning => 'Running';

  @override
  String get agentReady => 'Ready';

  @override
  String get agentTask => 'Task for selected agents';

  @override
  String get agentRunSelected => 'Run in selected chats';

  @override
  String get agentLibrary => 'Session library';

  @override
  String get agentAccount => 'Account profile';

  @override
  String get agentProfileInvalid =>
      'Use 1–40 letters, numbers, underscores or hyphens. Check local storage access.';

  @override
  String get agentProfileHint =>
      'Local profile name. Leave blank for the default account.';

  @override
  String get agentSchedule => 'Repeat while these panes are open';

  @override
  String get agentMinutes => 'Interval in minutes';

  @override
  String get agentPause => 'Pause';

  @override
  String get agentResume => 'Resume';

  @override
  String get agentRemove => 'Remove';

  @override
  String get agentSkipped => 'Skipped';

  @override
  String get agentFailed => 'Failed';

  @override
  String get agentProfileDefault => 'Default profile';

  @override
  String get agentProfileUsage => 'Reported tokens in open chats';

  @override
  String get agentUseProfile => 'Use this profile in a new pane';

  @override
  String get agentSearchHistory => 'Search recent message text';

  @override
  String get chatHistoryCurrent => 'Current folder';

  @override
  String get chatHistoryAll => 'All workspaces';

  @override
  String get chatHistoryHint =>
      'Search by workspace, folder, CLI, title or session ID';

  @override
  String chatHistoryScope(Object profile, Object target) {
    return 'Search on $target with profile $profile. Open results in a new pane here using the original folder.';
  }

  @override
  String get chatHistoryStop => 'Stop search';

  @override
  String get chatSshDisconnected =>
      'SSH agent disconnected. Interrupted messages will not be resent.';

  @override
  String get chatReconnect => 'Reconnect';

  @override
  String get chatEditText =>
      'Edit as a new message (Ctrl/⌘ + ↑ for the last message)';

  @override
  String get chatResendText => 'Resend text without attachments';

  @override
  String get chatQuoteText => 'Quote in a new message';

  @override
  String get chatScheduleRestore => 'Restore this schedule after restart';

  @override
  String get chatScheduleHint =>
      'Saves the prompt locally and starts a fresh chat in the same folder and profile on restart. Closing the pane removes the schedule.';

  @override
  String get chatScheduleError =>
      'Could not save or restore a schedule. Check local storage and the agent profile.';

  @override
  String get chatOffline => 'Offline index';

  @override
  String get chatOfflineSearch => 'Search indexed messages';

  @override
  String get chatIndexRefresh => 'Rebuild index';

  @override
  String get chatIndexRemove => 'Clear index';

  @override
  String get chatIndexHint =>
      'Rebuild saves visible messages on this device in plain text for the selected folders, target and profile. Results reflect the last build.';

  @override
  String get chatIndexFailed =>
      'Could not update or read the local history index.';

  @override
  String get chatIndexStop => 'Stop indexing';

  @override
  String chatIndexCount(Object count) {
    return '$count sessions indexed';
  }

  @override
  String get agentSearchPartial =>
      'Some sessions were unreadable or truncated.';

  @override
  String get agentDone => 'Completed';

  @override
  String get agentContentError =>
      'Could not load or save this content. Check the network, file type and storage access.';

  @override
  String get agentBrowse => 'Browse anthropics/skills on GitHub';

  @override
  String get agentReviewSkill =>
      'Review the full instructions before adding them. Only this Markdown is saved. Scripts and linked resources are excluded. A skill with the same name will be replaced.';

  @override
  String get agentSkills => 'Skill catalog';

  @override
  String get agentImport => 'Import Markdown skill';

  @override
  String get agentInstall => 'Add to my skills';

  @override
  String get agentInsert => 'Insert in task';

  @override
  String get agentArtifact => 'Preview and share response';

  @override
  String get agentExport => 'Save Markdown';

  @override
  String get agentCopy => 'Copy for sharing';

  @override
  String get chatLaunchAgent => 'Launch agent';

  @override
  String get chatNative => 'Native chat';

  @override
  String get chatDepth => 'Reasoning effort';

  @override
  String get chatUsage => 'Tokens';

  @override
  String get chatPaneSend => 'Send';

  @override
  String get chatPaneThoughts => 'Thinking';

  @override
  String get chatPaneCompacted => 'Context compacted';

  @override
  String get chatPaneEmpty => 'Nothing here yet. Send a message to start.';

  @override
  String get chatPaneUnavailableNoDirectory =>
      'Open a terminal in a folder first.';

  @override
  String get chatPaneUnavailableNoSession =>
      'No agent session recorded for this folder yet. Start one in the terminal.';

  @override
  String get chatPaneUnavailableUnsupported =>
      'This agent stores its session in a format the chat view cannot read yet — use the terminal.';

  @override
  String get chatPaneUnavailableRead =>
      'Could not read the session transcript.';

  @override
  String get chatPaneStop => 'Stop generating';

  @override
  String get chatPaneModel => 'Model';

  @override
  String get chatPaneCommands => 'Slash commands';

  @override
  String get chatPaneSearch => 'Search';

  @override
  String get chatPaneNoResults => 'No matches';

  @override
  String get chatPaneAllow => 'Confirm';

  @override
  String get chatPaneReject => 'Decline';

  @override
  String get chatPaneCancel => 'Cancel';

  @override
  String get chatPaneStartingRpc => 'Connecting to the agent…';

  @override
  String get chatPaneRpcFailed =>
      'Could not connect to the agent. Check the installation on this computer or in WSL, then reopen the pane.';

  @override
  String get chatPaneApproveCommand => 'Allow this command once?';

  @override
  String get chatPaneApproveChanges => 'Allow these file changes once?';

  @override
  String get chatPaneSendFailed =>
      'Could not send the request. Check the connection and try again.';

  @override
  String get chatModeToChat => 'Show conversation';

  @override
  String get chatModeToTerminal => 'Show the terminal';

  @override
  String get chatWorkflowProgress => 'Run progress';

  @override
  String get chatWorkflowTool => 'Tool';

  @override
  String chatWorkflowStoppedCount(int count) {
    return '$count stopped';
  }

  @override
  String get chatWorkflowSubagents => 'Subagents';

  @override
  String get chatWorkflowSubagent => 'Subagent';

  @override
  String chatWorkflowRunningCount(int count) {
    return '$count running';
  }

  @override
  String chatWorkflowCompletedCount(int count) {
    return '$count done';
  }

  @override
  String chatWorkflowFailedCount(int count) {
    return '$count failed';
  }

  @override
  String get chatWorkflowStarting => 'Starting';

  @override
  String get chatWorkflowRunning => 'Working';

  @override
  String get chatWorkflowCompleted => 'Done';

  @override
  String get chatWorkflowFailed => 'Failed';

  @override
  String get chatWorkflowStopped => 'Stopped';

  @override
  String chatWorkflowLastTool(String tool) {
    return 'Last: $tool';
  }

  @override
  String chatWorkflowToolUses(int count) {
    return '$count tool calls';
  }

  @override
  String chatWorkflowTokens(int count) {
    return '$count tokens';
  }

  @override
  String chatWorkflowSeconds(int count) {
    return '${count}s';
  }

  @override
  String get chatWorkflowNoDetail => 'No details yet';

  @override
  String get chatImageThumbnailOpen => 'Open image';

  @override
  String get chatImageGalleryMore => 'More images';

  @override
  String get chatImageViewerClose => 'Close';

  @override
  String get chatImageViewerLoading => 'Loading image…';

  @override
  String get chatImageViewerFailed => 'Could not display this image.';

  @override
  String get chatImageViewerRetry => 'Retry';

  @override
  String get chatImageViewerZoomHint => 'Scroll or pinch to zoom, drag to pan';

  @override
  String get chatTurnChangesChecking => 'Checking changes…';

  @override
  String get chatTurnChangesEmpty => 'No file changes';

  @override
  String get chatTurnChangesFailed => 'Couldn\'t check changes';

  @override
  String get chatTurnChangesHide => 'Hide';

  @override
  String chatTurnChangesMore(int count) {
    return '+$count more';
  }

  @override
  String get chatTurnChangesOpen => 'Source Control';

  @override
  String get chatTurnChangesPartial => 'Partially staged';

  @override
  String get chatTurnChangesRefresh => 'Refresh';

  @override
  String get chatTurnChangesRetry => 'Retry';

  @override
  String get chatTurnChangesShow => 'Show';

  @override
  String get chatTurnChangesSlow => 'Still checking…';

  @override
  String get chatTurnChangesStaged => 'Staged';

  @override
  String chatTurnChangesStagedCount(int count) {
    return '$count staged';
  }

  @override
  String get chatTurnChangesSubmodule => 'Submodule';

  @override
  String chatTurnChangesSubmoduleCount(int count) {
    return '$count submodules';
  }

  @override
  String chatTurnChangesTurnCount(int count) {
    return '$count changed in this turn';
  }

  @override
  String get chatTurnChangesUnstaged => 'Unstaged';

  @override
  String chatTurnChangesUnstagedCount(int count) {
    return '$count unstaged';
  }

  @override
  String get chatTurnChangesUntracked => 'Untracked';

  @override
  String chatTurnChangesUntrackedCount(int count) {
    return '$count untracked';
  }

  @override
  String chatTurnChangesWorktreeCount(int count) {
    return '$count changed in the work tree';
  }

  @override
  String get chatTurnChangesWorktreeHint =>
      'Only the work tree is compared here, so other tasks may have changed these files too.';

  @override
  String get chatPendingTitle => 'Pending requests';

  @override
  String get chatWorktreeChanges => 'Review work tree changes';

  @override
  String get chatPiSteer => 'Steer now';

  @override
  String get chatPiSteerHint => 'Send the draft into the running turn';

  @override
  String get chatPiFollowUp => 'Follow up';

  @override
  String get chatPiFollowUpHint => 'Queue the draft for the next turn';

  @override
  String get chatPiPendingSteers => 'pending steers';

  @override
  String get chatPiPendingFollowUps => 'follow-ups queued';

  @override
  String get chatPiPhaseStarting =>
      'Pi accepted the message. Waiting for it to start…';

  @override
  String get chatPiPhaseUnconfirmed =>
      'Pi accepted the message, but no run was detected. Check the conversation before resending.';

  @override
  String chatPiNumberedOption(String key, String option) {
    return '$key · $option';
  }

  @override
  String get chatPiPhaseRetry => 'Retrying';

  @override
  String get chatPiPhaseCompacting => 'Compacting context';

  @override
  String get agentActivityInbox => 'Activity';

  @override
  String get inboxAll => 'All';

  @override
  String get inboxWorkspaces => 'Workspaces';

  @override
  String get inboxSessions => 'Sessions';

  @override
  String get inboxNoSessions => 'No live sessions';

  @override
  String get inboxNotifications => 'Notifications';

  @override
  String get inboxNeedsYou => 'Needs you';

  @override
  String get inboxUnread => 'Unread';

  @override
  String get inboxRunning => 'Running';

  @override
  String get inboxInterrupted => 'Interrupted';

  @override
  String get inboxSearch => 'Search sessions or workspaces';

  @override
  String get inboxClearRead => 'Clear read';

  @override
  String get inboxMarkUnread => 'Mark unread';

  @override
  String get inboxMarkRead => 'Mark read';

  @override
  String get inboxNoMatches => 'No matching sessions';

  @override
  String get inboxEmpty => 'No recent session activity';

  @override
  String get inboxExpand => 'Show sessions';

  @override
  String get inboxCollapse => 'Hide sessions';

  @override
  String get agentActivityRunning => 'Running';

  @override
  String get agentActivityCompleted => 'Completed';

  @override
  String get agentActivityFailed => 'Failed';

  @override
  String get agentActivityCancelled => 'Cancelled';

  @override
  String get agentActivityUnconfirmed => 'Unconfirmed';

  @override
  String agentActivityMore(int count) {
    return '+$count more';
  }

  @override
  String get chatImageAnnotate => 'Annotate';

  @override
  String get chatAnnotationTitle => 'Annotate screenshot';

  @override
  String get chatAnnotationClose => 'Close';

  @override
  String get chatAnnotationUndo => 'Undo';

  @override
  String get chatAnnotationConfirm => 'Add to message';

  @override
  String get chatAnnotationDrawHint => 'Drag on the image to draw a box';

  @override
  String chatAnnotationNoteLabel(int number) {
    return 'Box $number';
  }

  @override
  String get chatAnnotationNoteHint => 'Note for this box';

  @override
  String get chatAnnotationDelete => 'Delete box';

  @override
  String get chatAnnotationFailed => 'Could not create the annotated image.';

  @override
  String get chatAnnotationFull => 'Could not add the image to the draft.';

  @override
  String get chatAnnotationLimit => 'Too many boxes on this image.';

  @override
  String get chatComposerAssistTemplatesToggle => 'Prompt templates';

  @override
  String get chatComposerAssistTemplateNew => 'New template';

  @override
  String get chatComposerAssistClose => 'Close';

  @override
  String get chatComposerAssistTemplatesEmpty => 'No prompt templates yet';

  @override
  String get chatComposerAssistTemplateInsert => 'Insert into draft';

  @override
  String get chatComposerAssistTemplateDelete => 'Delete template';

  @override
  String get chatComposerAssistTemplateScopeWorkspace => 'Workspace';

  @override
  String get chatComposerAssistTemplateScopeGlobal => 'Global';

  @override
  String get chatComposerAssistTemplateIncomplete =>
      'Title and text are both required';

  @override
  String get chatComposerAssistTemplateTitle => 'Template title';

  @override
  String get chatComposerAssistTemplateBody => 'Template text';

  @override
  String get chatComposerAssistTemplateCancel => 'Cancel';

  @override
  String get chatComposerAssistTemplateSave => 'Save';

  @override
  String get chatPiFork => 'Branch into a new chat';

  @override
  String get chatPiQueueDraft => 'Add to editable queue';

  @override
  String get chatPiStopCurrent => 'Stop this turn and keep the Pi queue';

  @override
  String get chatPiStopRecover =>
      'Stop and move Pi\'s queued text to paused drafts';

  @override
  String get agentGraphTitle => 'Task dependencies';

  @override
  String get agentGraphTaskTitle => 'Task title';

  @override
  String get agentGraphTaskPrompt => 'Task prompt';

  @override
  String get agentGraphDependsOn => 'Depends on';

  @override
  String get agentGraphWorker => 'Worker pane';

  @override
  String get agentGraphAdd => 'Add task';

  @override
  String get agentGraphConcurrency => 'Max parallel tasks';

  @override
  String get agentGraphStart => 'Run graph';

  @override
  String get agentGraphPause => 'Stop scheduling';

  @override
  String get agentGraphRelease => 'Release listeners';

  @override
  String get agentGraphBlocked => 'Waiting for dependencies';

  @override
  String get agentGraphReady => 'Ready';

  @override
  String get agentGraphRunning => 'Running';

  @override
  String get agentGraphCompleted => 'Completed';

  @override
  String get agentGraphFailed => 'Failed';

  @override
  String get agentGraphCancelled => 'Cancelled';

  @override
  String get agentGraphUnconfirmed => 'Unconfirmed';

  @override
  String get agentGraphRetry => 'Retry';

  @override
  String get agentGraphCancel => 'Cancel';

  @override
  String get agentGraphRemove => 'Remove';

  @override
  String get agentGraphEmpty => 'No tasks yet';

  @override
  String get agentGraphInvalid => 'Check the title, prompt and dependencies';

  @override
  String agentGraphAttempt(int number) {
    return 'Attempt $number';
  }

  @override
  String get agentPrecheckSkip => 'Skip when nothing changed';

  @override
  String get agentPrecheckPause => 'Pause after a failure';

  @override
  String get mobileGraphTab => 'Task graph';

  @override
  String get mobileGraphUnsupported =>
      'This desktop version has no task graph. Update KiteTerm on the desktop.';

  @override
  String mobileGraphSummary(int running, int total) {
    return '$running running · $total tasks';
  }

  @override
  String get mobileGraphPaused => 'Scheduling paused';

  @override
  String get mobileGraphActive => 'Scheduling active';

  @override
  String get mobileGraphCreate => 'New task';

  @override
  String get mobileGraphTasks => 'Tasks';

  @override
  String get agentFailedNotificationTitle => 'Agent failed';

  @override
  String get agentFailedNotificationBody =>
      'The agent\'s turn failed. Open the session for details.';

  @override
  String get chatOutboxTitle => 'Queued messages';

  @override
  String get chatOutboxPaused => 'Paused';

  @override
  String get chatOutboxPause => 'Pause';

  @override
  String get chatOutboxResume => 'Resume';

  @override
  String get chatOutboxSendAll => 'Merge & send';

  @override
  String chatOutboxItemLabel(int index) {
    return 'Queued message $index';
  }

  @override
  String get chatOutboxSteerHint => 'Send this queued message now';

  @override
  String get chatOutboxEditHint => 'Edit queued message';

  @override
  String get chatOutboxMoveUpHint => 'Move up';

  @override
  String get chatOutboxMoveDownHint => 'Move down';

  @override
  String get chatOutboxRemoveHint => 'Remove from queue';

  @override
  String get chatOutboxSave => 'Save';

  @override
  String get chatOutboxCancel => 'Cancel';

  @override
  String get chatReviewTitle => 'Diff annotations';

  @override
  String get chatReviewSideLeft => 'Left';

  @override
  String get chatReviewSideRight => 'Right';

  @override
  String get chatReviewSelectHint =>
      'Tap a line, tap another to select a range';

  @override
  String get chatReviewCommentHint => 'What should the agent change?';

  @override
  String get chatReviewAddNote => 'Add note';

  @override
  String get chatReviewDraftLabel => 'Editable draft sent to the agent';

  @override
  String get chatReviewSendToChat => 'Send to chat';

  @override
  String get chatReviewNoTarget => 'No chat pane available';

  @override
  String get chatReviewSent => 'Draft placed in the chat composer';

  @override
  String get chatReviewSendFailed => 'Could not deliver draft';

  @override
  String get chatReviewStaleChanged =>
      'Anchor lines changed since annotating; note rejected';

  @override
  String get chatReviewStaleRemoved =>
      'Anchor lines are gone from the diff; note rejected';

  @override
  String get chatSelectionAdd => 'Add selection to chat draft';

  @override
  String get chatSelectionEmpty => 'Selection is empty';

  @override
  String get chatSelectionNoTarget =>
      'No chat draft available in this workspace';

  @override
  String get chatSelectionInserted => 'Selection added to chat draft';

  @override
  String get chatPiSleepOn =>
      'Sleep this Pi session after 30 minutes in the background';

  @override
  String get chatPiSleepOff => 'Keep this Pi session awake';

  @override
  String get agentGraphIncludeSummaries => 'Pass dependency summaries';

  @override
  String get agentGraphRequireApproval => 'Approve before dispatch';

  @override
  String get agentGraphSummariesTag => 'Summaries';

  @override
  String get agentGraphApprovalTag => 'Needs approval';

  @override
  String get agentGraphAwaitingApproval => 'Awaiting approval';

  @override
  String get agentGraphApprove => 'Approve';

  @override
  String get agentGraphPersist => 'Persist this graph locally';

  @override
  String get agentGraphPersistNotice =>
      'Prompts and required result summaries are saved in plain text on this machine.';

  @override
  String get agentGraphPersistUnavailable =>
      'Local persistence is unavailable.';

  @override
  String get agentGraphSaveFailed => 'Could not save the graph locally.';

  @override
  String get agentGraphRestored =>
      'Graph restored and paused. Assign panes before running. Check interrupted tasks and retry them manually.';

  @override
  String get agentScheduleGitGuard => 'Only send when Git HEAD changes';

  @override
  String get agentScheduleGitGuardHint =>
      'Local repositories only. The first check records HEAD and skips the run. Later checks dispatch only when HEAD changes. Success updates the saved commit. Git errors skip the run.';

  @override
  String get mobileGraphIncludeSummaries =>
      'Include excerpts from dependency replies in this task';

  @override
  String get mobileGraphRequireApproval => 'Require approval before dispatch';

  @override
  String get mobileGraphSharesSummary => 'Includes dependency replies';

  @override
  String get mobileGraphNeedsApproval => 'Approval required';

  @override
  String get mobileGraphAwaitingApproval => 'Waiting for approval';

  @override
  String get mobileGraphApprove => 'Approve';

  @override
  String get mobileGraphNeedsWorker => 'Assign a pane';

  @override
  String get mobileGraphRestored =>
      'Restored from this computer. Scheduling is paused — assign a pane to each task and retry any unconfirmed task.';

  @override
  String get mobileGraphPersistentOn =>
      'Saved on this computer: prompts and needed result summaries are stored as plain text.';

  @override
  String get mobileGraphPersistentOff => 'Not saved on this computer.';

  @override
  String get mobileGraphPersistenceUnavailable =>
      'This desktop version cannot save task graphs.';

  @override
  String get mobileGraphSaveFailed => 'Could not save the task graph.';

  @override
  String get agentWorkspaceTitle => 'Isolated worktree';

  @override
  String get agentWorkspaceCreate => 'Create worktree and Pi pane';

  @override
  String get agentWorkspaceCreateHint =>
      'Creates a new worktree from the committed HEAD only, keeps the original pane open, and keeps the new worktree until you remove it.';

  @override
  String get agentWorkspaceBusy => 'Working…';

  @override
  String get agentWorkspaceRetry => 'Retry';

  @override
  String get agentWorkspaceRefresh => 'Refresh preflight';

  @override
  String get agentWorkspaceFailed => 'Worktree operation failed.';

  @override
  String get agentWorkspaceBranch => 'Branch';

  @override
  String get agentWorkspacePath => 'Path';

  @override
  String get agentWorkspaceTargetBranch => 'Target branch';

  @override
  String get agentWorkspaceTarget => 'Target';

  @override
  String get agentWorkspaceSource => 'Source';

  @override
  String get agentWorkspaceCommitted => 'Committed files';

  @override
  String get agentWorkspacePending => 'Uncommitted files';

  @override
  String get agentWorkspaceConflicts => 'Conflicts';

  @override
  String get agentWorkspaceTruncated => 'File list truncated.';

  @override
  String get agentWorkspaceDirtyReminder =>
      'Uncommitted changes remain. Commit or discard them before fast-forward.';

  @override
  String get agentWorkspaceMerge => 'Fast-forward target branch';

  @override
  String get agentWorkspaceMergeConfirmTitle => 'Confirm fast-forward';

  @override
  String get agentWorkspaceMergeConfirm => 'Fast-forward';

  @override
  String get agentWorkspaceCancel => 'Cancel';

  @override
  String get agentWorkspaceMergeBlocked =>
      'Fast-forward is only available when the graph is paused, the task is completed, both trees are clean and the merge is a fast-forward. Otherwise only preflight is allowed.';

  @override
  String get mobileWorkspacePreview =>
      'Worktree snapshot cached on this computer (read-only)';

  @override
  String get mobileWorkspaceBusy => 'Refreshing the snapshot on this computer…';

  @override
  String get mobileWorkspaceError =>
      'Could not read the worktree on this computer';

  @override
  String mobileWorkspaceBranch(String branch, String target) {
    return 'Branch $branch → $target';
  }

  @override
  String mobileWorkspaceBranchOnly(String branch) {
    return 'Branch $branch';
  }

  @override
  String get mobileWorkspaceMergeUnchanged => 'Nothing to merge';

  @override
  String get mobileWorkspaceMergeFastForward => 'Can fast-forward';

  @override
  String get mobileWorkspaceMergeClean => 'Merges without conflicts';

  @override
  String get mobileWorkspaceMergeConflict => 'Merge conflicts';

  @override
  String get mobileWorkspaceMergeUnavailable => 'Merge state unavailable';

  @override
  String mobileWorkspaceCommitted(int count) {
    return 'Committed: $count';
  }

  @override
  String mobileWorkspacePending(int count) {
    return 'Pending: $count';
  }

  @override
  String mobileWorkspaceConflicts(int count) {
    return 'Conflicts: $count';
  }

  @override
  String get mobileWorkspaceSourceDirty =>
      'Source checkout has uncommitted changes';

  @override
  String get mobileWorkspaceTruncated => 'The computer truncated the file list';

  @override
  String get chatPiForkHistory => 'Branch from a message';

  @override
  String get chatPiForkHistoryTitle => 'Choose a message to branch from';

  @override
  String get chatPiForkHistoryHint =>
      'The branch keeps the conversation before the selected message. The message itself is excluded.';

  @override
  String get chatPiForkHistoryEmpty => 'No user messages to branch from yet.';

  @override
  String get chatPiForkHistoryFailed => 'Could not load the message history.';

  @override
  String get chatPiForkHistoryPick => 'Branch here';

  @override
  String get chatPiForkHistoryCancel => 'Cancel';

  @override
  String get agentGraphTemplates => 'Task templates';

  @override
  String get agentGraphTemplateName => 'Template name';

  @override
  String get agentGraphTemplateSave => 'Save as template';

  @override
  String get agentGraphTemplatePlaintext =>
      'Template names, task titles and prompts are saved in plain text on this machine.';

  @override
  String get agentGraphTemplateInvalid =>
      'Enter a template name and add at least one task first.';

  @override
  String get agentGraphTemplateSaveFailed =>
      'Could not save the template locally.';

  @override
  String get agentGraphTemplateEmpty => 'No saved templates yet';

  @override
  String get agentGraphTemplateApply => 'Apply to graph';

  @override
  String get agentGraphTemplateApplied => 'Template tasks added to the graph';

  @override
  String get agentGraphTemplateApplyFailed =>
      'Could not apply the template. Pause the graph and wait for workspace changes to finish.';

  @override
  String get agentGraphTemplateDelete => 'Delete template';

  @override
  String get terminalCommandsMenuLabel => 'Command library…';

  @override
  String get terminalCommandsTitle => 'Terminal command library';

  @override
  String get terminalCommandsPlainTextHint =>
      'Saved per workspace as plain text on this device. Never save passwords, tokens, or other credentials.';

  @override
  String get terminalCommandsPasteHint =>
      'Choosing a command only types it into the terminal input line — nothing runs until you press Enter.';

  @override
  String get terminalCommandsNameLabel => 'Name';

  @override
  String get terminalCommandsNameHint => 'e.g. List changed files';

  @override
  String get terminalCommandsCommandLabel => 'Command';

  @override
  String get terminalCommandsCommandHint => 'Single line, no line breaks';

  @override
  String get terminalCommandsSave => 'Save';

  @override
  String get terminalCommandsSaveFailed => 'Couldn\'t save the command';

  @override
  String get terminalCommandsClose => 'Close';

  @override
  String get terminalCommandsEdit => 'Edit';

  @override
  String get terminalCommandsUse => 'Type into terminal';

  @override
  String get terminalCommandsDelete => 'Delete';

  @override
  String get terminalCommandsDeleteFailed => 'Couldn\'t delete the command';

  @override
  String get terminalCommandsEmpty =>
      'No saved commands in this workspace yet.';

  @override
  String get terminalCommandsLimitReached =>
      'This workspace already holds 30 commands — delete one to save another.';

  @override
  String get terminalCommandsEditing => 'Editing a saved command';

  @override
  String get terminalCommandsCancelEdit => 'Cancel';

  @override
  String get terminalCommandsErrorNameRequired => 'Enter a name';

  @override
  String get terminalCommandsErrorCommandRequired => 'Enter a command';

  @override
  String get terminalCommandsErrorUnsafe =>
      'Line breaks and control characters aren\'t allowed';

  @override
  String get terminalCommandsErrorNameTooLong =>
      'Name must be 60 characters or fewer';

  @override
  String get terminalCommandsErrorCommandTooLong =>
      'Command must be 2000 characters or fewer';

  @override
  String get terminalCommandsUnavailable =>
      'That terminal is no longer available — nothing was typed';

  @override
  String get agentGraphTimelineTitle => 'Execution timeline';

  @override
  String agentGraphTimelineLayer(Object index) {
    return 'Layer $index';
  }

  @override
  String agentGraphTimelineParallelHint(Object count) {
    return '$count tasks in this layer can run in parallel';
  }

  @override
  String get agentGraphTimelineUnresolvedLayer => 'Unresolved dependencies';

  @override
  String get agentGraphTimelineNoAttempts => 'No attempts yet';

  @override
  String agentGraphTimelineHiddenLayers(Object count) {
    return '$count more layers not shown';
  }

  @override
  String agentGraphTimelineHiddenTasks(Object count) {
    return '$count more tasks not shown';
  }

  @override
  String agentGraphTimelineHiddenAttempts(Object count) {
    return '$count earlier attempts not shown';
  }

  @override
  String get chatSideQuestion => 'Side question';

  @override
  String get chatSideQuestionHint =>
      'Ask in a new Pi pane in the same directory while this task continues. If available, up to 1,200 characters of the last completed reply will be included. Both panes can edit the same files.';

  @override
  String get chatSideQuestionFieldLabel => 'Your question';

  @override
  String get chatSideQuestionFieldHint => 'Enter adds a new line.';

  @override
  String get chatSideQuestionConfirm => 'New & ask';

  @override
  String get chatSideQuestionTooLong =>
      'Keep the question within 8000 characters.';

  @override
  String get chatSideQuestionCommandNotAllowed =>
      'Questions starting with / or ! are treated as commands. Remove the leading / or ! first.';

  @override
  String get chatSideQuestionFailed =>
      'Could not start the side question. Check the new pane and avoid asking twice.';

  @override
  String get agentGraphAssignmentTitle => 'Assign idle panes';

  @override
  String get agentGraphAssignmentHint =>
      'Choose ready idle panes, then preview which unbound task goes to each.';

  @override
  String get agentGraphAssignmentOnlyAssign =>
      'This only assigns tasks to panes. Nothing is retried, approved or run.';

  @override
  String get agentGraphAssignmentSharedDirectory =>
      'Panes may share the same working directory, so tasks on different panes can edit the same files.';

  @override
  String get agentGraphAssignmentNoPanes =>
      'No ready idle panes in this workspace.';

  @override
  String get agentGraphAssignmentPreviewTitle => 'Assignment preview';

  @override
  String agentGraphAssignmentPreviewRow(Object pane, Object task) {
    return '$task → $pane';
  }

  @override
  String get agentGraphAssignmentPreviewEmpty =>
      'Select at least one pane to preview assignments.';

  @override
  String get agentGraphAssignmentConfirm => 'Assign tasks';

  @override
  String get agentGraphAssignmentRefresh => 'Regenerate preview';

  @override
  String get agentGraphAssignmentStale =>
      'The preview is no longer valid. Regenerate it before assigning.';

  @override
  String get agentGraphTemplateScopePrivate => 'This device · private';

  @override
  String get agentGraphTemplateScopeWorkspace => 'This workspace · paired';

  @override
  String get agentGraphTemplateScopePrivateHint =>
      'These templates stay on this device. Paired devices cannot see them.';

  @override
  String get agentGraphTemplateScopeSharedHint =>
      'Paired devices can add, apply and delete templates in this workspace. To share a private template, apply it to a graph and save that graph here.';

  @override
  String get agentGraphTemplateScopeSharedPlaintext =>
      'Template names, task titles and prompts are stored in plain text for this workspace, and paired devices can add, apply or delete them.';

  @override
  String get mobileGraphTemplateTitle => 'Task templates';

  @override
  String get mobileGraphTemplateUnavailable =>
      'This desktop version cannot manage task templates.';

  @override
  String get mobileGraphTemplateLoading => 'Loading templates…';

  @override
  String get mobileGraphTemplateEmpty => 'No saved templates yet.';

  @override
  String get mobileGraphTemplateLoadFailed => 'Could not load templates.';

  @override
  String get mobileGraphTemplateStale =>
      'The graph or template list changed. Refresh before continuing.';

  @override
  String get mobileGraphTemplateRefresh => 'Refresh';

  @override
  String get mobileGraphTemplateRefreshFailed =>
      'Could not refresh the task graph.';

  @override
  String get mobileGraphTemplateNameHint => 'Template name';

  @override
  String get mobileGraphTemplateSave => 'Save current graph';

  @override
  String get mobileGraphTemplateNeedTasks =>
      'Add a task before saving a template.';

  @override
  String get mobileGraphTemplateNameRequired => 'Enter a template name.';

  @override
  String get mobileGraphTemplateNameTooLong => 'Template name is too long.';

  @override
  String get mobileGraphTemplateSaveNotice =>
      'The computer saves task titles and prompts in plain text. Paired devices can apply or delete these workspace templates.';

  @override
  String get mobileGraphTemplateSaveFailed => 'Could not save the template.';

  @override
  String get mobileGraphTemplateSaved => 'Template saved.';

  @override
  String get mobileGraphTemplateApply => 'Apply';

  @override
  String get mobileGraphTemplateDelete => 'Delete';

  @override
  String get mobileGraphTemplateApplied => 'Template applied.';

  @override
  String get mobileGraphTemplateApplyFailed => 'Could not apply the template.';

  @override
  String get mobileGraphTemplateDeleted => 'Template deleted.';

  @override
  String get mobileGraphTemplateDeleteFailed =>
      'Could not delete the template.';

  @override
  String get mobileGraphTemplateNeedPaused =>
      'Pause scheduling before applying a template.';

  @override
  String get mobileGraphTemplateWorkspaceBusy =>
      'A work tree operation is still running. Try again when it finishes.';

  @override
  String get mobileGraphTemplateTooMany =>
      'Applying would exceed the 50-task limit.';

  @override
  String get mobileGraphTemplateApplyConfirmTitle => 'Apply template?';

  @override
  String get mobileGraphTemplateApplyConfirmBody =>
      'This adds tasks to the current graph. Assign panes before starting the graph.';

  @override
  String get mobileGraphTemplateDeleteConfirmTitle => 'Delete template?';

  @override
  String get mobileGraphTemplateDeleteConfirmBody =>
      'This template is removed from this computer. This cannot be undone.';

  @override
  String get mobileGraphTemplateCancel => 'Cancel';

  @override
  String get mobileGraphTemplateConfirm => 'Confirm';

  @override
  String get mobileGraphTemplateTaskUnit => 'tasks';

  @override
  String get agentWorkspaceDiffHint =>
      'Select a file to preview its read-only diff.';

  @override
  String get agentWorkspaceDiffTitle => 'Read-only file diff';

  @override
  String get agentWorkspaceDiffClose => 'Close';

  @override
  String get agentWorkspaceDiffLoading => 'Loading diff…';

  @override
  String get agentWorkspaceDiffFailed =>
      'This file cannot be previewed (untracked or sensitive file).';

  @override
  String get agentWorkspaceDiffBinary =>
      'Binary file — no text diff available.';

  @override
  String get agentWorkspaceDiffTruncated =>
      'Diff truncated — only the beginning is shown.';

  @override
  String get agentWorkspaceDiffEmpty => 'No textual changes to show.';

  @override
  String get agentWorkspaceDiffStale =>
      'The workspace report changed. Reopen the diff.';

  @override
  String get agentWorkspaceDiffBase => 'Base commit';

  @override
  String get agentWorkspaceDiffTaskCommit => 'Task commit';

  @override
  String get agentWorkspaceDiffTaskHead => 'Task HEAD';

  @override
  String get agentWorkspaceDiffTargetCommit => 'Target commit';

  @override
  String get agentWorkspaceDiffCommittedHint => 'Base commit → task commit';

  @override
  String get agentWorkspaceDiffPendingHint =>
      'Task HEAD → current tracked file content';

  @override
  String get agentWorkspaceDiffConflictHint =>
      'Target commit → task commit (conflict preview, not the merged result)';

  @override
  String get mobileGraphAssignmentTitle => 'Task assignment';

  @override
  String get mobileGraphAssignmentUnavailable =>
      'This desktop version cannot assign panes from here.';

  @override
  String get mobileGraphAssignmentNotice =>
      'All panes share this workspace directory. Assigning only matches tasks to panes and never starts them.';

  @override
  String get mobileGraphAssignmentSelectHint =>
      'Select panes in the order they should be matched.';

  @override
  String get mobileGraphAssignmentPane => 'Pane';

  @override
  String get mobileGraphAssignmentTask => 'Task';

  @override
  String get mobileGraphAssignmentPreview => 'Preview';

  @override
  String get mobileGraphAssignmentApply => 'Apply assignment';

  @override
  String get mobileGraphAssignmentPreviewing => 'Building preview…';

  @override
  String get mobileGraphAssignmentPreviewFailed =>
      'Could not build the preview. Refresh and try again.';

  @override
  String get mobileGraphAssignmentApplyFailed =>
      'Could not apply the assignment. Refresh and try again.';

  @override
  String get mobileGraphAssignmentRefreshFailed =>
      'The assignment was applied, but the graph could not be refreshed. Refresh and try again.';

  @override
  String get mobileGraphAssignmentStale =>
      'The graph changed, so the preview was discarded. Preview again.';

  @override
  String get mobileGraphAssignmentApplied => 'Assignment applied.';

  @override
  String get mobileGraphAssignmentConfirmTitle => 'Apply this assignment?';

  @override
  String get mobileGraphAssignmentConfirmBody =>
      'Check each task and pane below. Nothing starts automatically.';

  @override
  String get mobileGraphAssignmentEmpty => 'No tasks to assign.';

  @override
  String get mobileGraphAssignmentNoPanes => 'No panes to assign.';

  @override
  String get mobileGraphAssignmentNeedPaused =>
      'Pause scheduling and wait for running tasks before assigning panes.';

  @override
  String get portsTitle => 'Ports';

  @override
  String get portsRefresh => 'Refresh';

  @override
  String get portsNoPorts => 'No listening ports found.';

  @override
  String get portsScanning => 'Scanning ports…';

  @override
  String get portsLoadFailed => 'Could not scan ports.';

  @override
  String get portsLocal => 'Local';

  @override
  String get portsRemote => 'Remote';

  @override
  String get portsForward => 'Forward';

  @override
  String get portsStopForward => 'Stop forwarding';

  @override
  String get portsForwardTitle => 'Forward port';

  @override
  String get portsLocalPort => 'Local port';

  @override
  String get portsRemoteHost => 'Remote host';

  @override
  String get portsRemotePort => 'Remote port';

  @override
  String get portsForwardAdd => 'Start forwarding';

  @override
  String get portsForwardStarted => 'Forwarding started.';

  @override
  String get portsForwardFailed => 'Could not start forwarding.';

  @override
  String get portsInvalidPort => 'Enter a port between 1 and 65535.';

  @override
  String get portsProcess => 'Process';

  @override
  String get portsAddress => 'Address';

  @override
  String get portsActiveForwards => 'Active forwards';

  @override
  String get portsProtocolTcp => 'TCP';

  @override
  String get portsProtocolUdp => 'UDP';

  @override
  String get portsCancel => 'Cancel';

  @override
  String get portsVisibilityHint =>
      'Show listening ports and SSH port forwarding.';

  @override
  String get scmContinuous => 'Review all files';

  @override
  String get scmSingleFile => 'Review selected file';

  @override
  String get scmStatusChanged =>
      'Git state changed. Review the refreshed changes and try again.';

  @override
  String get scmDesktopTabLocal => 'Changes';

  @override
  String get scmDesktopTabCompare => 'Compare';

  @override
  String get scmDesktopTabHistory => 'History';

  @override
  String get scmDesktopUpstreamLabel => 'Upstream';

  @override
  String get scmDesktopNoUpstream => 'No upstream';

  @override
  String get scmDesktopDetachedHead => 'Detached HEAD';

  @override
  String get scmDesktopMoreActions => 'More actions';

  @override
  String get scmDesktopPublish => 'Publish branch';

  @override
  String get scmDesktopPullFastForward => 'Pull (fast-forward)';

  @override
  String get scmDesktopDiverged => 'Diverged — needs attention';

  @override
  String get scmDesktopDivergedHint =>
      'Local and remote branches diverged. Resolve manually — no automatic merge or force push.';

  @override
  String get scmDesktopSynced => 'Up to date';

  @override
  String get scmDesktopResolveConflicts => 'Resolve conflicts';

  @override
  String get scmDesktopConflictHint => 'Resolve conflicts before committing.';

  @override
  String get scmDesktopCommitStaged => 'Commit staged';

  @override
  String get scmListSearchHint => 'Filter by file or path';

  @override
  String get scmListSearchClear => 'Clear filter';

  @override
  String get scmListGroupConflicts => 'Conflicts';

  @override
  String get scmListGroupStaged => 'Staged';

  @override
  String get scmListGroupUnstaged => 'Unstaged';

  @override
  String get scmListGroupUntracked => 'Untracked';

  @override
  String get scmListNoMatches => 'No matching changes';

  @override
  String get scmListSelectedCount => 'Selected';

  @override
  String get scmListStageSelected => 'Stage selected changes';

  @override
  String get scmListUnstageSelected => 'Unstage selected changes';

  @override
  String get scmListDiscardSelected => 'Discard selected changes';

  @override
  String get scmListClearSelection => 'Clear selection';

  @override
  String get scmListDiscardSelectedConfirmTitle => 'Discard selected changes?';

  @override
  String get scmListDiscardSelectedConfirmBody =>
      'All changes in the selected files will be discarded. This cannot be undone.';

  @override
  String get scmListConflictHint =>
      'Resolve this conflict in the editor before staging or discarding';

  @override
  String get scmPAndMore => '…and more files';

  @override
  String get scmPClearSelection => 'Clear';

  @override
  String get scmPCommitConfirm => 'Commit staged changes?';

  @override
  String get scmPCommitDiffScope => 'Changes introduced by this commit';

  @override
  String get scmPCommitFiles => 'Changed files';

  @override
  String get scmPCommitFilesEmpty => 'This commit has no changed files.';

  @override
  String get scmPCommitMessageRequired => 'Enter a commit message.';

  @override
  String get scmPCommitTooLong =>
      'Commit message must be at most 4000 characters.';

  @override
  String get scmPConflict =>
      'Unresolved merge conflicts must be handled on the desktop.';

  @override
  String get scmPConflicts =>
      'This repository has unresolved conflicts. Resolve them on the desktop.';

  @override
  String get scmPDone => 'Done';

  @override
  String get scmPHistory => 'History';

  @override
  String get scmPHistoryEmpty => 'No commits yet.';

  @override
  String get scmPHistoryMore => 'Load more';

  @override
  String get scmPLegacyDiffScope => 'Whole file vs HEAD (older desktop)';

  @override
  String get scmPLegacyNotice =>
      'This desktop version only supports staging files and whole-file diffs against HEAD.';

  @override
  String get scmPNoUpstream => 'No upstream';

  @override
  String get scmPNothingStaged => 'Stage changes before committing.';

  @override
  String get scmPPullConfirmBody =>
      'Only a fast-forward pull runs on the desktop.';

  @override
  String get scmPPullConfirmTitle => 'Pull (fast-forward only)?';

  @override
  String get scmPPushConfirmBody => 'Pushes the current branch without force.';

  @override
  String get scmPPushNeedsUpstream =>
      'Push needs an upstream branch; set one on the desktop.';

  @override
  String get scmPRejected => 'The desktop rejected this action.';

  @override
  String get scmPSelected => 'Selected';

  @override
  String get scmPStageSelected => 'Stage selected';

  @override
  String get scmPStageSelectedConfirm => 'Stage selected files?';

  @override
  String get scmPStagedDiffScope => 'Staged changes (index vs HEAD)';

  @override
  String get scmPStale => 'State expired. Refreshed — review and try again.';

  @override
  String get scmPStaleRead => 'State expired. Refresh to continue.';

  @override
  String get scmPTruncatedDiff => 'Diff is truncated.';

  @override
  String get scmPTruncatedList => 'File list is truncated.';

  @override
  String get scmPUnstageSelected => 'Unstage selected';

  @override
  String get scmPUnstageSelectedConfirm => 'Unstage selected files?';

  @override
  String get scmPUnstagedDiffScope => 'Working tree changes (vs staged index)';

  @override
  String get scmPUnsupported => 'Older desktop does not support this action.';

  @override
  String get scmPUpstream => 'Upstream';

  @override
  String get scmReviewCombinedTitle => 'Review changes';

  @override
  String get scmReviewStageFile => 'Stage file';

  @override
  String get scmReviewUnstageFile => 'Unstage file';

  @override
  String get scmReviewSelectFile => 'Select a file to see its diff';

  @override
  String get scmReviewDiffLoadFailed => 'Could not load this diff';

  @override
  String get scmReviewRetry => 'Retry';

  @override
  String get scmReviewHistoryTitle => 'Commit history';

  @override
  String get scmReviewCompareTitle => 'Compare branches';

  @override
  String get scmReviewHistoryEmpty => 'No commits yet';

  @override
  String get scmReviewHistoryFailed => 'Could not load commit history';

  @override
  String get scmReviewCompareFailed => 'Could not compare branches';

  @override
  String get scmReviewLoadMore => 'Load more';

  @override
  String get scmReviewLoadingMore => 'Loading…';

  @override
  String get scmReviewSelectCommit => 'Select a commit to see its changes';

  @override
  String get scmReviewCompareBaseLabel => 'Base branch';

  @override
  String get scmReviewCompareEmpty => 'No differences from the base branch';

  @override
  String get scmReviewNoBaseBranch => 'No base branch to compare';

  @override
  String get scmAiTitle => 'AI commit message';

  @override
  String get scmAiGenerate => 'Generate';

  @override
  String get scmAiGenerating => 'Generating a commit message with Pi…';

  @override
  String get scmAiCancel => 'Cancel';

  @override
  String get scmAiClose => 'Close';

  @override
  String get scmAiApply => 'Apply to draft';

  @override
  String get scmAiRegenerate => 'Regenerate';

  @override
  String get scmAiRetry => 'Retry';

  @override
  String get scmAiRefreshPreview => 'Refresh preview';

  @override
  String get scmAiPreparing => 'Reading staged changes…';

  @override
  String get scmAiPreviewTitle => 'Text sent to the model';

  @override
  String get scmAiSystemPromptLabel => 'System prompt';

  @override
  String get scmAiPromptLabel => 'Prompt (sent on stdin)';

  @override
  String get scmAiIncludedFilesLabel => 'Included files';

  @override
  String get scmAiSkippedSensitiveLabel => 'Skipped sensitive files';

  @override
  String get scmAiRiskNotice =>
      'Nothing has been sent yet. Generating passes the text above to your installed Pi CLI and its configured model provider, so this diff leaves this machine. Pi runs without sessions, tools, extensions or project context files.';

  @override
  String get scmAiTruncatedNotice =>
      'The diff was truncated to fit the size limit.';

  @override
  String get scmAiRedactedNotice =>
      'Secret-looking lines were redacted before sending.';

  @override
  String get scmAiResultLabel => 'Generated message (editable)';

  @override
  String get scmAiNoAutoCommitNotice =>
      'Applying only fills the commit draft. Nothing is committed automatically.';

  @override
  String get scmAiApplied => 'Applied to the commit draft.';

  @override
  String get scmAiStaleStaged =>
      'Staged changes changed. Refresh the preview and generate again.';

  @override
  String get scmAiRepoChanged =>
      'The repository changed. This dialog is no longer valid.';

  @override
  String get scmAiNoStagedChanges => 'No staged changes to describe.';

  @override
  String get scmAiPiUnavailable =>
      'Pi CLI was not found. Install Pi or add it to PATH.';

  @override
  String get scmAiTimedOut =>
      'The model request timed out. Nothing was changed.';

  @override
  String get scmAiCancelled => 'Generation cancelled.';

  @override
  String get scmAiEmptyResponse => 'The model returned an empty message.';

  @override
  String get scmAiFailed => 'Could not generate a commit message.';

  @override
  String get scmAiLoadFailed => 'Could not read the staged changes.';

  @override
  String get scmAiDraftChangedTitle => 'Commit draft changed';

  @override
  String get scmAiDraftChangedBody =>
      'The commit draft was edited after this dialog opened. Replace it with the generated message?';

  @override
  String get scmAiDraftReplace => 'Replace draft';

  @override
  String get scmAiDraftKeep => 'Keep draft';

  @override
  String get scmManageRemotes => 'Manage remote branches';

  @override
  String get scmSuggestMessage => 'Draft commit message with Pi';

  @override
  String get scmSelectStage => 'Stage selected hunks or lines';

  @override
  String get scmSelectUnstage => 'Unstage selected hunks or lines';

  @override
  String get scmPatchTitleStage => 'Select lines to stage';

  @override
  String get scmPatchTitleUnstage => 'Select lines to unstage';

  @override
  String get scmPatchSelectAll => 'Select all';

  @override
  String get scmPatchClearSelection => 'Clear';

  @override
  String get scmPatchSelectHunk => 'Select this block';

  @override
  String get scmPatchRefresh => 'Refresh';

  @override
  String get scmPatchCancel => 'Cancel';

  @override
  String get scmPatchClose => 'Close';

  @override
  String get scmPatchApplyStage => 'Stage selected';

  @override
  String get scmPatchApplyUnstage => 'Unstage selected';

  @override
  String get scmPatchLoading => 'Loading changes…';

  @override
  String get scmPatchLoadFailed => 'Could not load this file\'s changes';

  @override
  String get scmPatchUnsupported => 'This file cannot be staged line by line';

  @override
  String get scmPatchEmpty => 'No selectable changes in this file';

  @override
  String get scmPatchStale =>
      'This file changed since it was loaded. Refresh and try again.';

  @override
  String get scmPatchApplyFailed => 'Could not apply the selected lines';

  @override
  String get scmRemoteTitle => 'Remote branches';

  @override
  String get scmRemoteSearchHint => 'Search remotes or branches';

  @override
  String get scmRemoteRefresh => 'Refresh';

  @override
  String get scmRemoteClose => 'Close';

  @override
  String get scmRemoteRetry => 'Retry';

  @override
  String get scmRemoteLoadFailed =>
      'Could not load branches for this repository.';

  @override
  String get scmRemoteActionFailed => 'The operation could not be completed.';

  @override
  String get scmRemoteStale =>
      'The repository changed. Reloaded — review and try again.';

  @override
  String get scmRemoteCancel => 'Cancel';

  @override
  String get scmRemoteSectionRemote => 'Remote branches';

  @override
  String get scmRemoteSectionLocal => 'Local branches';

  @override
  String get scmRemoteSectionPublish => 'Publish current branch';

  @override
  String get scmRemoteFetch => 'Fetch';

  @override
  String get scmRemoteFetchConfirmBody =>
      'Updates the remote-tracking branches of this remote only. Local branches, staged changes and history are untouched.';

  @override
  String get scmRemoteCheckout => 'Checkout';

  @override
  String get scmRemoteCheckoutConfirmTitle =>
      'Create and switch to a tracking branch?';

  @override
  String get scmRemoteCheckoutConfirmBody =>
      'Creates a new local branch tracking this remote branch and switches to it. An existing local branch is never overwritten.';

  @override
  String get scmRemoteLocalBranchName => 'Local branch name';

  @override
  String get scmRemoteSetUpstream => 'Set upstream';

  @override
  String get scmRemoteSetUpstreamTitle => 'Set upstream';

  @override
  String get scmRemoteSetUpstreamConfirmBody =>
      'Points this local branch at the chosen remote branch as its upstream. Nothing is pushed or merged.';

  @override
  String get scmRemoteUnsetUpstream => 'Unset upstream';

  @override
  String get scmRemoteUnsetUpstreamConfirmBody =>
      'Removes the upstream configuration from this local branch. Nothing else changes.';

  @override
  String get scmRemotePublish => 'Publish';

  @override
  String get scmRemotePublishTitle => 'Publish current branch';

  @override
  String get scmRemotePublishConfirmBody =>
      'Pushes the current branch to this remote and sets its upstream. Never forced: if the remote branch cannot be fast-forwarded, the push is rejected and nothing changes.';

  @override
  String get scmRemoteCurrent => 'Current';

  @override
  String get scmRemoteCurrentBranch => 'Current branch';

  @override
  String get scmRemoteNoUpstream => 'No upstream';

  @override
  String get scmRemoteDetached =>
      'Detached HEAD — checkout a branch to publish.';

  @override
  String get scmRemoteNoRemotes => 'No remotes configured.';

  @override
  String get scmRemoteNoBranches => 'No branches match the search.';

  @override
  String get scmRemoteNoLocalBranches => 'No local branches match the search.';

  @override
  String get scmRemoteErrInvalidRoot => 'This repository path is unavailable.';

  @override
  String get scmRemoteErrNotRepository =>
      'This folder is not a Git repository.';

  @override
  String get scmRemoteErrInvalidName =>
      'This branch or remote name is not valid.';

  @override
  String get scmRemoteErrNameRequired => 'Enter a branch name.';

  @override
  String get scmRemoteErrNoSuchRemote => 'That remote no longer exists.';

  @override
  String get scmRemoteErrNoSuchRemoteBranch =>
      'That remote branch no longer exists.';

  @override
  String get scmRemoteErrLocalBranchExists =>
      'A local branch with this name already exists. Choose another name.';

  @override
  String get scmRemoteErrNoSuchLocalBranch =>
      'That local branch no longer exists.';

  @override
  String get scmRemoteErrNoUpstream => 'This branch has no upstream to remove.';

  @override
  String get scmRemoteErrDetached => 'A detached HEAD cannot be published.';

  @override
  String get scmOpenConflicts => 'Resolve conflicts';

  @override
  String get scmOpenStash => 'Manage stashes';

  @override
  String get scmOpenRevision => 'Cherry-pick or revert';

  @override
  String get scmOpenInspect => 'Review changes with Pi';

  @override
  String get scmOpenPullRequests => 'GitHub pull requests';

  @override
  String get scmInspectTitle => 'AI code review';

  @override
  String get scmInspectScopeLabel => 'Review scope';

  @override
  String get scmInspectScopeStaged => 'Staged changes';

  @override
  String get scmInspectScopeUnstaged => 'Unstaged changes';

  @override
  String get scmInspectPreparing => 'Reading local changes…';

  @override
  String get scmInspectRiskNotice =>
      'Nothing has been sent yet. Reviewing passes the text above to your local Pi CLI and its configured model provider, and the reply stays in this dialog.';

  @override
  String get scmInspectGenerating => 'Reviewing with Pi…';

  @override
  String get scmInspectPendingTitle => 'Text to be sent';

  @override
  String get scmInspectSystemPromptLabel => 'System prompt';

  @override
  String get scmInspectPromptLabel => 'Prompt (sent on stdin)';

  @override
  String get scmInspectIncludedFilesLabel => 'Included files';

  @override
  String get scmInspectSkippedSensitiveLabel => 'Skipped sensitive files';

  @override
  String get scmInspectTruncatedNotice =>
      'The diff was truncated to fit the size limit.';

  @override
  String get scmInspectRedactedNotice =>
      'Secret-looking lines were redacted before sending.';

  @override
  String get scmInspectStaleDiff =>
      'The local changes changed. Refresh the preview before sending.';

  @override
  String get scmInspectConsentLabel =>
      'I agree to send the text above to the local Pi CLI';

  @override
  String get scmInspectStart => 'Start review';

  @override
  String get scmInspectCancel => 'Cancel';

  @override
  String get scmInspectClose => 'Close';

  @override
  String get scmInspectRefreshPreview => 'Refresh preview';

  @override
  String get scmInspectRetry => 'Retry';

  @override
  String get scmInspectRegenerate => 'Review again';

  @override
  String get scmInspectCopy => 'Copy review';

  @override
  String get scmInspectCopied => 'Review copied.';

  @override
  String get scmInspectResultTitle => 'Review result';

  @override
  String get scmInspectReadOnlyNotice =>
      'Read-only review: the reply is only shown and copied here. Nothing is applied, executed, committed, or posted anywhere.';

  @override
  String get scmInspectNoFindings => 'No readable review content was returned.';

  @override
  String get scmInspectNoChanges => 'No local changes to review in this scope.';

  @override
  String get scmInspectAllFiltered =>
      'Every change was filtered out as sensitive.';

  @override
  String get scmInspectUnreadable => 'Could not read the local changes.';

  @override
  String get scmInspectPiUnavailable =>
      'Pi CLI was not found. Install Pi or add it to PATH.';

  @override
  String get scmInspectTimedOut =>
      'The review request timed out. Nothing was changed.';

  @override
  String get scmInspectCancelled => 'Review cancelled.';

  @override
  String get scmInspectEmptyResponse => 'The model returned an empty review.';

  @override
  String get scmInspectRepoChanged =>
      'The repository changed. This dialog is no longer valid.';

  @override
  String get scmInspectFailed => 'Could not complete the review.';

  @override
  String get scmPhonePatchLines => 'Select lines';

  @override
  String get scmPhoneStageLines => 'Stage selected lines';

  @override
  String get scmPhoneUnstageLines => 'Unstage selected lines';

  @override
  String get scmPhonePreview => 'Preview';

  @override
  String get scmPhonePreviewTitle => 'Patch preview';

  @override
  String get scmPhonePreviewFailed =>
      'This selection cannot be applied line by line. Select whole blocks instead.';

  @override
  String get scmPhoneSelectedLines => 'Selected lines';

  @override
  String get scmPhoneConfirmStageLines =>
      'Stage the selected lines of this file?';

  @override
  String get scmPhoneConfirmUnstageLines =>
      'Unstage the selected lines of this file?';

  @override
  String get scmPhonePatchStale =>
      'Selection expired. The diff was reloaded — select the lines again.';

  @override
  String get scmPhonePatchApplied => 'Selected lines applied.';

  @override
  String get scmPhonePatchUnsupported =>
      'This file cannot be staged line by line.';

  @override
  String get scmPhonePatchEmpty => 'No selectable changes in this file.';

  @override
  String get scmPhoneNoLines => 'Select at least one line.';

  @override
  String get scmPhoneTooManyLines => 'Too many lines selected.';

  @override
  String get scmPrTitle => 'GitHub pull requests';

  @override
  String get scmPrRefresh => 'Refresh';

  @override
  String get scmPrClose => 'Close';

  @override
  String get scmPrRetry => 'Retry';

  @override
  String get scmPrCancel => 'Cancel';

  @override
  String get scmPrLoadFailed => 'Could not load pull requests';

  @override
  String get scmPrEmpty => 'No open pull requests';

  @override
  String get scmPrRepoLabel => 'Repository';

  @override
  String get scmPrBaseBranch => 'Base branch';

  @override
  String get scmPrHeadBranch => 'Head branch';

  @override
  String get scmPrHeadCommit => 'Head commit';

  @override
  String get scmPrTitleLabel => 'Title';

  @override
  String get scmPrBodyLabel => 'Description';

  @override
  String get scmPrDraft => 'Draft';

  @override
  String get scmPrCreate => 'Create pull request';

  @override
  String get scmPrCreateConfirmTitle => 'Create pull request?';

  @override
  String get scmPrCreateConfirmBody =>
      'A pull request will be created on GitHub for this repository.';

  @override
  String get scmPrCreateSubmit => 'Create';

  @override
  String get scmPrSelectHint => 'Select a pull request to view its details';

  @override
  String get scmPrLoadingDetail => 'Loading pull request…';

  @override
  String get scmPrDiff => 'Diff';

  @override
  String get scmPrDiffEmpty => 'No diff available';

  @override
  String get scmPrAuthor => 'Author';

  @override
  String get scmPrStateOpen => 'Open';

  @override
  String get scmPrChanges => 'Changed files';

  @override
  String get scmPrReviewComment => 'Comment';

  @override
  String get scmPrReviewApprove => 'Approve';

  @override
  String get scmPrReviewRequestChanges => 'Request changes';

  @override
  String get scmPrReviewBodyLabel => 'Review comment';

  @override
  String get scmPrReviewConfirmTitle => 'Submit review for';

  @override
  String get scmPrReviewConfirmBody => 'The review will be posted to GitHub.';

  @override
  String get scmPrMerge => 'Merge';

  @override
  String get scmPrMergeConfirmTitle => 'Merge pull request';

  @override
  String get scmPrMergeConfirmBody =>
      'The pull request will be merged on GitHub at the shown head commit.';

  @override
  String get scmPrMergeMethod => 'Merge method';

  @override
  String get scmPrMergeMethodMerge => 'Merge commit';

  @override
  String get scmPrMergeMethodSquash => 'Squash';

  @override
  String get scmPrMergeMethodRebase => 'Rebase';

  @override
  String get scmPrStale => 'The repository or pull request changed. Reloaded.';

  @override
  String get scmPrActionFailed => 'The GitHub request failed';

  @override
  String get scmPrErrInvalidRoot => 'No repository is open';

  @override
  String get scmPrErrNotRepository => 'This folder is not a git repository';

  @override
  String get scmPrErrGhUnavailable => 'GitHub CLI (gh) is not installed';

  @override
  String get scmPrErrNoGithubRepo => 'This repository has no GitHub remote';

  @override
  String get scmPrErrInvalidNumber => 'Invalid pull request number';

  @override
  String get scmPrErrInvalidBranch => 'Invalid branch selection';

  @override
  String get scmPrErrNotPushed => 'That branch has not been pushed yet';

  @override
  String get scmPrErrNoBranch => 'Select a branch';

  @override
  String get scmPrErrSameBranch => 'Base and head branches must differ';

  @override
  String get scmPrErrTitleRequired => 'Enter a title';

  @override
  String get scmPrErrReviewBodyRequired => 'Enter a review comment';

  @override
  String get scmPrErrPrNotOpen => 'The pull request is no longer open';

  @override
  String get scmPrErrInvalidHeadOid => 'The head commit is unknown';

  @override
  String get scmRevisionTitle => 'Cherry-pick or revert';

  @override
  String get scmRevisionPick => 'Cherry-pick';

  @override
  String get scmRevisionRevert => 'Revert';

  @override
  String get scmRevisionSearch => 'Search by branch, SHA, author or subject';

  @override
  String get scmRevisionRecent =>
      'Latest 30 commits per local branch. Select a commit to preview the operation.';

  @override
  String get scmRevisionEmpty => 'No matching commits.';

  @override
  String get scmRevisionTarget => 'Destination';

  @override
  String get scmRevisionSelected => 'Selected commit';

  @override
  String get scmRevisionMerge => 'Merge commits are unsupported.';

  @override
  String get scmRevisionDirty =>
      'Commit or stash all changes, including untracked files, then refresh.';

  @override
  String get scmRevisionBlocked =>
      'Another Git operation or a multi-commit sequence is active. Finish it in the terminal, then refresh.';

  @override
  String get scmRevisionInvalid =>
      'The commit is unavailable or its full SHA is invalid.';

  @override
  String get scmRevisionStale =>
      'Repository or changes have moved. Refresh and review the operation again.';

  @override
  String get scmRevisionFailed =>
      'Git could not complete the operation. Check repository status before trying again.';

  @override
  String get scmRevisionSuccess => 'Operation completed.';

  @override
  String get scmRevisionPending => 'In progress';

  @override
  String get scmRevisionConflicts =>
      'Resolve conflicts and stage the resolved files, then refresh to continue.';

  @override
  String get scmRevisionStage =>
      'Continuing requires staged changes and no unstaged or untracked files. Check the index and refresh. Handle an empty result in the terminal.';

  @override
  String get scmRevisionResume => 'Continue';

  @override
  String get scmRevisionAbort => 'Abort';

  @override
  String get scmRevisionPickEffect =>
      'Apply the selected changes on top of the destination HEAD as a new commit. Conflicts may pause the operation.';

  @override
  String get scmRevisionRevertEffect =>
      'Create a new commit that reverses the selected changes. The original commit stays in history. Conflicts may pause the operation.';

  @override
  String get scmRevisionResumeEffect =>
      'Finish this operation and commit all staged changes, including any unrelated edits, with the prepared Git message.';

  @override
  String get scmRevisionAbortEffect =>
      'Return to the state before this operation. Git may discard staged changes, conflict resolutions and edits made during the operation. Save any work you need first.';

  @override
  String get scmRevisionImpact => 'Changes to review';

  @override
  String get scmRevisionNoDiff => 'No file differences to show.';

  @override
  String get scmRevisionConfirm => 'Confirm and run';

  @override
  String get scmRevisionBack => 'Back';

  @override
  String get scmRevisionClose => 'Close';

  @override
  String get scmRevisionRefresh => 'Refresh';

  @override
  String get scmStashTitle => 'Git Stash';

  @override
  String get scmStashRefresh => 'Refresh stashes and changes';

  @override
  String get scmStashClose => 'Close';

  @override
  String get scmStashBack => 'Back to stashes';

  @override
  String get scmStashEmpty => 'No stashes in this repository';

  @override
  String get scmStashDiff => 'View diff';

  @override
  String get scmStashEmptyDiff => 'No file differences to show';

  @override
  String get scmStashMessage => 'Stash message (optional)';

  @override
  String get scmStashUntracked => 'Include untracked files';

  @override
  String get scmStashTrackedOnly => 'Leave untracked files in place';

  @override
  String get scmStashSave => 'Save stash';

  @override
  String get scmStashApply => 'Apply';

  @override
  String get scmStashPop => 'Pop';

  @override
  String get scmStashDrop => 'Delete stash';

  @override
  String get scmStashCancel => 'Cancel';

  @override
  String get scmStashSaveWarning =>
      'Git will save staged and unstaged changes and remove the saved changes from this working tree. Included untracked files will also be removed. Ignored files stay in place.';

  @override
  String get scmStashApplyWarning =>
      'Merge these changes into the current working tree and keep the stash. Conflicts may require manual resolution.';

  @override
  String get scmStashPopWarning =>
      'Merge these changes into the current working tree, then delete the stash on success. If conflicts occur, Git keeps the stash and may leave partial changes.';

  @override
  String get scmStashDropWarning =>
      'Permanently delete this stash without applying it? Its saved changes may be lost. This cannot be undone here.';

  @override
  String get scmStashStaged => 'Staged';

  @override
  String get scmStashUnstaged => 'Unstaged tracked files';

  @override
  String get scmStashNewFiles => 'Untracked';

  @override
  String get scmStashDetached => 'Detached HEAD';

  @override
  String get scmStashFailed =>
      'Git could not complete the operation. Check the repository and refresh before continuing.';

  @override
  String get scmStashStale =>
      'The repository, changes or stash list changed. Review the current state before continuing.';

  @override
  String get scmStashConflicts =>
      'Resolve working tree conflicts and refresh before continuing.';

  @override
  String get scmStashNothing => 'No changes to stash with these options.';

  @override
  String get scmStashInvalidMessage =>
      'Use a shorter, single-line message without control characters.';

  @override
  String get scmStashApplyFailed =>
      'Apply did not finish. The stash was kept. Check for conflicts and partial changes before continuing.';

  @override
  String get scmStashKept =>
      'Applied changes, but deletion was not confirmed. Check the stash list before applying again.';

  @override
  String get scmStashSaved => 'Stash saved';

  @override
  String get scmStashApplied => 'Changes applied and stash kept';

  @override
  String get scmStashPopped => 'Changes applied and stash deleted';

  @override
  String get scmStashDropped => 'Stash deleted';

  @override
  String get scmConflictTitle => 'Resolve merge conflicts';

  @override
  String get scmConflictReload => 'Reload conflicts';

  @override
  String get scmConflictClose => 'Close';

  @override
  String get scmConflictNone => 'No unmerged files remain.';

  @override
  String get scmConflictUnsupported =>
      'Use the terminal for this conflict. The editor supports local three-way text conflicts at the same path. Check for renames, deletions, links or custom merge rules.';

  @override
  String get scmConflictInvalid =>
      'Only UTF-8 text up to 512 KiB is supported. Check for binary content or use the terminal.';

  @override
  String get scmConflictStale =>
      'Could not safely save. Check the repository, file and index, then reload. Copy any edits you want to keep first.';

  @override
  String get scmConflictUnverified =>
      'The result was written but staging could not be verified. Check the file and Git status in the terminal before continuing.';

  @override
  String get scmConflictSaved =>
      'Resolution saved and staged. No commit was created.';

  @override
  String get scmConflictResult => 'Edit result';

  @override
  String get scmConflictWorking => 'Original working file';

  @override
  String get scmConflictBase => 'Base';

  @override
  String get scmConflictOurs => 'Current (ours)';

  @override
  String get scmConflictTheirs => 'Incoming (theirs)';

  @override
  String get scmConflictBlock => 'Conflict';

  @override
  String get scmConflictPrevious => 'Previous conflict';

  @override
  String get scmConflictNext => 'Next conflict';

  @override
  String get scmConflictTakeOurs => 'Keep current';

  @override
  String get scmConflictTakeTheirs => 'Take incoming';

  @override
  String get scmConflictTakeBoth => 'Keep both';

  @override
  String get scmConflictManual => 'Type the resolved text here';

  @override
  String get scmConflictMarkers =>
      'Choose a side for each conflict or edit the result to remove all conflict markers.';

  @override
  String get scmConflictReady =>
      'No conflict markers found. Review the result before saving.';

  @override
  String get scmConflictPreview => 'Preview result';

  @override
  String get scmConflictConfirmHint =>
      'Replace this working file and stage it as resolved? This will not create a commit.';

  @override
  String get scmConflictConfirm => 'Save and stage';

  @override
  String get scmConflictEmptyText => '(empty)';

  @override
  String get scmConflictEmptyWarning =>
      'This will empty the file and stage it without committing. Continue?';

  @override
  String get scmConflictCancel => 'Cancel';

  @override
  String get scmConflictDiscardTitle => 'Discard your unsaved resolution?';

  @override
  String get scmConflictDiscard => 'Discard edits';

  @override
  String get scmRevisionDetached => 'Detached HEAD';

  @override
  String get scmRevisionRefreshFailed =>
      'Git completed the operation, but the panel could not refresh. Check HEAD before starting another operation.';
}
