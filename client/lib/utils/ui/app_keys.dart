import 'package:flutter/widgets.dart';

class AppKeys {
  const AppKeys._();

  static const workspaceTopbar = Key('workspace-topbar');
  static const workspaceStatusBar = Key('workspace-status-bar');
  static const workspaceStatusBarBranch = Key('workspace-status-bar-branch');
  static const workspaceStatusBarBlame = Key('workspace-status-bar-blame');
  static const workspaceStatusBarCaret = Key('workspace-status-bar-caret');
  static const workspaceStatusBarDirty = Key('workspace-status-bar-dirty');
  static const chatWorkspace = Key('chat-workspace');
  static const configWorkspace = Key('config-workspace');
  static const configSettingsHub = Key('config-settings-hub');
  static const rightToolsPanel = Key('right-tools-panel');
  static const membersPanel = Key('members-panel');
  static const fileTreePanel = Key('file-tree-panel');
  static const workspaceTerminalPanel = Key('workspace-terminal-panel');
  static const workbenchWelcomePage = Key('workbench-welcome-page');
  static Key workbenchWelcomeCommandRow(String commandId) =>
      Key('workbench-welcome-command-$commandId');
  static const workspaceChatLandingBackButton = Key(
    'workspace-chat-landing-back-button',
  );
  static const fileTreeVisibilitySwitch = Key('file-tree-visibility-switch');
  static const searchVisibilitySwitch = Key('search-visibility-switch');
  static const portsVisibilitySwitch = Key('ports-visibility-switch');
  static const openExistingSessionStartsTerminalSwitch = Key(
    'open-existing-session-starts-terminal-switch',
  );
  static const simpleModeDefaultFullAccessSwitch = Key(
    'simple-mode-default-full-access-switch',
  );
  static const notifyOnPtyIdleSwitch = Key('notify-on-pty-idle-switch');
  static const newPaneModeRow = Key('new-pane-mode-row');
  static const chatAgentCommandRow = Key('chat-agent-command-row');
  static const chatAgentCommandField = Key('chat-agent-command-field');
  static const barkPushModeDropdown = Key('bark-push-mode-dropdown');
  static const barkPushMobileInputOnlySwitch = Key(
    'bark-push-mobile-input-only-switch',
  );
  static const barkPushServerField = Key('bark-push-server-field');
  static const barkPushScheduleMode = Key('bark-push-schedule-mode');
  static const barkPushScheduleStart = Key('bark-push-schedule-start');
  static const barkPushScheduleEnd = Key('bark-push-schedule-end');
  static Key barkPushScheduleDay(int weekday) =>
      Key('bark-push-schedule-day-$weekday');
  static const barkPushDeviceKeyField = Key('bark-push-device-key-field');
  static const barkPushTestButton = Key('bark-push-test-button');
  static const barkPushTestOutcome = Key('bark-push-test-outcome');
  static const notifyWhileWatchingSwitch = Key('notify-while-watching-switch');
  static const sidebarSessionWaitingMarker = Key(
    'sidebar-session-waiting-marker',
  );
  static const terminalLinkClickOpensInAppSwitch = Key(
    'terminal-link-click-opens-in-app-switch',
  );
  static const configLayoutSectionButton = Key('config-layout-section-button');
  static const configSessionSectionButton = Key(
    'config-session-section-button',
  );
  static const configSshProfilesSectionButton = Key(
    'config-ssh-profiles-section-button',
  );
  static const configShortcutsSectionButton = Key(
    'config-shortcuts-section-button',
  );
  static const configLogsSectionButton = Key('config-logs-section-button');
  static const configAboutSectionButton = Key('config-about-section-button');
  static const configPairingSectionButton = Key(
    'config-pairing-section-button',
  );
  // Pairing (desktop host config section).
  static const pairingConfigWorkspace = Key('pairing-config-workspace');
  static const pairingLocalAddressSelect = Key('pairing-local-address-select');
  static const pairingLocalAddressRefresh = Key(
    'pairing-local-address-refresh',
  );
  static const pairingLocalAddressCustomSave = Key(
    'pairing-local-address-custom-save',
  );
  static const pairingHostEnableSwitch = Key('pairing-host-enable-switch');
  static const pairingRefreshOfferButton = Key('pairing-refresh-offer-button');
  static const pairingQrImage = Key('pairing-qr-image');
  // Pairing (mobile client UI).
  static const pairedHostsPage = Key('paired-hosts-page');
  static const pairingScanPage = Key('pairing-scan-page');
  static const pairingScanManualButton = Key('pairing-scan-manual-button');
  static const pairingScanAlbumButton = Key('pairing-scan-album-button');
  static const pairingConfirmPage = Key('pairing-confirm-page');
  static const pairingConfirmCancelButton = Key('pairing-confirm-cancel');
  static const pairingConnectionLog = Key('pairing-connection-log');
  static const pairingSessionListPage = Key('pairing-session-list-page');

  /// Tablet (iPad) two-pane shell: workspace sidebar + mirror pane.
  static const pairingTabletShell = Key('pairing-tablet-shell');

  /// Empty right pane of [pairingTabletShell] — nothing mirrored yet.
  static const pairingNoMirrorPlaceholder = Key(
    'pairing-no-mirror-placeholder',
  );
  static const pairingMirrorPage = Key('pairing-mirror-page');
  static const pairingMirrorCopyButton = Key('pairing-mirror-copy-button');
  static const pairingMirrorChangesButton = Key(
    'pairing-mirror-changes-button',
  );
  static const pairingMirrorChangesSheet = Key('pairing-mirror-changes-sheet');
  static const pairingMirrorDiffPage = Key('pairing-mirror-diff-page');
  static const pairingScanCtaButton = Key('pairing-scan-cta');
  static const pairingConnectButton = Key('pairing-connect-button');
  static const pairingStepRail = Key('pairing-step-rail');
  static const pairingManualEntrySheet = Key('pairing-manual-entry-sheet');
  static const pairingManualEntryField = Key('pairing-manual-entry-field');
  static const pairingNetworkStrip = Key('pairing-network-strip');
  static const pairingDeleteSheet = Key('pairing-delete-sheet');
  static const pairingDeleteConfirmButton = Key('pairing-delete-confirm');

  /// Settings destination in both mobile navs — [MobileBottomNav] on a phone,
  /// [MobileNavRail] on a tablet.
  static const mobileSettingsButton = Key('mobile-settings-button');

  /// Top-level destination rail on a tablet (iPad / Android large screen).
  static const mobileNavRail = Key('mobile-nav-rail');
  static const mobileAddDesktopButton = Key('mobile-add-desktop');
  static const pairingWorkspaceSearchField = Key(
    'pairing-workspace-search-field',
  );
  static const pairingOnlineOnlyToggle = Key('pairing-online-only-toggle');
  static const pairingWorkspaceCreateButton = Key(
    'pairing-workspace-create-button',
  );
  static const pairingWorkspaceMoreButton = Key('pairing-workspace-more');
  static const mobileSettingsPage = Key('mobile-settings-page');
  static const mobileToolbar = Key('mobile-toolbar');
  static const mobileToolbarHideKeyboardButton = Key('mobile-toolbar-hide-kb');
  static Key mobileToolbarKey(String keyId) => Key('mobile-toolbar-key-$keyId');
  static const mobileToolbarCustomizeButton = Key('mobile-toolbar-customize');
  static const mobileToolbarCustomizePage = Key(
    'mobile-toolbar-customize-page',
  );
  static const mobileToolbarResetButton = Key('mobile-toolbar-reset');
  static Key mobileToolbarGroupTile(String groupId) =>
      Key('mobile-toolbar-group-$groupId');
  static const mobileToolbarComposerButton = Key('mobile-toolbar-composer');
  static const mobileComposerPanel = Key('mobile-composer-panel');
  static const mobileComposerField = Key('mobile-composer-field');
  static const mobileComposerSendButton = Key('mobile-composer-send');
  static const mobileComposerCloseButton = Key('mobile-composer-close');
  static const mobileComposerSubmitToggle = Key('mobile-composer-submit');
  static const mobileComposerMicButton = Key('mobile-composer-mic');
  static const mobileComposerAttachButton = Key('mobile-composer-attach');

  /// The attach chip while an upload is in flight. A distinct key from
  /// [mobileComposerAttachButton] on purpose: the same slot means something
  /// different (cancel, not pick), and a test asserting "not attachable right
  /// now" must not accidentally match it.
  static const mobileComposerCancelUploadButton = Key(
    'mobile-composer-cancel-upload',
  );
  static const voiceSettingsPage = Key('voice-settings-page');
  static Key voiceSettingsProviderTile(String provider) =>
      Key('voice-settings-provider-$provider');
  static const voiceSettingsLanguageTile = Key('voice-settings-language');
  static Key voiceSettingsCredentialField(String field) =>
      Key('voice-settings-credential-$field');
  static const voiceSettingsTestButton = Key('voice-settings-test');
  static const mobileSettingsVoiceRow = Key('mobile-settings-voice');

  /// Row on the mobile settings page that opens the diagnostic log viewer.
  static const mobileSettingsDebugLogRow = Key('mobile-settings-debug-log');

  /// Row that opens one paired desktop's pane defaults (host-side settings).
  static Key mobileSettingsHostRow(String desktopId) =>
      Key('mobile-settings-host-$desktopId');

  /// Page editing what that desktop makes of a new window.
  static const hostPaneDefaultsPage = Key('host-pane-defaults-page');
  static const hostPaneDefaultsCommandField = Key('host-pane-defaults-command');

  static const debugLogPage = Key('debug-log-page');
  static const debugLogEnableSwitch = Key('debug-log-enable-switch');
  static const debugLogCopyButton = Key('debug-log-copy-button');
  static const debugLogRefreshButton = Key('debug-log-refresh-button');
  static Key pairingWorkspaceHeader(String workspaceId) =>
      Key('pairing-workspace-$workspaceId');
  static Key pairingOpenTerminalButton(String workspaceId) =>
      Key('pairing-open-terminal-$workspaceId');
  static Key pairingSessionNode(String nodeKey) => Key('pairing-node-$nodeKey');

  /// Row key on the paired-hosts list. Value predates [AppKeys] — kept verbatim.
  static Key pairedHostRow(String id) => Key('paired-desktop-$id');
  static const aboutCheckUpdatesButton = Key('about-check-updates-button');
  static const aboutViewReleasesButton = Key('about-view-releases-button');
  static const aboutGitHubButton = Key('about-github-button');
  static const aboutDownloadInstallButton = Key(
    'about-download-install-button',
  );
  static const aboutAutoCheckUpdatesSwitch = Key(
    'about-auto-check-updates-switch',
  );
  static const workspaceTabRowNewChatButton = Key('workspace-tab-row-new-chat');
  static const workspaceConfigWorkspace = Key('workspace-config-workspace');
  static const sessionLaunchErrorBanner = Key('session-launch-error-banner');
  static const sessionLaunchErrorRetryButton = Key(
    'session-launch-error-retry-button',
  );
  static const rightToolsVisibilityButton = Key(
    'right-tools-visibility-button',
  );
  static const sidebarVisibilityButton = Key('sidebar-visibility-button');

  static const languageSystemButton = Key('language-system-button');
  static const languageEnButton = Key('language-en-button');
  static const languageZhButton = Key('language-zh-button');
}
