// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get copy => '复制';

  @override
  String get settings => '设置';

  @override
  String get appBrandName => 'KiteTerm';

  @override
  String get settingsPageSubtitle => '管理 KiteTerm 的外观、会话和连接。';

  @override
  String get layout => '通用';

  @override
  String get save => '保存';

  @override
  String get ok => '确定';

  @override
  String get layoutPageSubtitle => '结构控件为全局设置，适用于所有团队。';

  @override
  String get right => '右侧';

  @override
  String get bottom => '底部';

  @override
  String get rightTools => '右侧工具栏';

  @override
  String get rightToolsPanelVisible => '显示工具栏';

  @override
  String get rightToolsPanelHidden => '隐藏工具栏';

  @override
  String get sidebarPanelVisible => '显示侧边栏';

  @override
  String get sidebarPanelHidden => '隐藏侧边栏';

  @override
  String get stacked => '堆叠';

  @override
  String get tabs => '标签页';

  @override
  String get regionVisibility => '区域可见性';

  @override
  String get visibilityFileTreeHint => '显示工作区文件树以便快速浏览。';

  @override
  String get visibilityGitHint => '显示当前仓库的源代码管理面板。';

  @override
  String get visibilitySearchHint => '在右侧工具面板中显示搜索工具。';

  @override
  String get searchInFilesLabel => '搜索';

  @override
  String get searchQueryPlaceholder => '搜索';

  @override
  String get searchCollapseAllTooltip => '全部收起';

  @override
  String get searchExpandAllTooltip => '全部展开';

  @override
  String get searchRerunTooltip => '重新搜索';

  @override
  String get searchCaseSensitiveTooltip => '区分大小写';

  @override
  String get searchWholeWordTooltip => '全字匹配';

  @override
  String get searchUseRegexTooltip => '使用正则表达式';

  @override
  String get searchIncludePlaceholder => '包含（glob，如 *.dart）';

  @override
  String get searchExcludePlaceholder => '排除（glob，如 build/**）';

  @override
  String searchResultsSummary(int count, int files) {
    return '$files 个文件中共 $count 个结果';
  }

  @override
  String get searchTruncated => '结果已截断，请缩小搜索范围';

  @override
  String get searchNoResults => '无结果';

  @override
  String get searchScanning => '搜索中…';

  @override
  String get searchCancelButton => '中止搜索';

  @override
  String get searchInvalidRegex => '正则表达式无效';

  @override
  String get searchBuiltinEngineNotice => '未找到 ripgrep，使用内置扫描（较慢）';

  @override
  String get themeModeTitle => '主题模式';

  @override
  String get themeModeDescription => '浅色、深色，或与系统外观一致。';

  @override
  String get lightThemeTitle => '浅色主题';

  @override
  String get lightThemeDescription => '浅色模式下使用的颜色主题——界面、终端与文件浏览全部跟随。';

  @override
  String get darkThemeTitle => '深色主题';

  @override
  String get darkThemeDescription => '深色模式下使用的颜色主题——界面、终端与文件浏览全部跟随。';

  @override
  String get colorThemeDialogTitle => '颜色主题';

  @override
  String get colorThemeGroupLight => '浅色主题';

  @override
  String get colorThemeGroupDark => '深色主题';

  @override
  String get colorThemeGroupImported => '已导入';

  @override
  String get themeVariantLight => '浅色';

  @override
  String get themeVariantDark => '深色';

  @override
  String get uiFontSizeTitle => '界面字号';

  @override
  String get uiFontSizeDescription => '界面文字的像素字号。图标与控件高度跟随；间距和整体缩放是独立设置。';

  @override
  String get fontUiTitle => '界面字体';

  @override
  String get fontSizePxSuffix => 'px';

  @override
  String get fontUiDescription => '界面文字。系统跟随操作系统默认字体。重启后生效。';

  @override
  String get fontMonoTitle => '等宽字体';

  @override
  String get fontMonoDescription => '终端、编辑器与 diff。重启后生效。';

  @override
  String get monoFontSizeTitle => '等宽字号';

  @override
  String get monoFontSizeDescription => '终端、编辑器与 diff 的像素字号。';

  @override
  String get fontChangeAppliesOnRestart => '字体已保存，重启 KiteTerm 后生效。';

  @override
  String get fontOptionSystem => '系统';

  @override
  String get fontOptionNotoSansSc => 'Noto Sans SC';

  @override
  String get fontOptionJetbrainsMono => 'JetBrains Mono';

  @override
  String get fontOptionUbuntuSansMono => 'Ubuntu Sans Mono';

  @override
  String get fontSearchHint => '搜索字体';

  @override
  String get uiZoomTitle => '界面缩放';

  @override
  String get uiZoomDescription => '整体缩放界面——文字、图标与间距一起。「标准」即 100%。';

  @override
  String get uiZoomCompact => '紧凑';

  @override
  String get uiZoomStandard => '标准';

  @override
  String get uiZoomComfortable => '宽松';

  @override
  String get uiZoomCustom => '自定义';

  @override
  String get uiZoomCustomHint => '50–200';

  @override
  String get markdownOpenModeTitle => '打开 Markdown 为';

  @override
  String get markdownOpenModeDescription =>
      '在编辑器中打开 .md 文件时的默认视图。「记住上次」仅在本次应用会话内有效。';

  @override
  String get markdownOpenModePreview => '预览';

  @override
  String get markdownOpenModeSource => '源码';

  @override
  String get markdownOpenModeRemember => '记住上次';

  @override
  String get markdownViewToggleSource => '源码';

  @override
  String get markdownViewTogglePreview => '预览';

  @override
  String get editorPreviewTabsTitle => '编辑器预览标签页';

  @override
  String get editorPreviewTabsDescription =>
      '开启：单击打开的文件复用同一个预览标签页。关闭：每次打开都固定为独立标签页。';

  @override
  String get editorWordWrap => '自动换行';

  @override
  String get editorWordWrapTitle => '自动换行';

  @override
  String get editorWordWrapDescription => '长行软换行，代替水平滚动。';

  @override
  String get editorAutoSaveTitle => '自动保存';

  @override
  String get editorAutoSaveDescription => '编辑器有未保存修改时何时自动保存。';

  @override
  String get editorAutoSaveOff => '关闭';

  @override
  String get editorAutoSaveAfterDelay => '延迟保存';

  @override
  String get editorAutoSaveFocusChange => '切换标签页时';

  @override
  String get themePresetGraphite => '石墨';

  @override
  String get themePresetOcean => '海洋';

  @override
  String get themePresetViolet => '紫罗兰';

  @override
  String get themePresetAmber => '琥珀';

  @override
  String get themePresetForest => '森林';

  @override
  String get themePresetTerminal => '跟随终端';

  @override
  String get languageDescription => '菜单、按钮与标签所使用的语言。';

  @override
  String get cancel => '取消';

  @override
  String get close => '关闭';

  @override
  String get add => '添加';

  @override
  String get delete => '删除';

  @override
  String get appearance => '外观';

  @override
  String get appearanceGroupFonts => '字体与字号';

  @override
  String get appearanceGroupZoom => '显示缩放';

  @override
  String get appearanceGroupLanguage => '语言与区域';

  @override
  String get appearanceGroupEditor => '编辑器行为';

  @override
  String get workspaceEntryModeTitle => '启动视图';

  @override
  String get workspaceEntryModeDescription => 'App 启动后默认打开的页面。';

  @override
  String get workspaceEntryModeHome => '主页';

  @override
  String get workspaceEntryModeLastWorkspace => '恢复上次工作区';

  @override
  String get theme => '主题';

  @override
  String get themeSystem => '跟随系统';

  @override
  String get themeDark => '深色';

  @override
  String get themeLight => '浅色';

  @override
  String get language => '语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get fileTree => '文件树';

  @override
  String get sourceControl => '源代码管理';

  @override
  String get gitStagedChanges => '暂存的更改';

  @override
  String get gitChanges => '更改';

  @override
  String get gitNoChanges => '没有更改';

  @override
  String get gitNotARepository => '当前文件夹不是 Git 仓库';

  @override
  String get gitDiff => 'Git diff';

  @override
  String get mirrorActionsTitle => '终端操作';

  @override
  String get mirrorScrollToLatest => '滚动到最新位置';

  @override
  String mirrorActionChangedCount(int count) {
    return '$count 个更改';
  }

  @override
  String get gitNotInstalled => '未找到 Git。安装 Git 后即可使用源代码管理。';

  @override
  String get gitCommit => '提交';

  @override
  String gitCommitMessageHint(String branch) {
    return '消息（提交到 \"$branch\"）';
  }

  @override
  String get gitStage => '暂存更改';

  @override
  String get gitUnstage => '取消暂存';

  @override
  String get gitStageAll => '暂存所有更改';

  @override
  String get gitUnstageAll => '取消暂存所有更改';

  @override
  String get gitStageFolder => '暂存此目录下的更改';

  @override
  String get gitUnstageFolder => '取消暂存此目录下的更改';

  @override
  String get gitChangesViewModeTitle => '更改视图';

  @override
  String get gitChangesViewModeDescription => '源代码管理面板中更改文件的展示方式。';

  @override
  String get gitChangesViewModeTree => '树形';

  @override
  String get gitChangesViewModeFlat => '平铺';

  @override
  String get gitViewModeTreeTooltip => '树形视图';

  @override
  String get gitViewModeFlatTooltip => '平铺列表';

  @override
  String get scmGitTabTooltip => 'Git';

  @override
  String get scmSvnTabTooltip => 'SVN';

  @override
  String get treeExpandAllFolders => '展开所有目录';

  @override
  String get treeCollapseAllFolders => '折叠所有目录';

  @override
  String get gitDiscard => '放弃更改';

  @override
  String get gitDiscardConfirmTitle => '放弃更改？';

  @override
  String gitDiscardConfirmBody(String path) {
    return '放弃 $path 中的所有更改？此操作无法撤销。';
  }

  @override
  String get gitPush => '推送';

  @override
  String get gitPull => '拉取';

  @override
  String get gitRefresh => '刷新';

  @override
  String get gitSwitchBranch => '切换分支';

  @override
  String get gitCreateBranch => '新建分支';

  @override
  String get gitNewBranchHint => '新分支名称';

  @override
  String gitError(String message) {
    return 'Git：$message';
  }

  @override
  String get svnNotInstalled => '未找到 SVN。请安装 Subversion 客户端以管理此工作副本。';

  @override
  String get svnUpdate => '从仓库更新';

  @override
  String get svnRefresh => '刷新';

  @override
  String get svnCommit => '提交';

  @override
  String get svnCommitHint => '提交信息';

  @override
  String get svnCommitNothingSelected => '未选择要提交的文件';

  @override
  String svnSelectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get svnSelectAll => '全选改动';

  @override
  String get svnClearSelection => '清除选择';

  @override
  String get svnNoChanges => '没有改动';

  @override
  String get svnOpenDiff => '查看差异';

  @override
  String get svnRevertTitle => '还原修改？';

  @override
  String get svnRevertAction => '还原';

  @override
  String svnRevertBody(int count) {
    return '还原 $count 个文件的本地修改？此操作不可撤销。';
  }

  @override
  String get svnAdd => '加入版本控制';

  @override
  String svnExternals(int count) {
    return '外部引用（$count）';
  }

  @override
  String gitAheadBehind(int ahead, int behind) {
    return '↑$ahead ↓$behind';
  }

  @override
  String get filterFiles => '筛选文件';

  @override
  String get workspaces => '工作区';

  @override
  String get newWorkspace => '新建工作区';

  @override
  String get homeWorkspaceMainWindow => '主窗口';

  @override
  String get windowControlMinimize => '最小化';

  @override
  String get windowControlMaximize => '最大化';

  @override
  String get windowControlRestore => '还原';

  @override
  String get windowControlClose => '关闭';

  @override
  String get windowControlAlwaysOnTop => '置顶';

  @override
  String get homeWorkspaceMyFavorites => '我的收藏';

  @override
  String get homeWorkspaceRecentVisits => '最近访问';

  @override
  String get homeWorkspaceAllWorkspaces => '全部工作区';

  @override
  String get homeWorkspaceNoData => '暂无数据';

  @override
  String get homeWorkspaceRecentlyClosed => '最近关闭';

  @override
  String get homeWorkspaceRecentlyClosedEmpty => '暂无最近关闭的工作区';

  @override
  String get homeWorkspaceSessionsLabel => '会话';

  @override
  String get homeWorkspaceEmptyWorkspaces => '该团队还没有工作区';

  @override
  String get homeWorkspaceEmptyWorkspacesHint => '新建或导入一个工作区开始吧';

  @override
  String get homeWorkspaceWorkspaceSort => '排序工作区';

  @override
  String get homeWorkspaceWorkspaceSortRecentlyUpdated => '最近更新';

  @override
  String get homeWorkspaceWorkspaceSortNameAsc => '名称（A–Z）';

  @override
  String get homeWorkspaceWorkspaceSortNameDesc => '名称（Z–A）';

  @override
  String get homeWorkspaceWorkspaceSortCreatedDesc => '创建时间';

  @override
  String get homeWorkspaceWorkspaceSortSessionCountDesc => '会话数量';

  @override
  String get homeWorkspaceNewWorkspaceSubtitle => '选择工作区的工作目录，并为它命名。';

  @override
  String get homeWorkspaceNewWorkspaceDirectoryLabel => '工作区目录';

  @override
  String get homeWorkspaceNewWorkspaceChooseDirectory => '选择文件夹';

  @override
  String get homeWorkspaceNewWorkspaceDirectoryHint => '尚未选择目录';

  @override
  String get homeWorkspaceNewWorkspaceNameHint => '默认使用文件夹名';

  @override
  String get homeWorkspaceCreateWorkspace => '创建工作区';

  @override
  String get homeWorkspaceCloseWorkspaceTitle => '关闭工作区？';

  @override
  String homeWorkspaceCloseWorkspaceMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '关闭该标签会终止此工作区中 $count 个运行中的会话。',
      one: '关闭该标签会终止此工作区中 1 个运行中的会话。',
    );
    return '$_temp0';
  }

  @override
  String get homeWorkspaceCloseWorkspaceConfirm => '关闭并终止会话';

  @override
  String get homeWorkspaceWorkspaceManagement => '工作区管理';

  @override
  String get homeWorkspaceConversationsSection => '对话';

  @override
  String get homeWorkspaceWorkspaceSettings => '工作区设置';

  @override
  String get homeWorkspaceWorkspaceSettingsBasicInfo => '基本信息';

  @override
  String get homeWorkspaceWorkspaceId => '工作区 ID';

  @override
  String get deleteWorkspaceSubtitle => '将删除该工作区及其下所有会话，且无法恢复。';

  @override
  String get homeWorkspaceNewConversation => '新建对话';

  @override
  String get workbenchStripNewMenuTooltip => '新建';

  @override
  String get newTabTitle => '新建标签页';

  @override
  String get newTabSearch => '搜索智能体或终端';

  @override
  String get newTabPlainShell => '普通终端';

  @override
  String get newTabNoMatches => '没有匹配的选项';

  @override
  String get newTabSaveFailed => '未能保存新建标签页偏好，本次选择仍然有效。';

  @override
  String get homeWorkspaceOpenWorkspaceInNewTab => '在新标签页中打开';

  @override
  String get homeWorkspaceFavoriteWorkspace => '收藏工作区';

  @override
  String get homeWorkspaceUnfavoriteWorkspace => '取消收藏';

  @override
  String get homeWorkspaceRenameWorkspace => '修改名称';

  @override
  String get homeWorkspaceCloneWorkspace => '克隆工作区';

  @override
  String homeWorkspaceCloneWorkspaceDisplayName(Object name) {
    return '$name（副本）';
  }

  @override
  String homeWorkspaceCloneWorkspaceSuccess(Object name) {
    return '已克隆「$name」。';
  }

  @override
  String get homeWorkspaceCloneWorkspaceFailed => '无法克隆工作区';

  @override
  String get create => '创建';

  @override
  String get workspacePrimaryPathNotSelected => '尚未选择主目录';

  @override
  String get defaultNewChatSessionTitle => '新对话';

  @override
  String get sessionStarting => '正在启动会话…';

  @override
  String get sessionRetryButton => '重试';

  @override
  String get copyFolderPath => '复制文件夹路径';

  @override
  String pathCopied(String path) {
    return '已复制路径：$path';
  }

  @override
  String get addWorkspaceDirectory => '添加目录';

  @override
  String get workspaceDisplayName => '显示名称';

  @override
  String get workspaceIcon => '图标';

  @override
  String get workspaceNavUngrouped => '未分组';

  @override
  String get workspaceNavNewGroup => '新建分组';

  @override
  String get workspaceNavAgentWorking => 'Agent 工作中';

  @override
  String get workspaceNavAgentWaiting => '等待你的授权';

  @override
  String get workspaceNavAgentInterrupted => '回合已打断';

  @override
  String get workspaceNavAgentDone => '回合已完成';

  @override
  String get workspaceNavGroupNameHint => '分组名称';

  @override
  String get workspaceGroupRename => '重命名分组';

  @override
  String get workspaceGroupDelete => '删除分组';

  @override
  String get workspaceGroupAccentColor => '分组颜色';

  @override
  String get workspaceMoveToGroup => '移动到分组';

  @override
  String get workspaceRemoveFromGroup => '移出分组';

  @override
  String get workspaceDefaultTerminal => '默认终端';

  @override
  String get workspaceDefaultTerminalGlobal => '全局默认';

  @override
  String get workspaceAccentColor => '主题色';

  @override
  String get workspaceMoveUp => '上移';

  @override
  String get workspaceMoveDown => '下移';

  @override
  String get workspaceIconPickerTitle => '选择工作区图标';

  @override
  String get workspaceIconUseDefault => '使用默认';

  @override
  String get workspaceIconUpload => '上传图标';

  @override
  String get workspaceSessionCount => '会话数';

  @override
  String get workspaceCreatedAt => '创建时间';

  @override
  String get workspaceUpdatedAt => '更新时间';

  @override
  String get workspaceDirectoryAlreadyAdded => '该目录已在工作区中。';

  @override
  String get workspaceQuickOpenScope => '快速打开搜索范围';

  @override
  String get workspaceQuickOpenScopeSubtitle =>
      'Ctrl+P 会索引工作区目录。可将大目录排除出索引，或把排除目录下的子目录恢复为可搜索。路径相对工作区目录填写。';

  @override
  String get workspaceQuickOpenScopeExcludedTitle => '排除目录';

  @override
  String get workspaceQuickOpenScopeExcludedHint => '这些目录不会进入快速打开索引。';

  @override
  String get workspaceQuickOpenScopeIncludedTitle => '恢复搜索目录';

  @override
  String get workspaceQuickOpenScopeIncludedHint => '排除目录下仍然可以搜索的子目录。';

  @override
  String get workspaceQuickOpenScopeEmpty => '暂未配置。';

  @override
  String get workspaceQuickOpenScopeAddPathHint => '相对路径，如 common/convertor';

  @override
  String get workspaceQuickOpenScopeBrowse => '浏览';

  @override
  String get workspaceQuickOpenScopeDuplicate => '该目录已在列表中。';

  @override
  String get workspaceQuickOpenScopeOrphanInclude => '不在任何排除目录下，此规则不会生效。';

  @override
  String get workspaceQuickOpenScopeIncludeMatchesExclude => '与排除目录相同，仍会被排除。';

  @override
  String get workspaceQuickOpenScopeOutsideRoot => '所选目录不在工作区目录内。';

  @override
  String get workspaceQuickOpenScopeNoFolder => '工作区没有可浏览的目录。';

  @override
  String get workspaceQuickOpenScopeAutoSave => '改动会立即保存。';

  @override
  String get workspaceQuickOpenScopeExport => '导出';

  @override
  String get workspaceQuickOpenScopeImport => '导入';

  @override
  String get workspaceQuickOpenScopeExportSuccess => '搜索范围已导出。';

  @override
  String get workspaceQuickOpenScopeExportFailed => '导出搜索范围失败。';

  @override
  String get workspaceQuickOpenScopeImportSuccess => '搜索范围已导入。';

  @override
  String get workspaceQuickOpenScopeImportInvalid => '不是有效的搜索范围文件。';

  @override
  String workspaceQuickOpenScopeSaveFailed(String error) {
    return '保存搜索范围失败：$error';
  }

  @override
  String get remoteDirectoryBrowserTitle => '浏览远程目录';

  @override
  String get remoteDirectoryBrowserUpOneLevel => '上一级';

  @override
  String get remoteDirectoryBrowserUseThisDirectory => '使用此目录';

  @override
  String get remoteDirectoryBrowserTypePathLabel => '或手动输入路径';

  @override
  String get remoteDirectoryBrowserTypePathHint => '~/work/workspace';

  @override
  String get remoteDirectoryBrowserUseTypedPath => '使用路径';

  @override
  String get remoteDirectoryBrowserError => '无法打开远程目录。你仍可在下方手动输入路径。';

  @override
  String get remoteDirectoryBrowserEmpty => '此处没有子目录';

  @override
  String get fuzzyDirectoryPickerTitle => '选择目录';

  @override
  String get fuzzyDirectoryPickerFilterHint => '模糊搜索当前目录下的文件夹';

  @override
  String get fuzzyDirectoryPickerNoMatch => '没有匹配的文件夹';

  @override
  String get fuzzyDirectoryPickerError => '读取目录失败';

  @override
  String get deleteWorkspace => '删除工作区';

  @override
  String deleteWorkspaceConfirm(String name) {
    return '删除工作区 \"$name\" 及其所有会话？此操作不可撤销。';
  }

  @override
  String get renameConversation => '重命名对话';

  @override
  String get deleteConversation => '删除对话';

  @override
  String get pinConversation => '置顶对话';

  @override
  String get unpinConversation => '取消置顶';

  @override
  String get renameConversationTitle => '重命名对话';

  @override
  String get conversationName => '对话名称';

  @override
  String get renameTerminalTab => '重命名终端';

  @override
  String get renameTerminalTabTitle => '重命名终端';

  @override
  String get terminalName => '终端名称';

  @override
  String get closeTab => '关闭';

  @override
  String get closeOtherTabs => '关闭其他标签';

  @override
  String get closeRightTabs => '关闭右侧标签';

  @override
  String get session => '会话';

  @override
  String get sessionPageSubtitle => '配置 Shell 会话启动方式、终端行为与存储后端。';

  @override
  String get sshProfilesSettingsTitle => 'SSH 服务器';

  @override
  String get sshProfilesPageTitle => 'SSH 远程主机';

  @override
  String get sshProfilesPageSubtitle => '通过 SSH 使用已有机器处理文件、终端、Git 和工作区。';

  @override
  String get sshProfilesTargetsTitle => '目标';

  @override
  String get sshProfilesTargetsSubtitle => '添加远程主机以在 KiteTerm 中连接到它。';

  @override
  String get sshProfilesImport => '导入';

  @override
  String get sshProfilesImportUnavailable => '暂不支持从 ~/.ssh/config 导入。';

  @override
  String get sshProfilesAddTarget => '添加目标';

  @override
  String get sshProfilesEmpty => '尚未配置 SSH 目标。';

  @override
  String get sshProfileStatusDisconnected => '未连接';

  @override
  String get sshProfileStatusConnecting => '连接中…';

  @override
  String get sshProfileStatusConnected => '已连接';

  @override
  String get sshProfileStatusError => '错误';

  @override
  String get sshProfileStatusReconnecting => '重连中…';

  @override
  String get sshProfileStatusAuthFailed => '认证失败';

  @override
  String get sshProfileTest => '测试';

  @override
  String get sshProfileConnect => '连接';

  @override
  String get sshProfileDisconnect => '断开';

  @override
  String get sshProfileEdit => '编辑';

  @override
  String get sshProfileDelete => '删除';

  @override
  String get sshProfileRefresh => '刷新';

  @override
  String get sshProfileTestSuccess => '连接成功';

  @override
  String get sshProfileTestFailedHostKey => '主机密钥未获信任';

  @override
  String get sshProfileTestFailedAuth => '身份验证失败';

  @override
  String sshProfileTestFailedAborted(String detail) {
    return '登录前连接已断开：$detail';
  }

  @override
  String sshProfileTestFailedDetail(String detail) {
    return '连接测试失败：$detail';
  }

  @override
  String sshProfileConnectSuccess(String host) {
    return '已连接到 $host';
  }

  @override
  String get sshHostKeyUnknownTitle => '验证 SSH 主机密钥';

  @override
  String sshHostKeyUnknownBody(String host) {
    return 'KiteTerm 尚未见过 $host。请确认指纹与该机器一致后再信任。';
  }

  @override
  String get sshHostKeyMismatchTitle => 'SSH 主机密钥已变更';

  @override
  String sshHostKeyMismatchBody(String host) {
    return '$host 的主机密钥与 KiteTerm 先前保存的不一致。可能是系统重装，也可能是连接被劫持。';
  }

  @override
  String get sshHostKeyFingerprintLabel => '指纹';

  @override
  String get sshHostKeyPreviousFingerprintLabel => '先前信任的指纹';

  @override
  String sshHostKeyKeyTypeLabel(String keyType) {
    return '密钥类型：$keyType';
  }

  @override
  String get sshHostKeyTrust => '信任并继续';

  @override
  String get sshHostKeyReplaceTrust => '替换并信任';

  @override
  String get sshProfileFormTitleNew => '新的 SSH 目标';

  @override
  String get sshProfileFormTitleEdit => '编辑 SSH 目标';

  @override
  String get sshProfileFormLabel => '标签';

  @override
  String get sshProfileFormLabelHint => '我的服务器';

  @override
  String get sshProfileFormHost => '主机或别名';

  @override
  String get sshProfileFormHostHint => 'server、deploy@server:2222';

  @override
  String get sshProfileFormUsername => '用户名';

  @override
  String get sshProfileFormUsernameHint => 'deploy';

  @override
  String get sshProfileFormPort => '端口';

  @override
  String get sshProfileFormPortInvalid => '端口须在 1–65535 之间';

  @override
  String get sshProfileFormIdentityFile => '身份文件';

  @override
  String get sshProfileFormIdentityFileHint => '~/.ssh/id_ed25519';

  @override
  String get sshProfileFormIdentityFileHelper => '可选。填写后从磁盘读取私钥。';

  @override
  String get sshProfileFormIdentityFileBrowse => '浏览…';

  @override
  String get sshProfileFormIdentityFileMissing => '找不到身份文件';

  @override
  String get sshProfileFormPassphrase => '密钥口令';

  @override
  String get sshProfileFormPassphraseHint => '可选';

  @override
  String get sshProfileFormPassword => '密码';

  @override
  String get sshProfileFormPasswordHint => '未设置身份文件时使用';

  @override
  String get sshProfileFormPasswordHintEdit => '留空则保留已保存密码';

  @override
  String get sshProfileFormPasswordHelper => '若已提供身份文件则可不填。';

  @override
  String get sshProfileFormCredentialRequired => '请提供身份文件或密码。';

  @override
  String get sshProfileFormFieldRequired => '必填';

  @override
  String get sshProfileSelectorManage => '管理 SSH 服务器…';

  @override
  String get sshDefaultWorkingDirectoryTitle => 'SSH 默认工作目录';

  @override
  String get sshDefaultWorkingDirectorySubtitle =>
      'SSH 启动没有工作区路径时使用的远端工作目录；留空则不切换目录。';

  @override
  String get cliExecutablePathReset => '重置';

  @override
  String get terminalFind => '在终端中查找';

  @override
  String get terminalFindNoResults => '无匹配';

  @override
  String get terminalDropCrossMachineRejected => '无法将本地文件拖入远程终端';

  @override
  String get editorSave => '保存';

  @override
  String get editorCut => '剪切';

  @override
  String get editorCopy => '复制';

  @override
  String get editorCopyAsAiContext => '复制为 AI 上下文';

  @override
  String get editorPaste => '粘贴';

  @override
  String get editorSelectAll => '全选';

  @override
  String get editorUndoEdit => '撤销';

  @override
  String get editorRedoEdit => '重做';

  @override
  String get editorSendToAgent => '发送到 Agent';

  @override
  String get editorCopyPathWithLines => '复制路径与行号';

  @override
  String get agentReferenceSent => '引用已发送到当前终端';

  @override
  String get agentReferenceNoSession => '此工作区暂无运行中的会话终端';

  @override
  String get agentReferenceNoRoot => '此文件不在工作区目录内';

  @override
  String get agentReferenceCrossMachine => '此文件与终端不在同一台机器上';

  @override
  String get editorRevertChanges => '撤销修改';

  @override
  String get editorUnsavedChangesTitle => '未保存的更改';

  @override
  String editorUnsavedChangesDiscardMultiple(int count) {
    return '放弃 $count 个文件中的未保存修改？';
  }

  @override
  String get editorDiscard => '放弃';

  @override
  String get editorNotReady => '编辑器未就绪';

  @override
  String get editorGotoLineTitle => '跳转到行';

  @override
  String get editorGotoSymbolTitle => '跳转到符号';

  @override
  String get editorGotoSymbolHint => '过滤符号…';

  @override
  String get editorGotoSymbolNone => '此文件中未找到符号。';

  @override
  String editorGotoLineRangeHint(int total) {
    return '输入 1 到 $total 之间的行号';
  }

  @override
  String get editorGotoLineSubmit => '跳转';

  @override
  String get editorBinaryFileHint => '二进制文件将使用系统默认应用打开。';

  @override
  String get editorFileNotFound => '找不到文件';

  @override
  String get editorFileTooLarge => '文件过大，无法在 KiteTerm 中编辑（上限 2 MB）。';

  @override
  String get editorImageTooLarge => '图片过大，无法在 KiteTerm 中预览（上限 25 MB）。';

  @override
  String get editorImageDecodeFailed => '无法解码此图片。';

  @override
  String get editorCouldNotReadFile => '无法读取文件';

  @override
  String get editorFileReadOnly => '文件为只读';

  @override
  String get editorFindHint => '查找';

  @override
  String get editorReplaceHint => '替换为';

  @override
  String get editorFindToggleReplace => '切换替换';

  @override
  String get editorFindPrevious => '上一个匹配';

  @override
  String get editorFindNext => '下一个匹配';

  @override
  String get editorFindClose => '关闭查找';

  @override
  String get editorFindReplace => '替换';

  @override
  String get editorFindReplaceAll => '全部替换';

  @override
  String get editorFindNoResults => '无结果';

  @override
  String get editorFindCaseSensitive => '区分大小写';

  @override
  String get editorFindRegex => '正则表达式';

  @override
  String editorSaveFailed(String error) {
    return '保存失败：$error';
  }

  @override
  String get fileTreeRevealActiveFile => '定位当前文件';

  @override
  String get fileTreeRevealInTree => '在文件树中定位';

  @override
  String get fileTreeRefresh => '刷新';

  @override
  String get fileTreeShowFilter => '显示筛选';

  @override
  String get fileTreeHideFilter => '隐藏筛选';

  @override
  String get fileTreeRevealFailed => '无法在文件树中定位该文件';

  @override
  String get fileTreeOpenWithSystemApp => '用系统应用打开';

  @override
  String get fileTreeCopyPath => '复制路径';

  @override
  String get fileTreeDeleteItemTitle => '删除';

  @override
  String fileTreeDeleteItemConfirm(String name) {
    return '删除「$name」？';
  }

  @override
  String get fileTreeNewFile => '新建文件';

  @override
  String get fileTreeNewFolder => '新建文件夹';

  @override
  String get fileTreeCreateNameHint => '名称';

  @override
  String get fileTreeCut => '剪切';

  @override
  String get fileTreeCopy => '复制';

  @override
  String get fileTreePaste => '粘贴';

  @override
  String get fileTreeRename => '重命名';

  @override
  String get fileTreeRenameTitle => '重命名';

  @override
  String get fileTreeOpenInFileManager => '在文件管理器中打开';

  @override
  String get fileTreeOpenInTerminal => '在终端中打开';

  @override
  String get fileTreeCopyRelativePath => '复制相对路径';

  @override
  String get fileTabReloadFromDisk => '从磁盘刷新';

  @override
  String get editorShowBlameBarTitle => 'Blame 栏';

  @override
  String get editorShowBlameBarDescription =>
      '在工作区底部状态栏显示当前行的 git blame（对所有工作区生效）';

  @override
  String get editorReloadOnTabActivateTitle => '切回标签页时从磁盘刷新';

  @override
  String get editorReloadOnTabActivateDescription =>
      '切回某个文件标签页时，若文件在应用外被修改且没有未保存的修改，则自动从磁盘重新读取。有未保存修改的文件不受影响。';

  @override
  String get blameNoHistory => '此行没有 blame 信息';

  @override
  String get blameNotCommittedYet => '尚未提交';

  @override
  String get blameUnknownAuthor => '未知作者';

  @override
  String get blameUnknownDate => '未知日期';

  @override
  String blameLineSummary(String author, String ago, String subject) {
    return '$author（$ago），$subject';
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
    return '$days 天前';
  }

  @override
  String blameTimeMonthsAgo(int months) {
    return '$months 个月前';
  }

  @override
  String blameTimeYearsAgo(int years) {
    return '$years 年前';
  }

  @override
  String get fileTabReloadDone => '已从磁盘刷新';

  @override
  String get fileTabReloadFailed => '刷新文件失败';

  @override
  String get fileTabReloadDirtyTitle => '未保存的修改';

  @override
  String get fileTabReloadDirtyMessage => '该文件有未保存的修改，从磁盘刷新会丢弃这些修改。';

  @override
  String get fileTabReloadDiscard => '丢弃并刷新';

  @override
  String workspaceStatusBarChanges(int count) {
    return '$count 个变更文件';
  }

  @override
  String workspaceStatusBarCaret(int line, int column) {
    return '行 $line，列 $column';
  }

  @override
  String get workspaceStatusBarUnsaved => '未保存';

  @override
  String get workspaceStatusBarBlameLoading => '正在读取 blame…';

  @override
  String get fileTreeSearchScope => '搜索范围';

  @override
  String get fileTreeSearchScopeExclude => '排除出搜索范围';

  @override
  String get fileTreeSearchScopeInclude => '添加到搜索范围';

  @override
  String get fileTreeSearchScopeRootNotAllowed => '工作区根目录本身不能作为搜索范围规则。';

  @override
  String fileTreeSearchScopeExcluded(String path) {
    return '已排除出搜索范围：$path';
  }

  @override
  String fileTreeSearchScopeIncluded(String path) {
    return '已添加到搜索范围：$path';
  }

  @override
  String get fileTreePasteDone => '已粘贴';

  @override
  String get fileTreeFileCreated => '已创建文件';

  @override
  String get fileTreeFolderCreated => '已创建文件夹';

  @override
  String get fileTreeRenameDone => '已重命名';

  @override
  String get fileTreeDeleteDone => '已删除';

  @override
  String get fileTreeInvalidName => '名称无效';

  @override
  String get fileTreeItemExists => '同名项目已存在';

  @override
  String get fileTreeSourceMissing => '源文件不存在';

  @override
  String get fileTreeInvalidPasteTarget => '无法粘贴到此处';

  @override
  String get fileTreeOpenInTerminalFailed => '无法打开终端';

  @override
  String get terminalOpenLink => '打开链接';

  @override
  String get terminalExportScrollback => '导出滚动缓冲…';

  @override
  String get terminalCopySelectHint => '按住 Shift 选择复制';

  @override
  String get workspaceTerminalNoWorkingDirectory => '请先连接会话以打开 Shell 终端';

  @override
  String get workspaceTerminalNewSession => '新建终端';

  @override
  String get workspaceTerminalNewSshSession => '新建 SSH 会话…';

  @override
  String get workspaceTerminalSettings => '设置';

  @override
  String get workspaceTerminalThemeClassicDark => '经典暗色';

  @override
  String get workspaceTerminalThemeHighContrast => '高对比';

  @override
  String get workspaceTerminalSshConnectFailed => 'SSH 配置未找到或连接失败';

  @override
  String get workspaceToolsResolveFailed => '无法打开工作区工具';

  @override
  String get workspaceToolsResolveFailedHint => '请确认远程机器可连通后再重试。';

  @override
  String get workspaceTerminalSplitRight => '向右拆分';

  @override
  String get workspaceTerminalSplitDown => '向下拆分';

  @override
  String get workspaceTerminalLayout => '布局';

  @override
  String get workspaceTerminalLayoutSingle => '单窗格';

  @override
  String get workspaceTerminalLayoutColumns2 => '2 列';

  @override
  String get workspaceTerminalLayoutColumns3 => '3 列';

  @override
  String get workspaceTerminalLayoutGrid => '2×2 网格';

  @override
  String get workspaceTerminalLayoutMainStack => '主窗格 + 堆叠';

  @override
  String get workspaceTerminalEqualize => '均分窗格';

  @override
  String get workspaceTerminalZoomPane => '缩放窗格';

  @override
  String get workspaceTerminalUnzoomPane => '取消缩放';

  @override
  String get workspaceTerminalClosePane => '关闭窗格';

  @override
  String get workspaceTerminalClearScreen => '清屏';

  @override
  String get workspaceTerminalSearch => '搜索';

  @override
  String get workspaceTerminalCommandLog => '命令日志';

  @override
  String get workspaceTerminalResumeSessions => '恢复 CLI 会话';

  @override
  String get workspaceTerminalResumeSessionsEmpty => '此目录没有 CLI 会话';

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
  String get agentCliSessionsAllAgents => '全部 Agent';

  @override
  String get commandLogTitle => '命令日志';

  @override
  String get commandLogRefresh => '刷新';

  @override
  String get commandLogOpenFolder => '打开日志目录';

  @override
  String get commandLogClose => '关闭';

  @override
  String get commandLogAllWorkspaces => '全部工作区';

  @override
  String get commandLogAllSurfaces => '全部标签页';

  @override
  String get commandLogAllPanes => '全部窗格';

  @override
  String get commandLogSearchHint => '搜索命令或工作目录';

  @override
  String get commandLogClearFilters => '清除筛选';

  @override
  String get commandLogColumnTime => '时间';

  @override
  String get commandLogColumnWorkspace => '工作区';

  @override
  String get commandLogColumnSurface => '标签页';

  @override
  String get commandLogColumnPane => '窗格';

  @override
  String get commandLogColumnCommand => '命令';

  @override
  String get commandLogColumnDirectory => '工作目录';

  @override
  String get commandLogColumnExitCode => '退出码';

  @override
  String get commandLogColumnDuration => '时长';

  @override
  String get commandLogEmpty => '暂无命令记录。Shell 上报提示符标记（OSC 133）后会自动记录。';

  @override
  String get commandLogNoMatches => '没有命令匹配当前筛选';

  @override
  String commandLogEntryCount(int count) {
    return '$count 条';
  }

  @override
  String commandLogSkippedLines(int count) {
    return '已跳过 $count 行无法解析的记录';
  }

  @override
  String get commandLogCopyCommand => '复制命令';

  @override
  String get commandLogCopied => '命令已复制';

  @override
  String get commandLogInsertIntoPane => '插入到当前窗格';

  @override
  String get commandLogRunInPane => '在当前窗格执行';

  @override
  String get commandHistoryTitle => '命令历史';

  @override
  String commandHistoryPaneTitle(String pane) {
    return '命令历史 · 窗格 $pane';
  }

  @override
  String get commandHistorySearchHint => '搜索命令';

  @override
  String get commandHistoryHint => 'Enter = 执行，Shift+Enter = 插入';

  @override
  String get commandHistoryEmpty => '该窗格暂无命令历史。';

  @override
  String get commandHistoryNoMatches => '没有匹配的命令';

  @override
  String commandHistoryCount(int count) {
    return '$count 条命令';
  }

  @override
  String get commandHistoryCopy => '复制';

  @override
  String get commandHistoryCopied => '已复制命令';

  @override
  String get commandHistoryInsert => '插入';

  @override
  String get commandHistoryRun => '执行';

  @override
  String get commandHistoryClose => '关闭';

  @override
  String get newPaneModeTitle => '新窗口默认模式';

  @override
  String get newPaneModeDescription =>
      '新建终端窗口或分屏时使用的模式。终端 = 普通 shell；聊天 = 一边跑 agent CLI，一边把它的会话显示成对话。已经打开的窗口不受影响。';

  @override
  String get newPaneModeTerminal => '终端';

  @override
  String get newPaneModeChat => '聊天';

  @override
  String get chatAgentCommandTitle => '聊天模式的启动命令';

  @override
  String get chatAgentCommandDescription =>
      '可填写普通命令，或用 pi --mode rpc、codex app-server、claude --print --output-format stream-json、opencode acp、omp acp 启用原生聊天。原生聊天使用独立的 shell。';

  @override
  String get hostSettingsSectionTitle => '桌面端设置';

  @override
  String hostSettingsRowSubtitle(String url) {
    return '$url · 新窗口默认模式与启动命令';
  }

  @override
  String get hostSettingsConnecting => '正在连接桌面…';

  @override
  String get hostSettingsUnreachable => '连不上这台桌面。确认它在同一网络、并且开着设备配对。';

  @override
  String get hostPaneDefaultsTitle => '桌面窗口默认值';

  @override
  String get hostPaneDefaultsModeDescription => '桌面端新建窗口或分屏时使用的模式。只影响之后新开的窗口。';

  @override
  String get hostPaneDefaultsCommandDescription =>
      '聊天窗口建好后敲进它自己 shell 的命令，例如 claude、bash -lc pi。';

  @override
  String get hostPaneDefaultsFootnote =>
      '这些值存在桌面上，桌面端自己的设置页会同步显示同样的内容。已经打开的窗口不受影响。';

  @override
  String get hostPaneDefaultsSaved => '已保存到桌面';

  @override
  String get hostPaneDefaultsFailed => '保存失败，已回读桌面当前的值';

  @override
  String get terminalScrollbackLinesTitle => '终端滚动缓冲行数';

  @override
  String get terminalScrollbackLinesDescription => '每个会话终端保留的最大行数';

  @override
  String get terminalLinkClickOpensInAppTitle => '在应用内打开终端链接';

  @override
  String get terminalLinkClickOpensInAppDescription =>
      '左键点击链接和文件路径时在 KiteTerm 内打开，而不是交给正在运行的程序。Ctrl/Cmd+点击始终在应用内打开。';

  @override
  String terminalParkedSendPending(String content) {
    return '已发送，等待接收：$content';
  }

  @override
  String get terminalParkedSendDismiss => '关闭';

  @override
  String get terminalMirrorTakeoverTitle => '手机正在使用此终端';

  @override
  String terminalMirrorTakeoverHint(int cols, int rows) {
    return '$cols×$rows · 手机断开后本窗格自动恢复';
  }

  @override
  String get mailbox => '信箱';

  @override
  String get openExistingSessionStartsTerminalTitle => '打开已有会话时直接启动终端';

  @override
  String get openExistingSessionStartsTerminalDescription =>
      '开启后，打开已保存会话会立即连接终端。关闭（默认）时先显示聊天视图，发送消息后才启动终端。';

  @override
  String get simpleModeDefaultFullAccessTitle => '简单模式默认：完全访问';

  @override
  String get simpleModeDefaultFullAccessDescription =>
      '开启（默认）时，简单模式落地页默认使用完全访问权限。工作区里权限芯片的选择仍会覆盖并按工作区持久化。';

  @override
  String get notifyOnSessionIdleTitle => 'Agent 空闲系统通知';

  @override
  String get notifyOnSessionIdleDescription =>
      '终端输出结束一轮并进入空闲（agent 完成一轮）时，除应用内通知中心外，同时发送操作系统通知。';

  @override
  String get notifyOnPtyIdleTitle => '终端输出静默时通知';

  @override
  String get notifyOnPtyIdleDescription =>
      '默认关闭。对不上报状态的终端，用 PTY 输出转为静默来猜测一轮结束；构建、跑测试这类长命令也会触发。能通过状态钩子上报的 Agent 无需此项即可精确通知。';

  @override
  String get barkPushSectionTitle => '手机推送（Bark）';

  @override
  String get barkPushSectionSubtitle =>
      '手机未连接到本桌面时也能收到。通知里带工作区名和标签页标题，便于区分多个 Agent。';

  @override
  String get barkPushModeTitle => '推送 Agent 通知到 Bark';

  @override
  String get barkPushModeDescription => '包含完成一轮、等待授权、被打断三类。';

  @override
  String get barkPushMobileInputOnlyTitle => '仅手机输入的对话';

  @override
  String get barkPushMobileInputOnlyDescription =>
      '只在本轮最后一次输入来自配对手机时推送；桌面键盘输入说明你就在电脑前';

  @override
  String get barkPushModeOff => '关闭';

  @override
  String get barkPushScheduleTitle => '推送时间表';

  @override
  String get barkPushScheduleDescription => '按周几和本地时间段过滤推送。被过滤的通知直接丢弃，不会补发。';

  @override
  String get barkPushScheduleModeOff => '关闭';

  @override
  String get barkPushScheduleModeAllow => '白名单';

  @override
  String get barkPushScheduleModeBlock => '黑名单';

  @override
  String get barkPushScheduleDaysLabel => '星期';

  @override
  String get barkPushScheduleTimeLabel => '时间段';

  @override
  String get barkPushScheduleStartTime => '开始时间';

  @override
  String get barkPushScheduleEndTime => '结束时间';

  @override
  String get barkPushScheduleOvernightHint => '该时间段跨过午夜，星期指起始那天。';

  @override
  String get barkPushModeDisconnected => '仅在无手机连接时';

  @override
  String get barkPushModeAlways => '总是推送';

  @override
  String get barkPushServerTitle => 'Bark 服务器';

  @override
  String get barkPushServerDescription => '自建服务器才需要改。只填源地址，不要带 /push 路径。';

  @override
  String get barkPushDeviceKeyTitle => '设备 Key';

  @override
  String get barkPushDeviceKeyDescription =>
      '在 Bark App 首页获取。存放在系统钥匙串，不写入偏好设置文件。';

  @override
  String get barkPushTest => '发送测试';

  @override
  String get barkPushTestOk => '测试推送已送达。';

  @override
  String get barkPushTestFailed => '测试推送失败';

  @override
  String get barkPushTestTitle => 'KiteTerm';

  @override
  String get barkPushTestBody => '推送通道正常。';

  @override
  String get notifyWhileWatchingTitle => '正在查看时也通知';

  @override
  String get notifyWhileWatchingDescription =>
      '开启（默认）时，即使应用在前台、且你正停在报告事件的那个终端上，仍然发送通知。关闭则对正在查看的终端不再打扰。';

  @override
  String get sessionIdleNotificationTitle => 'Agent 已就绪';

  @override
  String get sessionIdleNotificationSubtitle => '可以继续对话了';

  @override
  String get agentDoneNotificationTitle => 'Agent 已完成';

  @override
  String get agentDoneNotificationBody => 'Agent 完成了本轮，等待你的下一步。';

  @override
  String get agentInterruptedNotificationTitle => 'Agent 已中断';

  @override
  String get agentInterruptedNotificationBody => 'Agent 本轮被取消。';

  @override
  String get agentWaitingNotificationTitle => 'Agent 需要授权';

  @override
  String get agentWaitingNotificationBody => 'Agent 正在等待你的授权以继续。';

  @override
  String get credentialPushOptInTitle => '把凭证推送到此机器';

  @override
  String get credentialPushOptInSubtitle => '供远程成员认证使用。';

  @override
  String get credentialPushConfirmTitle => '确认把凭证推送到远程主机？';

  @override
  String credentialPushConfirmBody(Object host) {
    return 'provider 密钥将写入远程主机 $host。请仅对你信任的机器开启。轮换密钥后需重推到每台已开启的机器。';
  }

  @override
  String get credentialPushConfirmAction => '推送凭证';

  @override
  String get rootSandboxEnvOptInTitle => '为 root 注入 IS_SANDBOX';

  @override
  String get rootSandboxEnvOptInSubtitle =>
      'root 启动 Claude 时保留 skip-permissions。';

  @override
  String get rootSandboxEnvConfirmTitle => '确认为 root 启用 sandbox 环境变量？';

  @override
  String rootSandboxEnvConfirmBody(Object host) {
    return '在 $host 上以 root 启动 Claude 时，KiteTerm 将设置 IS_SANDBOX=1 并保留 --dangerously-skip-permissions。请仅对你信任的机器开启。';
  }

  @override
  String get rootSandboxEnvConfirmAction => '启用';

  @override
  String get workspaceFoldersSectionTitle => '工作区目录与机器';

  @override
  String get workspaceFoldersEditorHint =>
      '每个目录单独指定所在机器与路径。全部本地 = 本地工作区；全部同一远程 = 项目远程；跨机 = 混合工作区（成员远程）。';

  @override
  String get workspaceFoldersMixedTargetsLockedHint =>
      '混合工作区：各目录所在机器已固定。可在上方现有机器上添加路径；成员分配请使用下方「分配」按钮。';

  @override
  String get workspaceFoldersPersonalTargetsLockedHint =>
      '个人身份下无法更改目录所在机器。请切换到团队身份配置机器与目录。';

  @override
  String get workspaceTopologyLocal => '本地工作区';

  @override
  String get workspaceTopologyRemote => '远程工作区';

  @override
  String get workspaceTopologyMixed => '混合工作区';

  @override
  String get workspaceTypeLabel => '类型';

  @override
  String get mixedWorkspaceCreateSessionBlocked =>
      '请先在团队设置中确认机器分配，再在此混合工作区新建对话。';

  @override
  String get mixedWorkspaceSessionLaunchBlocked =>
      '该对话的机器分配已失效。请在团队设置中确认分配后新建对话。';

  @override
  String get sessionLaunchMissingWorkspace => '找不到该对话所属的工作区。';

  @override
  String get sessionLaunchMissingTeamMember => '团队成员不可用，请选择团队后重试。';

  @override
  String get workspaceFolderTargetLabel => '所在机器';

  @override
  String get workspaceFoldersPickTarget => '选择机器';

  @override
  String get workspaceDeadTargetBadge => '机器不可用';

  @override
  String get workspaceDeadTargetRemap => '重新映射…';

  @override
  String get workspaceDeadTargetRemapTitle => '重新映射机器';

  @override
  String workspaceDeadTargetRemapBody(String from) {
    return '将 $from 替换为另一台机器。目录路径不会改动，目标机器上必须已有相同路径。';
  }

  @override
  String get workspaceDeadTargetRemapPickFrom => '失效机器';

  @override
  String get workspaceDeadTargetRemapPickTo => '替换为';

  @override
  String get workspaceDeadTargetRemapConfirm => '重新映射';

  @override
  String get workspaceDeadTargetRemapNothing => '没有可映射的目标。';

  @override
  String get workspaceDeadTargetRemapFailed => '无法重新映射机器。';

  @override
  String get workspaceDeadTargetRemapFromLaunch => '重新映射机器…';

  @override
  String get homeTargetTitle => '主设备';

  @override
  String get homeTargetSubtitle =>
      'KiteTerm 存放团队、工作区与配置的位置（控制面）。切换会使用独立的数据目录，不会自动迁移。';

  @override
  String bootstrapStartupFailed(String error) {
    return '启动失败：$error';
  }

  @override
  String get bootstrapUseNativeStorageInstead => '改用 Windows 本地存储';

  @override
  String get providers => '提供商';

  @override
  String providerListModelCount(int count) {
    return '$count 个模型';
  }

  @override
  String get proxyOnShort => '代理开';

  @override
  String get proxyOffShort => '代理关';

  @override
  String get type => '类型';

  @override
  String get proxy => '代理';

  @override
  String get reveal => '显示';

  @override
  String get hide => '隐藏';

  @override
  String get claudeLaunchCredentialsMissingWarning =>
      '该 Team 绑定的 Claude Official Provider 缺少凭据，请在 Providers 设置中登录。';

  @override
  String get api => 'api';

  @override
  String get account => 'account';

  @override
  String get models => '模型';

  @override
  String get enabled => '启用';

  @override
  String get edit => '编辑';

  @override
  String get name => '名称';

  @override
  String get summary => '摘要';

  @override
  String get validation => '验证';

  @override
  String get validate => '校验';

  @override
  String get back => '返回';

  @override
  String get members => '成员';

  @override
  String get configure => '配置';

  @override
  String get teamConfig => '团队配置';

  @override
  String get teamSettings => '团队设置';

  @override
  String get confirm => '确认';

  @override
  String get dangerZone => '危险操作';

  @override
  String get memberName => '成员名称';

  @override
  String get provider => '提供商';

  @override
  String get model => '模型';

  @override
  String get agent => 'Agent 预设';

  @override
  String get prompt => '提示词';

  @override
  String get appProviderClaudeAuthTokenDefault => 'ANTHROPIC_AUTH_TOKEN（默认）';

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
  String get notes => '备注';

  @override
  String get aboutTitle => '关于';

  @override
  String get aboutPageSubtitle => 'KiteTerm 版本与应用更新。';

  @override
  String get aboutGitHub => 'GitHub';

  @override
  String get aboutCurrentVersion => '当前版本';

  @override
  String get aboutVersionLoading => '加载中…';

  @override
  String get appUpdateCheck => '检查更新';

  @override
  String get appUpdateAutoCheck => '自动检查更新';

  @override
  String get appUpdateAutoCheckHint => '每次启动时自动从 GitHub 检查新版本。';

  @override
  String get appUpdateSkipVersion => '跳过此版本';

  @override
  String get appUpdateDownloadInstall => '下载并安装';

  @override
  String get appUpdateUpToDate => '已是最新版本。';

  @override
  String get appUpdateDownloading => '正在下载更新…';

  @override
  String get appUpdateInstalling => '正在安装更新…';

  @override
  String get appUpdateViewRelease => '在 GitHub 查看发布';

  @override
  String get appUpdateViewReleases => '查看发布';

  @override
  String appUpdateNewVersion(String version) {
    return '新版本 $version 可用';
  }

  @override
  String get appUpdateDialogTitle => '发现新版本';

  @override
  String get appUpdateLatestVersion => '最新版本';

  @override
  String get appUpdateChangelogTitle => '更新内容';

  @override
  String get appUpdateChangelogDefaultSection => '更新';

  @override
  String get appUpdateLater => '以后更新';

  @override
  String get appUpdateDownloadInBackground => '后台下载';

  @override
  String get onboardingSkip => '跳过';

  @override
  String get onboardingPrevious => '上一步';

  @override
  String get onboardingNext => '下一步';

  @override
  String get onboardingGetStarted => '开始使用';

  @override
  String get onboardingAppearanceTitle => '选择语言与外观';

  @override
  String get onboardingAppearanceSubtitle => '可随时在「设置 → 布局」中修改。';

  @override
  String get onboardingSshTitle => '配置 SSH 连接';

  @override
  String get onboardingSshSubtitle => 'Android 通过 SSH 在远程主机运行 AI CLI。';

  @override
  String get onboardingRerunSetup => '重新运行设置向导';

  @override
  String get debugLogTitle => '调试日志';

  @override
  String get debugLogWriteToFile => '把日志写入文件';

  @override
  String get debugLogWriteToFileHint => '默认关闭。复现问题前先打开，然后回到这里复制日志。';

  @override
  String get debugLogDisabledHint => '文件日志未开启，所以什么都没写。先在上面打开，复现问题，再回来查看。';

  @override
  String get debugLogNoFile => '还没有日志文件';

  @override
  String get debugLogCopyAll => '复制全部日志';

  @override
  String get debugLogCopied => '日志已复制';

  @override
  String get logViewerTitle => '日志';

  @override
  String get logViewerSubtitle => '应用数据目录下的运行日志与错误记录。';

  @override
  String get logViewerSearchHint => '搜索日志…';

  @override
  String get logViewerWrapLines => '自动换行';

  @override
  String get logViewerReverseOrder => '从最新内容开始';

  @override
  String get logViewerCompactView => '简洁视图';

  @override
  String logViewerLineCount(int count) {
    return '$count 行';
  }

  @override
  String get logViewerActionsMenu => '更多操作';

  @override
  String get logViewerRefresh => '刷新';

  @override
  String get logViewerCopyPath => '复制日志路径';

  @override
  String get logViewerClearOld => '清理过期日志';

  @override
  String get logViewerEmpty => '暂无日志文件';

  @override
  String get logViewerEmptyHint => '应用运行后会在此生成日志。';

  @override
  String get logViewerPendingTitle => '日志尚未写入磁盘';

  @override
  String get logViewerPendingBody => '以下为等待写入文件的缓冲条目：';

  @override
  String logViewerLoadFilesFailed(String error) {
    return '加载日志列表失败：$error';
  }

  @override
  String logViewerReadFailed(String error) {
    return '读取日志失败：$error';
  }

  @override
  String get logViewerClearDone => '已清理过期日志';

  @override
  String logViewerClearFailed(String error) {
    return '清理失败：$error';
  }

  @override
  String logViewerPathCopied(String name) {
    return '已复制路径：$name';
  }

  @override
  String get initErrorTitle => '应用启动失败';

  @override
  String get initErrorDetails => '错误信息';

  @override
  String get initErrorStackTrace => '堆栈跟踪';

  @override
  String get initErrorPendingLogs => '待写入日志';

  @override
  String get initErrorViewLogs => '查看日志';

  @override
  String get initErrorCopyReport => '复制报告';

  @override
  String get initErrorCopy => '复制';

  @override
  String get initErrorCopied => '已复制';

  @override
  String get initErrorStackEmpty => '（堆栈为空）';

  @override
  String initErrorVersion(String version, String build) {
    return '版本 $version（$build）';
  }

  @override
  String get diffIgnoreWhitespace => '忽略空白';

  @override
  String get diffPreviousChange => '上一处更改';

  @override
  String get diffNextChange => '下一处更改';

  @override
  String get diffViewSideBySide => '并排';

  @override
  String get diffViewUnified => '统一';

  @override
  String get diffOpenSourceFile => '打开源文件';

  @override
  String get diffShowAllLines => '显示全部';

  @override
  String get diffNoChanges => '没有更改';

  @override
  String get fileDiffToggleFile => '文件';

  @override
  String get fileDiffToggleDiff => 'Diff';

  @override
  String diffChangeCounter(int current, int total) {
    return '$current / $total';
  }

  @override
  String get notificationCenterTitle => '通知';

  @override
  String get notificationEmpty => '暂无通知';

  @override
  String get notificationMarkAllRead => '全部标为已读';

  @override
  String get notificationClearAll => '清空';

  @override
  String get notificationMarkRead => '标为已读';

  @override
  String get notificationDelete => '删除';

  @override
  String notificationSourceTerminal(String code) {
    return '终端 OSC $code';
  }

  @override
  String get notificationSourceAgent => '智能体';

  @override
  String get notificationTimeJustNow => '刚刚';

  @override
  String notificationTimeMinutesAgo(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String notificationTimeHoursAgo(int hours) {
    return '$hours 小时';
  }

  @override
  String notificationTimeDaysAgo(int days) {
    return '$days 天';
  }

  @override
  String get toolchainGit => 'Git';

  @override
  String get toolchainNode => 'Node.js';

  @override
  String get worktreeCreateTitle => '新建 worktree';

  @override
  String get worktreeBranchLabel => '分支名';

  @override
  String get worktreeModeNewBranch => '新建分支';

  @override
  String get worktreeModeExistingBranch => '已有分支';

  @override
  String get worktreeBaseRefLabel => '基线（可选）';

  @override
  String get worktreeBaseRefHint => '默认当前 HEAD';

  @override
  String get worktreePathLabel => '位置';

  @override
  String get worktreeStartConversation => '创建后在此开始一个会话';

  @override
  String get worktreeCreateAction => '创建';

  @override
  String worktreeCreateFailed(Object error) {
    return '创建 worktree 失败：$error';
  }

  @override
  String get worktreeNewWorktreeTooltip => '新建 worktree';

  @override
  String get worktreeRefreshTooltip => '刷新 worktree 列表';

  @override
  String get shortcutsWorkspaceNextTab => '下一个工作区标签';

  @override
  String get shortcutsWorkspacePrevTab => '上一个工作区标签';

  @override
  String get shortcutsWorkspaceCloseTab => '关闭工作区标签';

  @override
  String get shortcutsWorkspaceReopenClosed => '重新打开已关闭的工作区标签';

  @override
  String get shortcutsQuickOpen => '快速打开';

  @override
  String get shortcutsContentFind => '在文件或终端中查找';

  @override
  String get shortcutsEditorGotoLine => '跳转到编辑器行号';

  @override
  String get shortcutsEditorGotoSymbol => '跳转到编辑器符号';

  @override
  String get shortcutsSearchInFiles => '在文件中搜索';

  @override
  String get quickOpenSearchHint => '搜索会话或文件…';

  @override
  String get quickOpenIndexing => '正在索引文件…';

  @override
  String get quickOpenRecentSessions => '最近会话';

  @override
  String get workspaceNavSearchHint => '搜索工作区';

  @override
  String get quickOpenRecent => '最近打开';

  @override
  String get quickOpenEmptyRecent => '输入以搜索会话或文件';

  @override
  String get quickOpenNoResults => '没有匹配的会话或文件';

  @override
  String quickOpenTruncated(int count) {
    return '工作区较大 — 仅显示前 $count 个文件';
  }

  @override
  String get shortcutsStripNextTab => '下一个标签';

  @override
  String get shortcutsStripPrevTab => '上一个标签';

  @override
  String get shortcutsSessionNewTab => '新建终端';

  @override
  String get shortcutsSessionCloseTab => '关闭会话标签';

  @override
  String shortcutsStripFocusTab(int n) {
    return '切换到第 $n 个标签';
  }

  @override
  String get shortcutsToggleSidebar => '切换侧边栏';

  @override
  String get shortcutsTogglePanel => '切换终端面板';

  @override
  String get shortcutsToggleSecondarySidebar => '切换次侧边栏';

  @override
  String get shortcutsZoomIn => '放大';

  @override
  String get shortcutsZoomOut => '缩小';

  @override
  String get shortcutsZoomReset => '重置缩放';

  @override
  String get shortcutsComposeSubmit => '发送消息';

  @override
  String get shortcutsComposeNewline => '插入换行';

  @override
  String get shortcutsShowCheatsheet => '显示键盘快捷键';

  @override
  String get shortcutsCategoryNavigation => '导航';

  @override
  String get shortcutsCategoryTabs => '标签';

  @override
  String get shortcutsCategoryView => '视图';

  @override
  String get shortcutsCategoryZoom => '缩放';

  @override
  String get shortcutsCategoryCompose => '输入框';

  @override
  String get shortcutsCategoryMeta => '通用';

  @override
  String get shortcutsCategoryTerminal => '终端';

  @override
  String get shortcutsSettingsTitle => '键盘快捷键';

  @override
  String get shortcutsPageSubtitle => '查看并自定义导航、标签、缩放和输入框的键盘快捷键。';

  @override
  String get shortcutsSearchHint => '搜索快捷键';

  @override
  String get shortcutsChangeAction => '更改…';

  @override
  String get shortcutsResetAction => '恢复默认';

  @override
  String get shortcutsUnbindAction => '取消绑定';

  @override
  String get shortcutsNotSet => '未设置';

  @override
  String get shortcutsResetAll => '全部重置';

  @override
  String get shortcutsResetAllConfirmTitle => '重置所有快捷键？';

  @override
  String get shortcutsResetAllConfirmMessage => '这会将所有键盘快捷键恢复为默认绑定。';

  @override
  String get shortcutsExport => '导出…';

  @override
  String get shortcutsImport => '导入…';

  @override
  String get shortcutsExportSuccess => '快捷键已导出。';

  @override
  String get shortcutsExportFailed => '无法导出快捷键。';

  @override
  String get shortcutsImportSuccess => '快捷键已导入。';

  @override
  String get shortcutsImportInvalidFile => '该文件不是有效的快捷键导出文件。';

  @override
  String get shortcutsImportConflictTitle => '替换冲突的快捷键？';

  @override
  String shortcutsImportConflictMessage(int count) {
    return '导入的快捷键与 $count 个现有绑定冲突。是否替换？';
  }

  @override
  String get shortcutsCheatsheetButton => '查看速查表';

  @override
  String get shortcutsCheatsheetTitle => '键盘快捷键';

  @override
  String get shortcutsCheatsheetEmpty => '没有匹配的快捷键。';

  @override
  String get shortcutsPressShortcutTitle => '按下快捷键';

  @override
  String get shortcutsPressShortcutHint =>
      '按下组合键进行绑定。按 Escape 取消，按 Backspace 取消绑定。';

  @override
  String get shortcutsPressShortcutUnsupportedKey => '该键无法绑定。';

  @override
  String shortcutsConflictMessage(String title) {
    return '已被“$title”使用。';
  }

  @override
  String get shortcutsReplaceAction => '替换';

  @override
  String get shortcutsConflictBadgeTooltip => '与另一个快捷键冲突';

  @override
  String get runAction => '运行';

  @override
  String get runStop => '停止';

  @override
  String get runRestart => '重新运行';

  @override
  String get runNewInstance => '新实例';

  @override
  String get runDebug => '调试';

  @override
  String get runBuild => '构建';

  @override
  String get runSelectConfiguration => '选择配置';

  @override
  String runCompoundConfiguration(String name) {
    return '$name（组合）';
  }

  @override
  String runSuggestedConfiguration(String name) {
    return '$name（建议）';
  }

  @override
  String get runConfigurationTooltip => '运行配置';

  @override
  String get runAlreadyRunningTitle => '配置已在运行';

  @override
  String get runAlreadyRunningMessage => '重新运行当前会话，还是再启动一个新实例？';

  @override
  String get runStopSessionTitle => '停止正在运行的会话？';

  @override
  String runStopSessionMessage(String name) {
    return '“$name”仍在运行。停止并关闭此标签页？';
  }

  @override
  String get runStopAndClose => '停止并关闭';

  @override
  String get runNoSessions => '暂无运行会话';

  @override
  String get runClearExited => '清除已退出的会话';

  @override
  String get runLoadingOutput => '正在加载运行输出…';

  @override
  String get runEmptyOutputHint => '运行配置后，输出将显示在这里';

  @override
  String runTypeUnknown(String type) {
    return '未知启动类型：$type';
  }

  @override
  String runTypeUnavailable(String type) {
    return '启动类型“$type”在此目标上不可用';
  }

  @override
  String runTypeUnavailableRemote(String type) {
    return '启动类型“$type”在远程目标上不可用';
  }

  @override
  String get runConfigureLaunchItems => '配置启动项';

  @override
  String get runConfigurationsEmpty => '暂无启动配置';

  @override
  String get runEditConfigurations => '编辑配置';

  @override
  String get runAddConfiguration => '添加配置';

  @override
  String get runDeleteConfiguration => '删除';

  @override
  String runDeleteConfigurationConfirm(String name) {
    return '删除配置“$name”？';
  }

  @override
  String get runStopAndDelete => '停止并删除';

  @override
  String get runApply => '应用';

  @override
  String get runDiscard => '放弃';

  @override
  String get runDiscardChangesTitle => '放弃更改？';

  @override
  String get runDiscardChangesMessage => '此配置有未保存的更改。应用、放弃，还是取消？';

  @override
  String get runSelectFolder => '选择文件夹';

  @override
  String get runConfigurationName => '名称';

  @override
  String get runConfigurationType => '类型';

  @override
  String get runTypeShellScript => 'Shell 脚本';

  @override
  String get runFieldCommand => '命令';

  @override
  String get runFieldArgs => '参数';

  @override
  String get runFieldEnv => '环境变量';

  @override
  String get runFieldCwd => '工作目录';

  @override
  String get runFieldShell => '在 Shell 中运行';

  @override
  String get runFieldScriptPath => '脚本路径';

  @override
  String get runFieldScriptText => '脚本内容';

  @override
  String get runFieldExecute => '执行方式';

  @override
  String get runFieldScriptOptions => '脚本选项';

  @override
  String get runFieldInterpreterPath => '解释器路径';

  @override
  String get runFieldInterpreterOptions => '解释器选项';

  @override
  String get runFieldExecuteInTerminal => '在终端中执行';

  @override
  String get runFieldAllowMultipleInstances => '允许运行多个实例';

  @override
  String get runFieldActivateToolWindow => '激活工具窗口';

  @override
  String get runFieldFocusToolWindow => '聚焦工具窗口';

  @override
  String get runExecuteScriptFile => '脚本文件';

  @override
  String get runExecuteScriptText => '脚本内容';

  @override
  String get runValidationEnvMustBeStringMap => '环境变量必须是字符串映射';

  @override
  String get runValidationCwdMustBeString => '工作目录必须是字符串';

  @override
  String get runValidationConfigurationMustBeMap => '配置必须是对象';

  @override
  String get runValidationExecuteRequired => '必须选择执行方式';

  @override
  String get runValidationExecuteInvalid => '执行方式必须是脚本文件或脚本内容';

  @override
  String get runValidationScriptPathRequired => '脚本路径不能为空';

  @override
  String get runValidationScriptTextRequired => '脚本内容不能为空';

  @override
  String get runValidationInterpreterPathMustBeString => '解释器路径必须是字符串';

  @override
  String get runValidationExecuteInTerminalMustBeBoolean => '在终端中执行必须是布尔值';

  @override
  String get runValidationAllowMultipleInstancesMustBeBoolean =>
      '允许运行多个实例必须是布尔值';

  @override
  String get runValidationActivateToolWindowMustBeBoolean => '激活工具窗口必须是布尔值';

  @override
  String get runValidationFocusToolWindowMustBeBoolean => '聚焦工具窗口必须是布尔值';

  @override
  String get shortcutsRunSelected => '运行所选配置';

  @override
  String get shortcutsRunStop => '停止运行';

  @override
  String get shortcutsRunRestart => '重新运行';

  @override
  String get shortcutsCategoryRun => '运行';

  @override
  String get shortcutsCommandPalette => '命令面板';

  @override
  String get commandPaletteSearchHint => '输入命令…';

  @override
  String get commandPaletteEmpty => '没有匹配的命令';

  @override
  String get shortcutsTerminalSplitRight => '向右拆分终端';

  @override
  String get shortcutsTerminalSplitDown => '向下拆分终端';

  @override
  String get shortcutsTerminalFocusNextPane => '聚焦下一个窗格';

  @override
  String get shortcutsTerminalFocusPrevPane => '聚焦上一个窗格';

  @override
  String get shortcutsTerminalFocusPaneLeft => '聚焦左侧窗格';

  @override
  String get shortcutsTerminalFocusPaneRight => '聚焦右侧窗格';

  @override
  String get shortcutsTerminalFocusPaneUp => '聚焦上方窗格';

  @override
  String get shortcutsTerminalFocusPaneDown => '聚焦下方窗格';

  @override
  String get shortcutsTerminalZoomPane => '切换窗格最大化';

  @override
  String get shortcutsTerminalToggleView => '切换终端与聊天视图';

  @override
  String get shortcutsTerminalEqualizePanes => '均分窗格';

  @override
  String get shortcutsTerminalClosePane => '关闭窗格';

  @override
  String get shortcutsTerminalLayoutSingle => '布局：单窗格';

  @override
  String get shortcutsTerminalLayoutColumns2 => '布局：两列';

  @override
  String get shortcutsTerminalLayoutColumns3 => '布局：三列';

  @override
  String get shortcutsTerminalLayoutGrid => '布局：网格';

  @override
  String get shortcutsTerminalLayoutMainStack => '布局：主窗格 + 堆叠';

  @override
  String get shortcutsTerminalCommandLog => '显示命令日志';

  @override
  String get shortcutsTerminalCommandHistory => '显示命令历史';

  @override
  String get terminalColorSchemeTitle => '终端配色方案';

  @override
  String get terminalColorSchemeDescription => '管理导入的主题，并在所选主题之上单独调整某些颜色。';

  @override
  String terminalColorSchemeByAuthor(String author) {
    return '作者：$author';
  }

  @override
  String get terminalColorPreviewTitle => '预览';

  @override
  String get terminalUseCustomColorsTitle => '使用自定义颜色';

  @override
  String get terminalUseCustomColorsDescription => '在所选配色之上覆盖单个调色板槽位。';

  @override
  String get terminalCustomColorsSectionTitle => '自定义颜色';

  @override
  String get terminalColorResetAll => '全部重置';

  @override
  String get terminalColorResetSlot => '恢复为配色方案颜色';

  @override
  String get terminalColorInvalidHex => '请输入 #RRGGBB 或 #AARRGGBB';

  @override
  String get terminalSlotBackground => '背景';

  @override
  String get terminalSlotForeground => '前景';

  @override
  String get terminalSlotCursor => '光标';

  @override
  String get terminalSlotSelection => '选区';

  @override
  String get terminalSlotSearchHit => '搜索匹配';

  @override
  String get terminalSlotSearchHitCurrent => '当前匹配';

  @override
  String get terminalSlotSearchHitFg => '匹配文字';

  @override
  String get terminalSlotAccent => '强调色';

  @override
  String terminalSlotAnsiLabel(String index) {
    return 'ANSI $index';
  }

  @override
  String get terminalThemeImportAction => '导入主题…';

  @override
  String get terminalThemeImportTitle => '导入终端配色';

  @override
  String get terminalThemeImportDescription =>
      '在下方粘贴 Alacritty TOML 或 Ghostty 配置，也可以直接选择文件。';

  @override
  String get terminalThemeImportNameLabel => '主题名称';

  @override
  String get terminalThemeImportSourceLabel => '配色文件内容';

  @override
  String get terminalThemeImportChooseFile => '选择文件…';

  @override
  String get terminalThemeImportConfirm => '导入';

  @override
  String get terminalThemeImportFileReadFailed => '无法读取该文件。';

  @override
  String get terminalThemeImportEmptySource => '请先粘贴配色内容。';

  @override
  String get terminalThemeImportErrorFormat =>
      '无法识别的格式 — 需要 Alacritty TOML（[colors.primary]）或 Ghostty 的 key = value 行。';

  @override
  String get terminalThemeImportErrorBackground => '文件中没有可用的背景色。';

  @override
  String get terminalThemeImportErrorForeground => '文件中没有可用的前景色。';

  @override
  String get terminalThemeImportErrorAnsi => '缺少常规 ANSI 颜色（0-7）。';

  @override
  String get terminalThemeImportSaveFailed => '无法保存导入的主题。';

  @override
  String terminalThemeImportSuccess(String name) {
    return '已导入“$name”。';
  }

  @override
  String terminalThemeImportDerived(String slots) {
    return '以下颜色由调色板推导得出：$slots';
  }

  @override
  String get terminalColorSchemeGroupImported => '已导入';

  @override
  String get terminalThemeDeleteTooltip => '删除导入的主题';

  @override
  String get terminalThemeDeleteConfirmTitle => '删除导入的主题？';

  @override
  String terminalThemeDeleteConfirmMessage(String name) {
    return '将移除“$name”。仍在使用它的终端会回退到自适应配色。';
  }

  @override
  String get terminalThemeDeleteFailed => '无法删除该主题。';

  @override
  String get pairingSettingsTitle => '设备配对';

  @override
  String get pairingPageSubtitle => '在局域网内与手机配对，镜像并控制此桌面的终端。';

  @override
  String get pairingHostDesktopOnly => '设备配对主机仅在桌面端可用。';

  @override
  String get pairingEnableTitle => '允许手机通过局域网配对';

  @override
  String get pairingEnableSubtitle => '同一网络下的手机扫码后可镜像并控制此桌面的终端会话。';

  @override
  String get pairingLocalAddressTitle => '此电脑的地址';

  @override
  String get pairingLocalAddressHint => '手机必须能通过 Wi-Fi 或 Tailscale 访问此地址。';

  @override
  String get pairingLocalAddressAll => '全部网卡';

  @override
  String pairingLocalAddressEntry(String ip, String name) {
    return '$ip（$name）';
  }

  @override
  String get pairingLocalAddressCustom => '添加自定义地址…';

  @override
  String get pairingLocalAddressCustomTitle => '自定义地址';

  @override
  String get pairingLocalAddressCustomHint => '手机能访问的 IP 或主机名';

  @override
  String get pairingLocalAddressInvalid => '请输入有效的 IP 地址或主机名。';

  @override
  String get pairingLocalAddressRefresh => '刷新地址列表';

  @override
  String get pairingScanToPair => '扫码配对';

  @override
  String get pairingNewCode => '刷新配对码';

  @override
  String get pairingGeneratingCode => '正在生成配对码…';

  @override
  String get pairingEnterAddressManually => '或手动输入以下任一地址：';

  @override
  String get pairingNoLanAddress => '未检测到局域网地址。';

  @override
  String get pairingPairedDevices => '已配对设备';

  @override
  String get pairingNoDevicesYet => '暂无已配对设备。';

  @override
  String get pairingRevoke => '撤销';

  @override
  String get pairingDesktops => '台式机';

  @override
  String get pairingScan => '扫码';

  @override
  String get pairingRemove => '移除';

  @override
  String get pairingNoPairedDesktops => '暂无已配对的桌面。';

  @override
  String get pairingEmptyHint => '在桌面端打开 KiteTerm，启用设备配对，然后扫描显示的二维码。';

  @override
  String get pairingScanQrCode => '扫描二维码';

  @override
  String get pairingWaitingForConnection => '等待连接…';

  @override
  String get pairingEnterManually => '手动输入';

  @override
  String get pairingPointAtQr => '对准桌面端 KiteTerm 显示的二维码。';

  @override
  String get pairingEnterPairingCode => '输入配对码';

  @override
  String get pairingCodeHint => 'teampilot://pair?code=… 或原始配对码';

  @override
  String get pairingInvalidCode => '不是有效的配对码或链接。';

  @override
  String get pairingPair => '配对';

  @override
  String get pairingConfirmTitle => '与桌面配对';

  @override
  String get pairingRetry => '重试';

  @override
  String get pairingConnect => '连接';

  @override
  String get pairingConnecting => '连接中…';

  @override
  String get pairingConnectionLost => '连接已断开，正在重连…';

  @override
  String get mobileReconnecting => '正在重连…';

  @override
  String get mobileRetryNow => '立即重试';

  @override
  String mobileLivePanes(int count) {
    return '$count 个在线窗格';
  }

  @override
  String get mobilePaneActions => '窗格操作';

  @override
  String get mobileSwitchPane => '切换窗格';

  @override
  String get mobileResumePane => '继续上次的窗格';

  @override
  String get mobileTerminalEnter => '回车';

  @override
  String get mobilePinned => '已置顶';

  @override
  String get mobilePinWorkspace => '在本机置顶';

  @override
  String get mobileUnpinWorkspace => '取消本机置顶';

  @override
  String get mobilePinFailed => '无法保存置顶工作区。';

  @override
  String get mobileOfflineReadOnly => '连接中断，当前只读';

  @override
  String get pairingReconnected => '已重新连接到桌面。';

  @override
  String get pairingFailed => '配对失败。';

  @override
  String get pairingReadyHint => '准备配对。请确保此手机与桌面处于同一网络，然后点击“连接”。';

  @override
  String get pairingDesktopFallback => '桌面';

  @override
  String get mobileTabActivity => '动态';

  @override
  String get moreActions => '更多';

  @override
  String get pairingDisconnect => '断开连接';

  @override
  String get pairingPairDesktop => '配对桌面';

  @override
  String get pairingSearchWorkspaces => '搜索工作区';

  @override
  String get pairingOnlyOnline => '只看在线';

  @override
  String get pairingNoMatchingWorkspaces => '没有匹配的工作区。';

  @override
  String get pairingRefresh => '刷新';

  @override
  String get pairingNoWorkspaces => '此桌面上没有工作区。';

  @override
  String get pairingNoTerminalSelected => '没有打开终端';

  @override
  String get pairingSelectTerminalHint => '在左侧列表里选择一个终端，在这里镜像。';

  @override
  String get pairingWorkspaces => '工作区';

  @override
  String get pairingLiveBadge => '在线';

  @override
  String get pairingOfflineBadge => '离线';

  @override
  String get pairingActivating => '激活中…';

  @override
  String get pairingActivateFailed => '无法激活该会话。';

  @override
  String get pairingFallbackOpenedTerminal => '聊天会话不可用，已改为打开工作区终端。';

  @override
  String get pairingFromAlbum => '从相册选择';

  @override
  String get pairingNoQrInImage => '该图片中未找到配对二维码。';

  @override
  String get pairingManualCodeLabel => '或将此配对码复制到手机上：';

  @override
  String get pairingCopyCode => '复制配对码';

  @override
  String get pairingMirrorCopySelection => '复制';

  @override
  String get pairingCodeCopied => '配对码已复制。';

  @override
  String get pairingCodeTtlHint =>
      '配对码约 15 分钟内有效。若配对报 invalid token，请点“刷新配对码”后重新配对。';

  @override
  String pairingLastConnected(String time) {
    return '上次连接 $time';
  }

  @override
  String get pairingLanLabel => '局域网';

  @override
  String get pairingStepProgressTitle => '连接进度';

  @override
  String get pairingStageConnect => '连上桌面';

  @override
  String get pairingStageConnectNote => '拨号其局域网地址';

  @override
  String get pairingStageSecureChannel => '建立安全通道';

  @override
  String get pairingStageSecureChannelNote => '交换密钥并校验主机公钥';

  @override
  String get pairingStageAuthenticate => '校验配对码';

  @override
  String get pairingStageAuthenticateNote => '注册本设备';

  @override
  String get pairingStageLoadWorkspaces => '同步工作区';

  @override
  String get pairingStageLoadWorkspacesNote => '拉取会话与在线终端';

  @override
  String get pairingConnectionLogTitle => '连接日志';

  @override
  String pairingLogLineCount(int count) {
    return '$count 行';
  }

  @override
  String get pairingConnectedBadge => '已连接';

  @override
  String pairingRemovedUndo(String name) {
    return '已移除 $name';
  }

  @override
  String get pairingUndo => '撤销';

  @override
  String get pairingOpenTerminalHere => '在此打开终端';

  @override
  String get pairingNewTerminalHere => '新建终端';

  @override
  String get mobileWorkbench => '工作台';

  @override
  String get mobileSessions => '窗格';

  @override
  String get mobileAgents => '智能体';

  @override
  String get mobileFiles => '文件';

  @override
  String get mobileGit => 'Git';

  @override
  String get mobileHistory => '历史';

  @override
  String get mobileNewChat => '新建聊天';

  @override
  String get mobileLaunchHint => '在电脑上用所选 CLI 新建窗格，保留桌面默认设置。';

  @override
  String get mobileRename => '重命名窗格';

  @override
  String get mobileToChat => '查看聊天';

  @override
  String get mobileToTerminal => '查看终端';

  @override
  String get mobileReload => '刷新';

  @override
  String get mobileWorkbenchFailed => '桌面操作不可用，请刷新窗格或更新电脑上的 KiteTerm。';

  @override
  String get mobileFileFailed =>
      '无法打开此项。仅可预览当前目录内有权限访问、大小不超过 128 KiB 的 UTF-8 文本文件。';

  @override
  String get mobileLimited => '列表仅显示部分项目，请在桌面缩小范围后查看。';

  @override
  String get mobileNoFiles => '暂无可显示的文件';

  @override
  String get mobileFindFile => '筛选当前目录';

  @override
  String get mobileEditFile => '编辑文件';

  @override
  String get mobileDiscardEdit => '放弃尚未保存的修改？';

  @override
  String get mobileSaveError => '保存失败，电脑上的文件可能已变化。请先复制修改内容，再重新打开文件。';

  @override
  String get mobileParent => '上一级目录';

  @override
  String mobileTasksSent(Object sent, Object total) {
    return '已启动 $sent / $total 个任务';
  }

  @override
  String mobileGitConfirm(Object action) {
    return '在电脑上对这个文件执行「$action」？';
  }

  @override
  String get mobileHistorySearch => '搜索当前目录的近期消息';

  @override
  String get mobileTaskHistory => '最近执行记录';

  @override
  String get mobileJobRemove => '从电脑移除这个定时任务？';

  @override
  String get mobileRefreshNeeded => '当前窗格已失效。';

  @override
  String get pairingCreate => '创建';

  @override
  String get pairingNewWorkspace => '新建工作区';

  @override
  String get pairingNewGroup => '新建分组';

  @override
  String get pairingNewGroupNameHint => '例如：客户项目';

  @override
  String get pairingNewGroupNameLabel => '分组名称';

  @override
  String get pairingNewGroupHelp => '创建在已配对的桌面端，桌面端会立刻出现。';

  @override
  String get pairingNewGroupDuplicate => '已存在同名分组，换一个名字。';

  @override
  String get pairingCreating => '创建中…';

  @override
  String get pairingGroupCreateFailed => '无法创建分组。';

  @override
  String get pairingWorkspaceCreateFailed => '无法创建工作区。';

  @override
  String pairingDeleteWorkspaceMessage(Object name) {
    return '将删除“$name”的所有会话与终端，桌面端同步移除。此操作不可撤销。';
  }

  @override
  String get pairingCloseTerminal => '关闭终端';

  @override
  String pairingCloseTerminalMessage(Object name) {
    return '关闭“$name”？其中运行的进程将终止。';
  }

  @override
  String get pairingDeleteFailed => '删除失败';

  @override
  String get pairingDeleting => '删除中…';

  @override
  String get pairingNewWorkspaceFolderLabel => '文件夹';

  @override
  String get pairingNewWorkspaceNameLabel => '名称';

  @override
  String get pairingNewWorkspaceNameHint => '默认使用文件夹名';

  @override
  String pairingNewWorkspaceNameHintFolder(String name) {
    return '默认使用文件夹名（$name）';
  }

  @override
  String get pairingNewWorkspaceSubtitle => '工作区指向主机上的一个目录，会话都在该目录里启动。';

  @override
  String get pairingNewWorkspaceFolderHelp => '选主机上的目录，不是手机本地目录。';

  @override
  String get pairingNewWorkspaceFolderPicked => '会话都在该目录里启动。';

  @override
  String get pairingNoFolderSelected => '未选择目录';

  @override
  String get pairingFieldRequired => '必填';

  @override
  String get pairingFieldOptional => '可选';

  @override
  String get pairingNewWorkspaceGroupLabel => '分组';

  @override
  String get pairingBrowseFolder => '浏览';

  @override
  String get pairingSelectFolderFirst => '请先选择一个文件夹。';

  @override
  String get pairingSelectThisFolder => '选择此文件夹';

  @override
  String get pairingParentDirectory => '上级目录';

  @override
  String get pairingBrowseTitle => '选择文件夹';

  @override
  String get pairingBrowseEmpty => '此处没有子文件夹。';

  @override
  String get pairingBrowseFailed => '无法列出该文件夹。';

  @override
  String get pairingBrowseThisComputer => '此电脑';

  @override
  String get pairingBrowseCurrentDrive => '当前';

  @override
  String pairingBrowseTitleOn(String target) {
    return '在 $target 上选择文件夹';
  }

  @override
  String get pairingChangesFailed => '无法从桌面端读取更改。';

  @override
  String pairingChangesBranch(String branch) {
    return '位于 $branch';
  }

  @override
  String get pairingDiffEmpty => '该文件没有差异。';

  @override
  String get pairingDiffFailed => '无法加载差异。';

  @override
  String get pairingNewWorkspaceTargetLabel => '机器';

  @override
  String get mobileToolbarHideKeyboard => '收起键盘';

  @override
  String get mobileToolbarCustomize => '自定义按键';

  @override
  String mobileToolbarVisibleGroups(int count) {
    return '显示组数：$count';
  }

  @override
  String get mobileToolbarMostUsed => '高频按键';

  @override
  String get mobileToolbarReorderHint => '拖动排序，靠前的组显示在工具栏左侧。';

  @override
  String get mobileToolbarReset => '恢复默认';

  @override
  String get mobileToolbarGroupArrows => '方向键';

  @override
  String get mobileToolbarGroupClipboard => '剪贴板';

  @override
  String get mobileToolbarGroupTerminalCtrl => '终端控制';

  @override
  String get mobileToolbarGroupSignals => '信号';

  @override
  String get mobileToolbarGroupSymbols1 => '符号 1';

  @override
  String get mobileToolbarGroupNavigation => '导航';

  @override
  String get mobileToolbarGroupEditing => '编辑';

  @override
  String get mobileToolbarGroupSearch => '搜索';

  @override
  String get mobileToolbarGroupPunctuation => '标点';

  @override
  String get mobileToolbarGroupSymbols2 => '符号 2';

  @override
  String get mobileToolbarGroupBrackets1 => '括号 1';

  @override
  String get mobileToolbarGroupBrackets2 => '括号 2';

  @override
  String get mobileToolbarGroupFkeys1 => 'F1–F4';

  @override
  String get mobileToolbarGroupFkeys2 => 'F5–F8';

  @override
  String get mobileToolbarGroupFkeys3 => 'F9–F12';

  @override
  String get mobileToolbarGroupAdvanced => '高级控制';

  @override
  String get mobileComposerHint => '输入命令';

  @override
  String get mobileComposerOpen => '文本输入';

  @override
  String get mobileComposerClose => '关闭输入面板';

  @override
  String get mobileComposerSend => '发送';

  @override
  String get mobileComposerSubmitOn => '发送时回车';

  @override
  String get mobileComposerSubmitOff => '发送不回车';

  @override
  String get mobileComposerAttach => '附加图片或视频';

  @override
  String get mobileComposerCancelUpload => '取消上传';

  @override
  String mediaUploadProgress(int percent, int sent, int total) {
    return '$percent% · $sent/$total MB';
  }

  @override
  String get mediaUploadFailed => '上传失败';

  @override
  String mediaUploadImageTooLarge(int mb) {
    return '图片超过 $mb MB';
  }

  @override
  String mediaUploadVideoTooLarge(int mb) {
    return '视频超过 $mb MB';
  }

  @override
  String get mediaUploadUnsupportedType => '不支持该文件类型';

  @override
  String get voiceInputStart => '开始语音输入';

  @override
  String get voiceInputStop => '停止语音输入';

  @override
  String get voiceInputBadgeSystem => '系统';

  @override
  String get voiceInputBadgeVolcengine => '豆包';

  @override
  String get voiceInputBadgeAliyun => '阿里';

  @override
  String get voiceInputPermissionDenied => '麦克风权限被拒绝，请在系统设置中开启';

  @override
  String get voiceInputFailed => '语音输入失败';

  @override
  String get voiceInputSettings => '语音输入';

  @override
  String get voiceInputProvider => '识别服务';

  @override
  String get voiceInputProviderSystem => '系统';

  @override
  String get voiceInputProviderVolcengine => '豆包（火山引擎）';

  @override
  String get voiceInputProviderAliyun => '阿里云智能语音';

  @override
  String get voiceInputLanguage => '识别语言';

  @override
  String get voiceInputLanguageDefault => '跟随系统';

  @override
  String get voiceInputCredentials => '凭据';

  @override
  String get voiceInputVolcAppId => 'App ID';

  @override
  String get voiceInputVolcAccessToken => 'Access Token';

  @override
  String get voiceInputAliyunAccessKeyId => 'AccessKey ID';

  @override
  String get voiceInputAliyunAccessKeySecret => 'AccessKey Secret';

  @override
  String get voiceInputAliyunAppKey => 'App Key';

  @override
  String get voiceInputTestConnection => '测试连接';

  @override
  String voiceInputTestPassed(int ms) {
    return '连接成功，耗时 $ms 毫秒';
  }

  @override
  String get voiceInputTestFailed => '连接失败';

  @override
  String get voiceInputCloudPrivacyNote => '音频将直接发送给云服务商，不经过端到端加密的配对通道。';

  @override
  String get chatPaneAgentStarting => '智能体已启动，等它写下第一句话…';

  @override
  String get mobileChatAdd => '添加到消息';

  @override
  String get mobileTransferUpload => '上传文件';

  @override
  String get mobileTransferDownload => '下载到本机';

  @override
  String get mobileTransferPick => '选择要上传的文件';

  @override
  String get mobileTransferHint => '单个文件最大 16 GiB。暂停或断线后保留进度 30 分钟，恢复连接后继续传输。';

  @override
  String get mobileTransferSaving => '正在保存到本机…';

  @override
  String get mobileTransferOffline => '连接中断，已保留进度，恢复连接后继续';

  @override
  String get mobileTransferPaused => '已暂停';

  @override
  String get mobileTransferPausing => '正在暂停…';

  @override
  String mobileTransferRunning(String action) {
    return '正在$action';
  }

  @override
  String get mobileTransferUploadAction => '上传';

  @override
  String get mobileTransferDownloadAction => '下载';

  @override
  String get mobileTransferPause => '暂停传输';

  @override
  String get mobileTransferResume => '继续传输';

  @override
  String get mobileTransferCancel => '取消传输';

  @override
  String get mobileTransferDismiss => '关闭';

  @override
  String mobileTransferComplete(String name, String size) {
    return '已传输 $name，共 $size';
  }

  @override
  String mobileTransferSaved(String path) {
    return '保存位置：$path';
  }

  @override
  String get mobileTransferFailed => '传输失败，请重试。';

  @override
  String get mobileAgentSettings => '代理与模型';

  @override
  String get mobileAgentLabel => '代理';

  @override
  String get mobileAgentEffort => '推理强度';

  @override
  String mobileEffortName(String level) {
    String _temp0 = intl.Intl.selectLogic(level, {
      'off': '关闭',
      'minimal': '最低',
      'low': '低',
      'medium': '中',
      'high': '高',
      'xhigh': '极高',
      'max': '最高',
      'other': '$level',
    });
    return '$_temp0';
  }

  @override
  String get mobileAgentDone => '完成';

  @override
  String get mobileAgentSession => '切换到已打开的会话';

  @override
  String get mobileAgentNew => '在当前目录新开代理会话';

  @override
  String get mobileAgentSwitchHint => '每个会话保留自己的历史和草稿。切换后，原来的任务会继续运行。';

  @override
  String get mobileAgentBusy => '本轮结束后可以更换模型和推理强度。';

  @override
  String get mobileAgentPending => '正在等待代理确认…';

  @override
  String get mobileAgentUnconfirmed => '代理尚未确认更改，请核对当前设置。';

  @override
  String get mobileAgentDefault => '默认';

  @override
  String get mobileAgentCommandSource => '代理命令';

  @override
  String get mobileAgentAdapterSource => '内置适配器';

  @override
  String get mobileAgentLocalSource => '应用操作';

  @override
  String get mobileChatPhoto => '照片';

  @override
  String get mobileChatWorkspaceFiles => '工作区文件';

  @override
  String get mobileChatSkills => '技能';

  @override
  String get mobileChatCommands => '命令';

  @override
  String get mobileChatJump => '回到最新消息';

  @override
  String get mobileChatWorking => '处理中…';

  @override
  String mobileChatElapsed(int seconds) {
    return '已工作 $seconds 秒';
  }

  @override
  String mobileChatMinutesSeconds(int minutes, int seconds) {
    return '$minutes 分 $seconds 秒';
  }

  @override
  String mobileToolRunCommands(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已运行 $count 条命令',
      one: '已运行 1 条命令',
    );
    return '$_temp0';
  }

  @override
  String mobileToolRunTools(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已运行 $count 个工具',
      one: '已运行 1 个工具',
    );
    return '$_temp0';
  }

  @override
  String mobileToolRunRunning(Object tool) {
    return '正在调用 $tool';
  }

  @override
  String get mobileToolRunRunningGeneric => '正在调用工具';

  @override
  String mobileToolRunFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '失败 $count 个',
      one: '失败 1 个',
    );
    return '$_temp0';
  }

  @override
  String mobileSubagentRanCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '已运行 $count 个子智能体',
      one: '已运行 1 个子智能体',
    );
    return '$_temp0';
  }

  @override
  String get mobileSubagentWorking => '子智能体正在运行';

  @override
  String mobileSubagentsLive(int count) {
    return '$count 个子智能体';
  }

  @override
  String get mobileToolInterrupted => '已中断';

  @override
  String mobileToolRunInterrupted(int count) {
    return '已中断 $count 个';
  }

  @override
  String get mobileChatSessions => '切换会话';

  @override
  String get mobileChatModel => '选择模型';

  @override
  String get mobileChatEffort => '选择推理强度';

  @override
  String get mobileChatDraft => '随心输入';

  @override
  String get mobileChatFileLimit => '最多 8 个文件，合计 2 MiB';

  @override
  String get mobileChatAgentCommand => '插入智能体命令';

  @override
  String get chatPaneComposerHint => '给智能体发消息…';

  @override
  String get chatPaneComposerNeedsAgent => '先在终端里启动 agent，再回来发消息。';

  @override
  String get chatPanePromptUndelivered =>
      '消息没有送到：这个终端里没有正在运行的 agent（或者聊天视图盯的是另一个窗口的会话）。文本已还回输入框。';

  @override
  String get chatPanePromptUndeliveredAgent =>
      '消息没有送到：agent 没把它记成一条会话。切到「查看终端」看看它是不是在等确认或报错。文本已还回输入框。';

  @override
  String get chatPaneForeignSession => '这个会话不是本窗格启动的，消息可能到不了它。';

  @override
  String get chatAttach => '添加图片或文本文件（最多 8 个，合计 2 MiB）';

  @override
  String get chatAttachDesktop => '选择文件、拖入聊天窗格或粘贴截图（最多 8 个，合计 2 MiB）';

  @override
  String get chatFileError =>
      '未添加本次选择的文件。每条消息最多 8 个附件，合计不超过 2 MiB。单个 UTF-8 文本限 128 KiB，图片需智能体支持。';

  @override
  String get chatCopyCode => '复制代码';

  @override
  String get agentBoard => '智能体看板';

  @override
  String get agentBoardEmpty => '请先在当前工作区打开原生聊天。';

  @override
  String get agentWaiting => '等待确认或输入';

  @override
  String get agentRunning => '运行中';

  @override
  String get agentReady => '就绪';

  @override
  String get agentTask => '分派给所选智能体的任务';

  @override
  String get agentRunSelected => '在所选会话中运行';

  @override
  String get agentLibrary => '会话库';

  @override
  String get agentAccount => '账号配置';

  @override
  String get agentProfileInvalid => '请输入 1 至 40 个英文字母、数字、下划线或短横线，并确认本机目录可写。';

  @override
  String get agentProfileHint => '本机配置名称，留空使用默认账号';

  @override
  String get agentSchedule => '在这些窗格打开期间重复运行';

  @override
  String get agentMinutes => '间隔分钟数';

  @override
  String get agentPause => '暂停';

  @override
  String get agentResume => '继续';

  @override
  String get agentRemove => '移除';

  @override
  String get agentSkipped => '已跳过';

  @override
  String get agentFailed => '执行失败';

  @override
  String get agentProfileDefault => '默认配置';

  @override
  String get agentProfileUsage => '打开的会话已报告的 Token 用量';

  @override
  String get agentUseProfile => '新窗格使用此配置';

  @override
  String get agentSearchHistory => '搜索近期消息正文';

  @override
  String get chatHistoryCurrent => '当前目录';

  @override
  String get chatHistoryAll => '所有工作区';

  @override
  String get chatHistoryHint => '搜索工作区、目录、CLI、标题或会话 ID';

  @override
  String chatHistoryScope(Object profile, Object target) {
    return '在 $target 使用「$profile」配置搜索。选中后在这里新开窗格，使用会话原目录。';
  }

  @override
  String get chatHistoryStop => '停止搜索';

  @override
  String get chatSshDisconnected => 'SSH 智能体已断开。中断的消息不会自动重发。';

  @override
  String get chatReconnect => '重新连接';

  @override
  String get chatEditText => '编辑为新消息（Ctrl/⌘ + ↑ 编辑上一条）';

  @override
  String get chatResendText => '重新发送文字，不含附件';

  @override
  String get chatQuoteText => '引用到新消息';

  @override
  String get chatScheduleRestore => '重启后恢复定时任务';

  @override
  String get chatScheduleHint => '任务内容将保存到本机。重启后在原目录使用原配置新建聊天，主动关闭窗格会移除任务。';

  @override
  String get chatScheduleError => '定时任务保存或恢复失败，请检查本地存储和智能体配置。';

  @override
  String get chatOffline => '离线索引';

  @override
  String get chatOfflineSearch => '搜索已索引的消息';

  @override
  String get chatIndexRefresh => '重建索引';

  @override
  String get chatIndexRemove => '清除索引';

  @override
  String get chatIndexHint => '重建会将所选目录、运行目标和配置下的可见消息以明文保存在本机。结果以最后一次重建为准。';

  @override
  String get chatIndexFailed => '无法更新或读取本地聊天索引。';

  @override
  String get chatIndexStop => '停止索引';

  @override
  String chatIndexCount(Object count) {
    return '已索引 $count 个会话';
  }

  @override
  String get agentSearchPartial => '部分会话无法读取或仅搜索了最近的消息。';

  @override
  String get agentDone => '已完成';

  @override
  String get agentContentError => '无法加载或保存内容，请检查网络、文件类型和存储权限。';

  @override
  String get agentBrowse => '浏览 GitHub 的 anthropics/skills';

  @override
  String get agentReviewSkill =>
      '请先审阅完整指令。只保存当前 Markdown，不会安装脚本或关联资源。同名技能会被替换。';

  @override
  String get agentSkills => '技能目录';

  @override
  String get agentImport => '导入 Markdown 技能';

  @override
  String get agentInstall => '添加到我的技能';

  @override
  String get agentInsert => '插入任务';

  @override
  String get agentArtifact => '预览与分享回复';

  @override
  String get agentExport => '保存 Markdown';

  @override
  String get agentCopy => '复制以分享';

  @override
  String get chatLaunchAgent => '启动智能体';

  @override
  String get chatNative => '原生聊天';

  @override
  String get chatDepth => '推理深度';

  @override
  String get chatUsage => 'Token 用量';

  @override
  String get chatPaneSend => '发送';

  @override
  String get chatPaneThoughts => '思考';

  @override
  String get chatPaneCompacted => '上下文已压缩';

  @override
  String get chatPaneEmpty => '还没有内容，发一条消息开始。';

  @override
  String get chatPaneUnavailableNoDirectory => '请先在文件夹里打开一个终端。';

  @override
  String get chatPaneUnavailableNoSession => '这个文件夹还没有智能体会话记录，请先在终端里启动一个。';

  @override
  String get chatPaneUnavailableUnsupported => '这个智能体的会话存储格式还无法生成聊天视图，请使用终端。';

  @override
  String get chatPaneUnavailableRead => '读取会话记录失败。';

  @override
  String get chatPaneStop => '停止生成';

  @override
  String get chatPaneModel => '模型';

  @override
  String get chatPaneCommands => '斜杠命令';

  @override
  String get chatPaneSearch => '搜索';

  @override
  String get chatPaneNoResults => '没有匹配项';

  @override
  String get chatPaneAllow => '确认';

  @override
  String get chatPaneReject => '拒绝';

  @override
  String get chatPaneCancel => '取消';

  @override
  String get chatPaneStartingRpc => '正在连接智能体…';

  @override
  String get chatPaneRpcFailed => '无法连接智能体。请确认本机或 WSL 中已安装对应的 CLI，然后重新打开窗格。';

  @override
  String get chatPaneApproveCommand => '允许执行这一次命令吗？';

  @override
  String get chatPaneApproveChanges => '允许这一次文件修改吗？';

  @override
  String get chatPaneSendFailed => '请求发送失败，请检查连接后重试。';

  @override
  String get chatModeToChat => '查看对话';

  @override
  String get chatModeToTerminal => '查看终端';

  @override
  String get chatWorkflowProgress => '执行进度';

  @override
  String get chatWorkflowTool => '工具';

  @override
  String chatWorkflowStoppedCount(int count) {
    return '$count 个已停止';
  }

  @override
  String get chatWorkflowSubagents => '子代理';

  @override
  String get chatWorkflowSubagent => '子代理';

  @override
  String chatWorkflowRunningCount(int count) {
    return '$count 个运行中';
  }

  @override
  String chatWorkflowCompletedCount(int count) {
    return '$count 个已完成';
  }

  @override
  String chatWorkflowFailedCount(int count) {
    return '$count 个失败';
  }

  @override
  String get chatWorkflowStarting => '启动中';

  @override
  String get chatWorkflowRunning => '执行中';

  @override
  String get chatWorkflowCompleted => '已完成';

  @override
  String get chatWorkflowFailed => '失败';

  @override
  String get chatWorkflowStopped => '已停止';

  @override
  String chatWorkflowLastTool(String tool) {
    return '最近：$tool';
  }

  @override
  String chatWorkflowToolUses(int count) {
    return '$count 次工具调用';
  }

  @override
  String chatWorkflowTokens(int count) {
    return '$count tokens';
  }

  @override
  String chatWorkflowSeconds(int count) {
    return '$count 秒';
  }

  @override
  String get chatWorkflowNoDetail => '暂无详情';

  @override
  String get chatImageThumbnailOpen => '查看图片';

  @override
  String get chatImageGalleryMore => '更多图片';

  @override
  String get chatImageViewerClose => '关闭';

  @override
  String get chatImageViewerLoading => '正在加载图片…';

  @override
  String get chatImageViewerFailed => '无法显示这张图片。';

  @override
  String get chatImageViewerRetry => '重试';

  @override
  String get chatImageViewerZoomHint => '滚轮或捏合缩放，拖动平移';

  @override
  String get chatTurnChangesChecking => '正在检查变更…';

  @override
  String get chatTurnChangesEmpty => '没有文件变更';

  @override
  String get chatTurnChangesFailed => '无法检查变更';

  @override
  String get chatTurnChangesHide => '收起';

  @override
  String chatTurnChangesMore(int count) {
    return '还有 $count 个';
  }

  @override
  String get chatTurnChangesOpen => '源代码管理';

  @override
  String get chatTurnChangesPartial => '部分暂存';

  @override
  String get chatTurnChangesRefresh => '刷新';

  @override
  String get chatTurnChangesRetry => '重试';

  @override
  String get chatTurnChangesShow => '展开';

  @override
  String get chatTurnChangesSlow => '仍在检查…';

  @override
  String get chatTurnChangesStaged => '已暂存';

  @override
  String chatTurnChangesStagedCount(int count) {
    return '已暂存 $count';
  }

  @override
  String get chatTurnChangesSubmodule => '子模块';

  @override
  String chatTurnChangesSubmoduleCount(int count) {
    return '$count 个子模块';
  }

  @override
  String chatTurnChangesTurnCount(int count) {
    return '本轮改动 $count 个文件';
  }

  @override
  String get chatTurnChangesUnstaged => '未暂存';

  @override
  String chatTurnChangesUnstagedCount(int count) {
    return '未暂存 $count';
  }

  @override
  String get chatTurnChangesUntracked => '未跟踪';

  @override
  String chatTurnChangesUntrackedCount(int count) {
    return '未跟踪 $count';
  }

  @override
  String chatTurnChangesWorktreeCount(int count) {
    return '工作树改动 $count 个文件';
  }

  @override
  String get chatTurnChangesWorktreeHint => '这里只比较了工作树，其他任务也可能改了这些文件。';

  @override
  String get chatPendingTitle => '待处理请求';

  @override
  String get chatWorktreeChanges => '查看工作树变更';

  @override
  String get chatPiSteer => '立即引导';

  @override
  String get chatPiSteerHint => '把草稿插入当前回合立即处理';

  @override
  String get chatPiFollowUp => '下一轮跟进';

  @override
  String get chatPiFollowUpHint => '把草稿排队，当前回合结束后发送';

  @override
  String get chatPiPendingSteers => '条待引导';

  @override
  String get chatPiPendingFollowUps => '条待跟进';

  @override
  String get chatPiPhaseStarting => 'Pi 已接收消息，等待开始运行…';

  @override
  String get chatPiPhaseUnconfirmed => 'Pi 已接收消息，但未检测到运行。请先核对会话，再决定是否重发。';

  @override
  String chatPiNumberedOption(String key, String option) {
    return '$key · $option';
  }

  @override
  String get chatPiPhaseRetry => '重试中';

  @override
  String get chatPiPhaseCompacting => '正在压缩上下文';

  @override
  String get agentActivityInbox => '活动';

  @override
  String get inboxAll => '全部';

  @override
  String get inboxWorkspaces => '工作区';

  @override
  String get inboxSessions => '会话';

  @override
  String get inboxNoSessions => '暂无在线会话';

  @override
  String get inboxNotifications => '通知';

  @override
  String get inboxNeedsYou => '待处理';

  @override
  String get inboxUnread => '未读';

  @override
  String get inboxRunning => '运行中';

  @override
  String get inboxInterrupted => '已中断';

  @override
  String get inboxSearch => '搜索会话或工作区';

  @override
  String get inboxClearRead => '清除已读';

  @override
  String get inboxMarkUnread => '标为未读';

  @override
  String get inboxMarkRead => '标为已读';

  @override
  String get inboxNoMatches => '没有匹配的会话';

  @override
  String get inboxEmpty => '最近没有会话动态';

  @override
  String get inboxExpand => '展开会话';

  @override
  String get inboxCollapse => '收起会话';

  @override
  String get agentActivityRunning => '运行中';

  @override
  String get agentActivityCompleted => '已完成';

  @override
  String get agentActivityFailed => '失败';

  @override
  String get agentActivityCancelled => '已取消';

  @override
  String get agentActivityUnconfirmed => '未确认';

  @override
  String agentActivityMore(int count) {
    return '还有 $count 项';
  }

  @override
  String get chatImageAnnotate => '标注';

  @override
  String get chatAnnotationTitle => '标注截图';

  @override
  String get chatAnnotationClose => '关闭';

  @override
  String get chatAnnotationUndo => '撤销';

  @override
  String get chatAnnotationConfirm => '添加到消息';

  @override
  String get chatAnnotationDrawHint => '在图片上拖动即可画框';

  @override
  String chatAnnotationNoteLabel(int number) {
    return '框 $number';
  }

  @override
  String get chatAnnotationNoteHint => '这个框的备注';

  @override
  String get chatAnnotationDelete => '删除框';

  @override
  String get chatAnnotationFailed => '无法生成标注图片。';

  @override
  String get chatAnnotationFull => '无法把图片添加到草稿。';

  @override
  String get chatAnnotationLimit => '这张图片上的标注框太多了。';

  @override
  String get chatComposerAssistTemplatesToggle => '提示词模板';

  @override
  String get chatComposerAssistTemplateNew => '新建模板';

  @override
  String get chatComposerAssistClose => '关闭';

  @override
  String get chatComposerAssistTemplatesEmpty => '还没有提示词模板';

  @override
  String get chatComposerAssistTemplateInsert => '填入草稿';

  @override
  String get chatComposerAssistTemplateDelete => '删除模板';

  @override
  String get chatComposerAssistTemplateScopeWorkspace => '工作区';

  @override
  String get chatComposerAssistTemplateScopeGlobal => '全局';

  @override
  String get chatComposerAssistTemplateIncomplete => '标题和内容不能为空';

  @override
  String get chatComposerAssistTemplateTitle => '模板标题';

  @override
  String get chatComposerAssistTemplateBody => '模板内容';

  @override
  String get chatComposerAssistTemplateCancel => '取消';

  @override
  String get chatComposerAssistTemplateSave => '保存';

  @override
  String get chatPiFork => '从当前会话创建分支';

  @override
  String get chatPiQueueDraft => '加入可编辑待发队列';

  @override
  String get chatPiStopCurrent => '只停当前回合，保留 Pi 队列';

  @override
  String get chatPiStopRecover => '停止并将 Pi 队列取回为暂停的待发草稿';

  @override
  String get agentGraphTitle => '任务依赖';

  @override
  String get agentGraphTaskTitle => '任务标题';

  @override
  String get agentGraphTaskPrompt => '任务提示词';

  @override
  String get agentGraphDependsOn => '依赖任务';

  @override
  String get agentGraphWorker => '执行窗格';

  @override
  String get agentGraphAdd => '添加任务';

  @override
  String get agentGraphConcurrency => '最大并发任务';

  @override
  String get agentGraphStart => '运行任务图';

  @override
  String get agentGraphPause => '暂停调度';

  @override
  String get agentGraphRelease => '释放监听';

  @override
  String get agentGraphBlocked => '等待依赖';

  @override
  String get agentGraphReady => '就绪';

  @override
  String get agentGraphRunning => '运行中';

  @override
  String get agentGraphCompleted => '已完成';

  @override
  String get agentGraphFailed => '失败';

  @override
  String get agentGraphCancelled => '已取消';

  @override
  String get agentGraphUnconfirmed => '未确认';

  @override
  String get agentGraphRetry => '重试';

  @override
  String get agentGraphCancel => '取消';

  @override
  String get agentGraphRemove => '移除';

  @override
  String get agentGraphEmpty => '还没有任务';

  @override
  String get agentGraphInvalid => '请检查标题、提示词和依赖';

  @override
  String agentGraphAttempt(int number) {
    return '第 $number 次';
  }

  @override
  String get agentPrecheckSkip => '没有新输入时跳过';

  @override
  String get agentPrecheckPause => '失败后暂停';

  @override
  String get mobileGraphTab => '任务图';

  @override
  String get mobileGraphUnsupported => '当前桌面版本不支持任务图，请在桌面端更新 KiteTerm。';

  @override
  String mobileGraphSummary(int running, int total) {
    return '运行中 $running · 共 $total 个任务';
  }

  @override
  String get mobileGraphPaused => '调度已暂停';

  @override
  String get mobileGraphActive => '调度中';

  @override
  String get mobileGraphCreate => '新建任务';

  @override
  String get mobileGraphTasks => '任务';

  @override
  String get agentFailedNotificationTitle => 'Agent 执行失败';

  @override
  String get agentFailedNotificationBody => '该回合执行失败，打开会话查看详情。';

  @override
  String get chatOutboxTitle => '待发消息';

  @override
  String get chatOutboxPaused => '已暂停';

  @override
  String get chatOutboxPause => '暂停';

  @override
  String get chatOutboxResume => '继续';

  @override
  String get chatOutboxSendAll => '合并发送';

  @override
  String chatOutboxItemLabel(int index) {
    return '待发消息 $index';
  }

  @override
  String get chatOutboxSteerHint => '立即发送这条待发消息';

  @override
  String get chatOutboxEditHint => '编辑待发消息';

  @override
  String get chatOutboxMoveUpHint => '上移';

  @override
  String get chatOutboxMoveDownHint => '下移';

  @override
  String get chatOutboxRemoveHint => '移出队列';

  @override
  String get chatOutboxSave => '保存';

  @override
  String get chatOutboxCancel => '取消';

  @override
  String get chatReviewTitle => 'Diff 批注';

  @override
  String get chatReviewSideLeft => '左侧';

  @override
  String get chatReviewSideRight => '右侧';

  @override
  String get chatReviewSelectHint => '点击一行，再点另一行选择范围';

  @override
  String get chatReviewCommentHint => '希望 Agent 如何修改？';

  @override
  String get chatReviewAddNote => '添加批注';

  @override
  String get chatReviewDraftLabel => '发送给 Agent 的可编辑草稿';

  @override
  String get chatReviewSendToChat => '发送到聊天';

  @override
  String get chatReviewNoTarget => '没有可用的聊天窗格';

  @override
  String get chatReviewSent => '草稿已填入聊天输入框';

  @override
  String get chatReviewSendFailed => '草稿发送失败';

  @override
  String get chatReviewStaleChanged => '批注行内容已变化，已拒绝该批注';

  @override
  String get chatReviewStaleRemoved => '批注行已从 diff 中消失，已拒绝该批注';

  @override
  String get chatSelectionAdd => '添加选区到聊天草稿';

  @override
  String get chatSelectionEmpty => '选区为空';

  @override
  String get chatSelectionNoTarget => '当前工作区没有可用的聊天草稿';

  @override
  String get chatSelectionInserted => '已添加到聊天草稿';

  @override
  String get chatPiSleepOn => '允许此 Pi 会话在后台空闲 30 分钟后休眠';

  @override
  String get chatPiSleepOff => '关闭此 Pi 会话的自动休眠';

  @override
  String get agentGraphIncludeSummaries => '传递前置任务摘要';

  @override
  String get agentGraphRequireApproval => '派发前需确认';

  @override
  String get agentGraphSummariesTag => '传摘要';

  @override
  String get agentGraphApprovalTag => '需审批';

  @override
  String get agentGraphAwaitingApproval => '等待审批';

  @override
  String get agentGraphApprove => '批准';

  @override
  String get agentGraphPersist => '在本机持久化任务图';

  @override
  String get agentGraphPersistNotice => '提示词和必要的结果摘要会以明文保存在本机。';

  @override
  String get agentGraphPersistUnavailable => '无法使用本机持久化。';

  @override
  String get agentGraphSaveFailed => '任务图保存到本机失败。';

  @override
  String get agentGraphRestored => '任务图已恢复并暂停。请重新指定窗格。上次中断的任务结果未确认，需手动重试。';

  @override
  String get agentScheduleGitGuard => '仅当 Git HEAD 变化时派发';

  @override
  String get agentScheduleGitGuardHint =>
      '仅支持本地 Git 仓库。首次检查记录当前提交并跳过。之后只有 HEAD 改变才派发，成功后更新记录。Git 出错时跳过。';

  @override
  String get mobileGraphIncludeSummaries => '把前置任务的回复摘录附到本任务';

  @override
  String get mobileGraphRequireApproval => '派发前需人工审批';

  @override
  String get mobileGraphSharesSummary => '附前置回复';

  @override
  String get mobileGraphNeedsApproval => '需审批';

  @override
  String get mobileGraphAwaitingApproval => '等待审批';

  @override
  String get mobileGraphApprove => '批准';

  @override
  String get mobileGraphNeedsWorker => '请指定窗格';

  @override
  String get mobileGraphRestored => '已从本机恢复，调度已暂停——请为每个任务重新指定窗格，并手动重试状态未确认的任务。';

  @override
  String get mobileGraphPersistentOn => '任务图已保存到电脑。提示词和必要的回复摘录以明文存储。';

  @override
  String get mobileGraphPersistentOff => '未在本机保存。';

  @override
  String get mobileGraphPersistenceUnavailable => '此桌面版本不支持保存任务图。';

  @override
  String get mobileGraphSaveFailed => '任务图保存失败。';

  @override
  String get agentWorkspaceTitle => '独立工作树';

  @override
  String get agentWorkspaceCreate => '创建独立工作树和新 Pi 窗格';

  @override
  String get agentWorkspaceCreateHint =>
      '仅从已提交的 HEAD 创建工作树，保留原窗格，新工作树会保留且不自动清理。';

  @override
  String get agentWorkspaceBusy => '处理中…';

  @override
  String get agentWorkspaceRetry => '重试';

  @override
  String get agentWorkspaceRefresh => '刷新预检';

  @override
  String get agentWorkspaceFailed => '工作树操作失败。';

  @override
  String get agentWorkspaceBranch => '分支';

  @override
  String get agentWorkspacePath => '路径';

  @override
  String get agentWorkspaceTargetBranch => '目标分支';

  @override
  String get agentWorkspaceTarget => '目标';

  @override
  String get agentWorkspaceSource => '源';

  @override
  String get agentWorkspaceCommitted => '已提交文件';

  @override
  String get agentWorkspacePending => '未提交文件';

  @override
  String get agentWorkspaceConflicts => '冲突';

  @override
  String get agentWorkspaceTruncated => '文件列表已截断。';

  @override
  String get agentWorkspaceDirtyReminder => '仍有未提交的更改，快进前请先提交或丢弃。';

  @override
  String get agentWorkspaceMerge => '快进目标分支';

  @override
  String get agentWorkspaceMergeConfirmTitle => '确认快进';

  @override
  String get agentWorkspaceMergeConfirm => '确认快进';

  @override
  String get agentWorkspaceCancel => '取消';

  @override
  String get agentWorkspaceMergeBlocked =>
      '仅当任务图暂停、任务已完成、目标树和任务树都干净且可快进时才可发起快进，其余情况只允许预检。';

  @override
  String get mobileWorkspacePreview => '电脑上缓存的工作树快照（只读）';

  @override
  String get mobileWorkspaceBusy => '正在电脑上刷新快照…';

  @override
  String get mobileWorkspaceError => '无法读取电脑上的工作树';

  @override
  String mobileWorkspaceBranch(String branch, String target) {
    return '分支 $branch → $target';
  }

  @override
  String mobileWorkspaceBranchOnly(String branch) {
    return '分支 $branch';
  }

  @override
  String get mobileWorkspaceMergeUnchanged => '没有需要合并的改动';

  @override
  String get mobileWorkspaceMergeFastForward => '可以直接快进';

  @override
  String get mobileWorkspaceMergeClean => '可以无冲突合并';

  @override
  String get mobileWorkspaceMergeConflict => '存在合并冲突';

  @override
  String get mobileWorkspaceMergeUnavailable => '无法判断合并状态';

  @override
  String mobileWorkspaceCommitted(int count) {
    return '已提交：$count';
  }

  @override
  String mobileWorkspacePending(int count) {
    return '待提交：$count';
  }

  @override
  String mobileWorkspaceConflicts(int count) {
    return '冲突：$count';
  }

  @override
  String get mobileWorkspaceSourceDirty => '源工作区有未提交的改动';

  @override
  String get mobileWorkspaceTruncated => '文件列表已在电脑上截断';

  @override
  String get chatPiForkHistory => '从历史消息创建分支';

  @override
  String get chatPiForkHistoryTitle => '选择要从哪条消息创建分支';

  @override
  String get chatPiForkHistoryHint => '新分支只保留所选消息之前的对话，不包含这条消息。';

  @override
  String get chatPiForkHistoryEmpty => '还没有可用于创建分支的用户消息。';

  @override
  String get chatPiForkHistoryFailed => '无法加载消息历史。';

  @override
  String get chatPiForkHistoryPick => '从这里创建分支';

  @override
  String get chatPiForkHistoryCancel => '取消';

  @override
  String get agentGraphTemplates => '任务模板';

  @override
  String get agentGraphTemplateName => '模板名称';

  @override
  String get agentGraphTemplateSave => '保存为模板';

  @override
  String get agentGraphTemplatePlaintext => '模板名称、任务标题和提示词会以明文保存在本机。';

  @override
  String get agentGraphTemplateInvalid => '请先填写模板名称并至少添加一个任务。';

  @override
  String get agentGraphTemplateSaveFailed => '模板保存到本机失败。';

  @override
  String get agentGraphTemplateEmpty => '还没有保存的模板';

  @override
  String get agentGraphTemplateApply => '应用到任务图';

  @override
  String get agentGraphTemplateApplied => '已把模板任务添加到任务图';

  @override
  String get agentGraphTemplateApplyFailed => '应用模板失败，请先暂停任务图并等待工作区变更完成。';

  @override
  String get agentGraphTemplateDelete => '删除模板';

  @override
  String get terminalCommandsMenuLabel => '命令库…';

  @override
  String get terminalCommandsTitle => '终端命令库';

  @override
  String get terminalCommandsPlainTextHint => '按工作区隔离保存在本机，明文存储。请勿保存密码、令牌等凭据。';

  @override
  String get terminalCommandsPasteHint => '选择命令只会把它输入到终端命令行，不会自动执行，需要你按回车。';

  @override
  String get terminalCommandsNameLabel => '名称';

  @override
  String get terminalCommandsNameHint => '例如：列出改动文件';

  @override
  String get terminalCommandsCommandLabel => '命令';

  @override
  String get terminalCommandsCommandHint => '单行命令，不能包含换行';

  @override
  String get terminalCommandsSave => '保存';

  @override
  String get terminalCommandsSaveFailed => '保存命令失败';

  @override
  String get terminalCommandsClose => '关闭';

  @override
  String get terminalCommandsEdit => '编辑';

  @override
  String get terminalCommandsUse => '输入到终端';

  @override
  String get terminalCommandsDelete => '删除';

  @override
  String get terminalCommandsDeleteFailed => '删除命令失败';

  @override
  String get terminalCommandsEmpty => '这个工作区还没有保存的命令。';

  @override
  String get terminalCommandsLimitReached => '这个工作区已保存 30 条命令，删除一条后可以再保存。';

  @override
  String get terminalCommandsEditing => '正在编辑已保存的命令';

  @override
  String get terminalCommandsCancelEdit => '取消';

  @override
  String get terminalCommandsErrorNameRequired => '请输入名称';

  @override
  String get terminalCommandsErrorCommandRequired => '请输入命令';

  @override
  String get terminalCommandsErrorUnsafe => '不能包含换行或控制字符';

  @override
  String get terminalCommandsErrorNameTooLong => '名称不能超过 60 个字符';

  @override
  String get terminalCommandsErrorCommandTooLong => '命令不能超过 2000 个字符';

  @override
  String get terminalCommandsUnavailable => '终端已不可用，未输入任何内容';

  @override
  String get agentGraphTimelineTitle => '执行时间线';

  @override
  String agentGraphTimelineLayer(Object index) {
    return '第 $index 层';
  }

  @override
  String agentGraphTimelineParallelHint(Object count) {
    return '本层 $count 个任务可并行';
  }

  @override
  String get agentGraphTimelineUnresolvedLayer => '依赖未解析';

  @override
  String get agentGraphTimelineNoAttempts => '尚未执行';

  @override
  String agentGraphTimelineHiddenLayers(Object count) {
    return '还有 $count 层未显示';
  }

  @override
  String agentGraphTimelineHiddenTasks(Object count) {
    return '还有 $count 个任务未显示';
  }

  @override
  String agentGraphTimelineHiddenAttempts(Object count) {
    return '还有 $count 次执行未显示';
  }

  @override
  String get chatSideQuestion => '旁问';

  @override
  String get chatSideQuestionHint =>
      '原任务继续运行。旁问会在新 Pi 窗格中附上最近一次完成的回复摘录（如有，最多 1,200 字）。两个窗格使用同一目录，都能修改其中的文件。';

  @override
  String get chatSideQuestionFieldLabel => '旁问内容';

  @override
  String get chatSideQuestionFieldHint => '回车换行，不会发送。';

  @override
  String get chatSideQuestionConfirm => '新建并提问';

  @override
  String get chatSideQuestionTooLong => '旁问最多 8000 个字符，请精简后再试。';

  @override
  String get chatSideQuestionCommandNotAllowed =>
      '以 / 或 ! 开头会被当作命令，请去掉开头的 / 或 ! 后再提问。';

  @override
  String get chatSideQuestionFailed => '无法发起旁问，请检查新窗格，避免重复提问。';

  @override
  String get agentGraphAssignmentTitle => '批量分配空闲窗格';

  @override
  String get agentGraphAssignmentHint => '选择就绪空闲窗格，预览每个未绑定任务分到的窗格。';

  @override
  String get agentGraphAssignmentOnlyAssign => '这里只分配任务到窗格，不会重试、批准或执行。';

  @override
  String get agentGraphAssignmentSharedDirectory =>
      '多个窗格可能共享同一工作目录，不同窗格的任务可能修改同一批文件。';

  @override
  String get agentGraphAssignmentNoPanes => '当前工作区没有就绪且空闲的窗格。';

  @override
  String get agentGraphAssignmentPreviewTitle => '分配预览';

  @override
  String agentGraphAssignmentPreviewRow(Object pane, Object task) {
    return '$task → $pane';
  }

  @override
  String get agentGraphAssignmentPreviewEmpty => '请至少选择一个窗格以预览分配。';

  @override
  String get agentGraphAssignmentConfirm => '确认分配';

  @override
  String get agentGraphAssignmentRefresh => '重新生成预览';

  @override
  String get agentGraphAssignmentStale => '预览已过期，请重新生成后再分配。';

  @override
  String get agentGraphTemplateScopePrivate => '本机 · 私有';

  @override
  String get agentGraphTemplateScopeWorkspace => '本工作区 · 配对可用';

  @override
  String get agentGraphTemplateScopePrivateHint => '这些模板只保存在本机，配对设备看不到。';

  @override
  String get agentGraphTemplateScopeSharedHint =>
      '配对设备可以新增、应用和删除本工作区的模板。要共享私有模板，请先将其应用到任务图，再到这里保存任务图。';

  @override
  String get agentGraphTemplateScopeSharedPlaintext =>
      '模板名称、任务标题和提示词会以明文保存在本工作区，配对设备可以新增、应用或删除。';

  @override
  String get mobileGraphTemplateTitle => '任务模板';

  @override
  String get mobileGraphTemplateUnavailable => '此电脑版本无法管理任务模板。';

  @override
  String get mobileGraphTemplateLoading => '正在加载模板…';

  @override
  String get mobileGraphTemplateEmpty => '还没有保存的模板。';

  @override
  String get mobileGraphTemplateLoadFailed => '无法加载模板。';

  @override
  String get mobileGraphTemplateStale => '任务图或模板列表已变化，请刷新后再继续。';

  @override
  String get mobileGraphTemplateRefresh => '刷新';

  @override
  String get mobileGraphTemplateRefreshFailed => '无法刷新任务图。';

  @override
  String get mobileGraphTemplateNameHint => '模板名称';

  @override
  String get mobileGraphTemplateSave => '保存当前图';

  @override
  String get mobileGraphTemplateNeedTasks => '任务图为空，没有可保存的内容。';

  @override
  String get mobileGraphTemplateNameRequired => '请输入模板名称。';

  @override
  String get mobileGraphTemplateNameTooLong => '模板名称过长。';

  @override
  String get mobileGraphTemplateSaveNotice =>
      '电脑会以明文保存任务标题和提示词。配对设备可以应用或删除本工作区的模板。';

  @override
  String get mobileGraphTemplateSaveFailed => '保存模板失败。';

  @override
  String get mobileGraphTemplateSaved => '模板已保存。';

  @override
  String get mobileGraphTemplateApply => '应用';

  @override
  String get mobileGraphTemplateDelete => '删除';

  @override
  String get mobileGraphTemplateApplied => '模板已应用。';

  @override
  String get mobileGraphTemplateApplyFailed => '应用模板失败。';

  @override
  String get mobileGraphTemplateDeleted => '模板已删除。';

  @override
  String get mobileGraphTemplateDeleteFailed => '删除模板失败。';

  @override
  String get mobileGraphTemplateNeedPaused => '应用模板前需要先暂停调度。';

  @override
  String get mobileGraphTemplateWorkspaceBusy => '工作树操作尚未结束，请完成后再试。';

  @override
  String get mobileGraphTemplateTooMany => '应用后会超过 50 个任务上限。';

  @override
  String get mobileGraphTemplateApplyConfirmTitle => '应用模板？';

  @override
  String get mobileGraphTemplateApplyConfirmBody =>
      '模板中的任务会作为未绑定任务追加到当前任务图，需要之后为每个任务指派窗格。';

  @override
  String get mobileGraphTemplateDeleteConfirmTitle => '删除模板？';

  @override
  String get mobileGraphTemplateDeleteConfirmBody => '该模板会从这台电脑上删除，无法恢复。';

  @override
  String get mobileGraphTemplateCancel => '取消';

  @override
  String get mobileGraphTemplateConfirm => '确认';

  @override
  String get mobileGraphTemplateTaskUnit => '个任务';

  @override
  String get agentWorkspaceDiffHint => '选择文件以预览只读差异。';

  @override
  String get agentWorkspaceDiffTitle => '只读文件差异';

  @override
  String get agentWorkspaceDiffClose => '关闭';

  @override
  String get agentWorkspaceDiffLoading => '正在加载差异…';

  @override
  String get agentWorkspaceDiffFailed => '无法预览该文件（未跟踪或敏感文件）。';

  @override
  String get agentWorkspaceDiffBinary => '二进制文件，无法显示文本差异。';

  @override
  String get agentWorkspaceDiffTruncated => '差异已截断，仅显示开头部分。';

  @override
  String get agentWorkspaceDiffEmpty => '没有文本差异。';

  @override
  String get agentWorkspaceDiffStale => '工作树报告已更新，请重新打开差异。';

  @override
  String get agentWorkspaceDiffBase => '基点提交';

  @override
  String get agentWorkspaceDiffTaskCommit => '任务提交';

  @override
  String get agentWorkspaceDiffTaskHead => '任务 HEAD';

  @override
  String get agentWorkspaceDiffTargetCommit => '目标提交';

  @override
  String get agentWorkspaceDiffCommittedHint => '基点提交 → 任务提交';

  @override
  String get agentWorkspaceDiffPendingHint => '任务 HEAD → 跟踪文件当前内容';

  @override
  String get agentWorkspaceDiffConflictHint => '目标提交 → 任务提交（冲突预览，不是合并结果）';

  @override
  String get mobileGraphAssignmentTitle => '任务分配';

  @override
  String get mobileGraphAssignmentUnavailable => '此电脑版本无法在此分配窗格。';

  @override
  String get mobileGraphAssignmentNotice => '所有窗格共享该工作区目录。分配只把任务对应到窗格，不会自动运行。';

  @override
  String get mobileGraphAssignmentSelectHint => '按分配顺序依次选择窗格。';

  @override
  String get mobileGraphAssignmentPane => '窗格';

  @override
  String get mobileGraphAssignmentTask => '任务';

  @override
  String get mobileGraphAssignmentPreview => '预览';

  @override
  String get mobileGraphAssignmentApply => '应用分配';

  @override
  String get mobileGraphAssignmentPreviewing => '正在生成预览…';

  @override
  String get mobileGraphAssignmentPreviewFailed => '无法生成预览，请刷新后重试。';

  @override
  String get mobileGraphAssignmentApplyFailed => '应用分配失败，请刷新后重试。';

  @override
  String get mobileGraphAssignmentRefreshFailed => '分配已应用，但任务图刷新失败，请刷新重试。';

  @override
  String get mobileGraphAssignmentStale => '任务图已变化，预览已作废，请重新预览。';

  @override
  String get mobileGraphAssignmentApplied => '分配已应用。';

  @override
  String get mobileGraphAssignmentConfirmTitle => '应用这份分配？';

  @override
  String get mobileGraphAssignmentConfirmBody => '请核对下面的任务与窗格，确认后才会应用，不会自动运行。';

  @override
  String get mobileGraphAssignmentEmpty => '没有可分配的任务。';

  @override
  String get mobileGraphAssignmentNoPanes => '没有可分配窗格。';

  @override
  String get mobileGraphAssignmentNeedPaused => '请先暂停调度并等待正在执行的任务结束后再分配窗格。';

  @override
  String get portsTitle => '端口';

  @override
  String get portsRefresh => '刷新';

  @override
  String get portsNoPorts => '没有发现监听端口。';

  @override
  String get portsScanning => '正在扫描端口…';

  @override
  String get portsLoadFailed => '端口扫描失败。';

  @override
  String get portsLocal => '本地';

  @override
  String get portsRemote => '远端';

  @override
  String get portsForward => '转发';

  @override
  String get portsStopForward => '停止转发';

  @override
  String get portsForwardTitle => '转发端口';

  @override
  String get portsLocalPort => '本地端口';

  @override
  String get portsRemoteHost => '远端主机';

  @override
  String get portsRemotePort => '远端端口';

  @override
  String get portsForwardAdd => '开始转发';

  @override
  String get portsForwardStarted => '转发已启动。';

  @override
  String get portsForwardFailed => '启动转发失败。';

  @override
  String get portsInvalidPort => '请输入 1 到 65535 之间的端口。';

  @override
  String get portsProcess => '进程';

  @override
  String get portsAddress => '地址';

  @override
  String get portsActiveForwards => '活动转发';

  @override
  String get portsProtocolTcp => 'TCP';

  @override
  String get portsProtocolUdp => 'UDP';

  @override
  String get portsCancel => '取消';

  @override
  String get portsVisibilityHint => '显示监听端口与 SSH 端口转发。';

  @override
  String get scmContinuous => '连续审阅所有文件';

  @override
  String get scmSingleFile => '仅查看选中文件';

  @override
  String get scmStatusChanged => '仓库状态已变，请核对刷新后的变更再操作。';

  @override
  String get scmDesktopTabLocal => '本地变更';

  @override
  String get scmDesktopTabCompare => '分支对比';

  @override
  String get scmDesktopTabHistory => '历史';

  @override
  String get scmDesktopUpstreamLabel => '跟踪分支';

  @override
  String get scmDesktopNoUpstream => '未设置上游';

  @override
  String get scmDesktopDetachedHead => '分离头指针';

  @override
  String get scmDesktopMoreActions => '更多操作';

  @override
  String get scmDesktopPublish => '发布分支';

  @override
  String get scmDesktopPullFastForward => '快进拉取';

  @override
  String get scmDesktopDiverged => '分叉需处理';

  @override
  String get scmDesktopDivergedHint => '本地与远程分支已分叉，请手动处理；不会自动合并或强推。';

  @override
  String get scmDesktopSynced => '已同步';

  @override
  String get scmDesktopResolveConflicts => '解决冲突';

  @override
  String get scmDesktopConflictHint => '存在冲突，请先解决后再提交。';

  @override
  String get scmDesktopCommitStaged => '提交已暂存';

  @override
  String get scmListSearchHint => '按文件或路径筛选';

  @override
  String get scmListSearchClear => '清除筛选';

  @override
  String get scmListGroupConflicts => '冲突';

  @override
  String get scmListGroupStaged => '已暂存';

  @override
  String get scmListGroupUnstaged => '未暂存';

  @override
  String get scmListGroupUntracked => '未跟踪';

  @override
  String get scmListNoMatches => '没有匹配的变更';

  @override
  String get scmListSelectedCount => '已选';

  @override
  String get scmListStageSelected => '暂存所选变更';

  @override
  String get scmListUnstageSelected => '取消暂存所选变更';

  @override
  String get scmListDiscardSelected => '丢弃所选变更';

  @override
  String get scmListClearSelection => '取消选择';

  @override
  String get scmListDiscardSelectedConfirmTitle => '丢弃所选变更？';

  @override
  String get scmListDiscardSelectedConfirmBody => '所选文件的全部更改将被丢弃，此操作无法撤销。';

  @override
  String get scmListConflictHint => '请先在编辑器中解决冲突，冲突文件不能直接暂存或丢弃';

  @override
  String get scmPAndMore => '…以及更多文件';

  @override
  String get scmPClearSelection => '清除';

  @override
  String get scmPCommitConfirm => '提交已暂存的更改？';

  @override
  String get scmPCommitDiffScope => '该提交引入的变更';

  @override
  String get scmPCommitFiles => '变更文件';

  @override
  String get scmPCommitFilesEmpty => '该提交没有变更文件。';

  @override
  String get scmPCommitMessageRequired => '请输入提交说明。';

  @override
  String get scmPCommitTooLong => '提交说明不能超过 4000 个字符。';

  @override
  String get scmPConflict => '合并冲突需在桌面端处理。';

  @override
  String get scmPConflicts => '仓库存在未解决的冲突，请在桌面端处理。';

  @override
  String get scmPDone => '操作完成';

  @override
  String get scmPHistory => '提交历史';

  @override
  String get scmPHistoryEmpty => '暂无提交记录。';

  @override
  String get scmPHistoryMore => '加载更多';

  @override
  String get scmPLegacyDiffScope => '整文件相对 HEAD（桌面端版本较旧）';

  @override
  String get scmPLegacyNotice => '桌面端版本较旧，仅支持暂存文件与整文件相对 HEAD 的差异。';

  @override
  String get scmPNoUpstream => '无上游分支';

  @override
  String get scmPNothingStaged => '提交前请先暂存更改。';

  @override
  String get scmPPullConfirmBody => '桌面端只会执行快进拉取。';

  @override
  String get scmPPullConfirmTitle => '拉取（仅快进）？';

  @override
  String get scmPPushConfirmBody => '将当前分支推送（不使用强推）。';

  @override
  String get scmPPushNeedsUpstream => '推送需要已有的上游分支，请在桌面端设置。';

  @override
  String get scmPRejected => '桌面端拒绝了该操作。';

  @override
  String get scmPSelected => '已选';

  @override
  String get scmPStageSelected => '暂存所选';

  @override
  String get scmPStageSelectedConfirm => '暂存所选文件？';

  @override
  String get scmPStagedDiffScope => '已暂存变更（暂存区对比 HEAD）';

  @override
  String get scmPStale => '状态已过期，已刷新，请重新确认后再操作。';

  @override
  String get scmPStaleRead => '状态已过期，请刷新后继续。';

  @override
  String get scmPTruncatedDiff => '差异内容已截断。';

  @override
  String get scmPTruncatedList => '文件列表已截断。';

  @override
  String get scmPUnstageSelected => '取消暂存所选';

  @override
  String get scmPUnstageSelectedConfirm => '取消暂存所选文件？';

  @override
  String get scmPUnstagedDiffScope => '工作区变更（对比暂存区）';

  @override
  String get scmPUnsupported => '桌面端版本不支持该操作。';

  @override
  String get scmPUpstream => '上游分支';

  @override
  String get scmReviewCombinedTitle => '审阅变更';

  @override
  String get scmReviewStageFile => '暂存文件';

  @override
  String get scmReviewUnstageFile => '取消暂存文件';

  @override
  String get scmReviewSelectFile => '选择文件查看差异';

  @override
  String get scmReviewDiffLoadFailed => '无法加载此差异';

  @override
  String get scmReviewRetry => '重试';

  @override
  String get scmReviewHistoryTitle => '提交历史';

  @override
  String get scmReviewCompareTitle => '分支对比';

  @override
  String get scmReviewHistoryEmpty => '暂无提交';

  @override
  String get scmReviewHistoryFailed => '无法加载提交历史';

  @override
  String get scmReviewCompareFailed => '无法对比分支';

  @override
  String get scmReviewLoadMore => '加载更多';

  @override
  String get scmReviewLoadingMore => '加载中…';

  @override
  String get scmReviewSelectCommit => '选择一次提交查看变更';

  @override
  String get scmReviewCompareBaseLabel => '基线分支';

  @override
  String get scmReviewCompareEmpty => '与基线分支没有差异';

  @override
  String get scmReviewNoBaseBranch => '没有可对比的基线分支';

  @override
  String get scmAiTitle => 'AI 生成提交说明';

  @override
  String get scmAiGenerate => '生成';

  @override
  String get scmAiGenerating => '正在用 Pi 生成提交说明…';

  @override
  String get scmAiCancel => '取消';

  @override
  String get scmAiClose => '关闭';

  @override
  String get scmAiApply => '应用到草稿';

  @override
  String get scmAiRegenerate => '重新生成';

  @override
  String get scmAiRetry => '重试';

  @override
  String get scmAiRefreshPreview => '刷新预览';

  @override
  String get scmAiPreparing => '正在读取已暂存内容…';

  @override
  String get scmAiPreviewTitle => '将发送给模型的文本';

  @override
  String get scmAiSystemPromptLabel => '系统提示词';

  @override
  String get scmAiPromptLabel => '提示词（通过标准输入发送）';

  @override
  String get scmAiIncludedFilesLabel => '包含的文件';

  @override
  String get scmAiSkippedSensitiveLabel => '已跳过的敏感文件';

  @override
  String get scmAiRiskNotice =>
      '尚未发送任何内容。点击生成后会通过本机已安装的 Pi CLI 及其配置的模型服务商发送上面的文本，这段差异内容将离开本机。Pi 以无会话、无工具、无扩展、无项目上下文的方式运行。';

  @override
  String get scmAiTruncatedNotice => '差异内容超出大小限制，已截断。';

  @override
  String get scmAiRedactedNotice => '疑似密钥的行已在发送前脱敏。';

  @override
  String get scmAiResultLabel => '生成结果（可编辑）';

  @override
  String get scmAiNoAutoCommitNotice => '应用只会写入提交草稿，不会自动提交。';

  @override
  String get scmAiApplied => '已应用到提交草稿。';

  @override
  String get scmAiStaleStaged => '已暂存内容已变化，请刷新预览后重新生成。';

  @override
  String get scmAiRepoChanged => '仓库已切换，当前窗口已失效。';

  @override
  String get scmAiNoStagedChanges => '没有可用于生成说明的已暂存更改。';

  @override
  String get scmAiPiUnavailable => '未找到 Pi CLI，请先安装或将其加入 PATH。';

  @override
  String get scmAiTimedOut => '模型请求超时，未做任何更改。';

  @override
  String get scmAiCancelled => '已取消生成。';

  @override
  String get scmAiEmptyResponse => '模型返回了空内容。';

  @override
  String get scmAiFailed => '生成提交说明失败。';

  @override
  String get scmAiLoadFailed => '读取已暂存内容失败。';

  @override
  String get scmAiDraftChangedTitle => '提交草稿已改动';

  @override
  String get scmAiDraftChangedBody => '打开本窗口后提交草稿已被修改，是否用生成结果替换？';

  @override
  String get scmAiDraftReplace => '替换草稿';

  @override
  String get scmAiDraftKeep => '保留草稿';

  @override
  String get scmManageRemotes => '管理远程分支';

  @override
  String get scmSuggestMessage => '使用 Pi 生成提交说明';

  @override
  String get scmSelectStage => '按块或按行暂存';

  @override
  String get scmSelectUnstage => '按块或按行取消暂存';

  @override
  String get scmPatchTitleStage => '选择要暂存的行';

  @override
  String get scmPatchTitleUnstage => '选择要取消暂存的行';

  @override
  String get scmPatchSelectAll => '全选';

  @override
  String get scmPatchClearSelection => '清空';

  @override
  String get scmPatchSelectHunk => '选择此块';

  @override
  String get scmPatchRefresh => '刷新';

  @override
  String get scmPatchCancel => '取消';

  @override
  String get scmPatchClose => '关闭';

  @override
  String get scmPatchApplyStage => '暂存所选';

  @override
  String get scmPatchApplyUnstage => '取消暂存所选';

  @override
  String get scmPatchLoading => '正在加载改动…';

  @override
  String get scmPatchLoadFailed => '无法加载该文件的改动';

  @override
  String get scmPatchUnsupported => '该文件不支持按行暂存';

  @override
  String get scmPatchEmpty => '该文件没有可选择的改动';

  @override
  String get scmPatchStale => '文件内容已变化，请刷新后重试。';

  @override
  String get scmPatchApplyFailed => '无法应用所选行';

  @override
  String get scmRemoteTitle => '远程分支';

  @override
  String get scmRemoteSearchHint => '搜索远端或分支';

  @override
  String get scmRemoteRefresh => '刷新';

  @override
  String get scmRemoteClose => '关闭';

  @override
  String get scmRemoteRetry => '重试';

  @override
  String get scmRemoteLoadFailed => '无法加载该仓库的分支。';

  @override
  String get scmRemoteActionFailed => '操作未能完成。';

  @override
  String get scmRemoteStale => '仓库状态已变化，已重新加载，请确认后再试。';

  @override
  String get scmRemoteCancel => '取消';

  @override
  String get scmRemoteSectionRemote => '远端分支';

  @override
  String get scmRemoteSectionLocal => '本地分支';

  @override
  String get scmRemoteSectionPublish => '发布当前分支';

  @override
  String get scmRemoteFetch => '获取';

  @override
  String get scmRemoteFetchConfirmBody => '只更新该远端的远端跟踪分支，不会改动本地分支、暂存区或历史。';

  @override
  String get scmRemoteCheckout => '检出';

  @override
  String get scmRemoteCheckoutConfirmTitle => '创建并切换到跟踪分支？';

  @override
  String get scmRemoteCheckoutConfirmBody =>
      '会新建一个跟踪该远端分支的本地分支并切换过去，不会覆盖已有本地分支。';

  @override
  String get scmRemoteLocalBranchName => '本地分支名';

  @override
  String get scmRemoteSetUpstream => '设置上游';

  @override
  String get scmRemoteSetUpstreamTitle => '设置上游';

  @override
  String get scmRemoteSetUpstreamConfirmBody => '把所选远端分支设为该本地分支的上游，不会推送或合并内容。';

  @override
  String get scmRemoteUnsetUpstream => '取消上游';

  @override
  String get scmRemoteUnsetUpstreamConfirmBody => '移除该本地分支的上游配置，其他内容保持不变。';

  @override
  String get scmRemotePublish => '发布';

  @override
  String get scmRemotePublishTitle => '发布当前分支';

  @override
  String get scmRemotePublishConfirmBody =>
      '把当前分支推送到该远端并设置上游。绝不强推：若远端分支无法快进，推送会被拒绝，不会发生改动。';

  @override
  String get scmRemoteCurrent => '当前';

  @override
  String get scmRemoteCurrentBranch => '当前分支';

  @override
  String get scmRemoteNoUpstream => '无上游';

  @override
  String get scmRemoteDetached => '处于分离头指针——请先检出分支再发布。';

  @override
  String get scmRemoteNoRemotes => '未配置远端。';

  @override
  String get scmRemoteNoBranches => '没有匹配的分支。';

  @override
  String get scmRemoteNoLocalBranches => '没有匹配的本地分支。';

  @override
  String get scmRemoteErrInvalidRoot => '该仓库路径不可用。';

  @override
  String get scmRemoteErrNotRepository => '该目录不是 Git 仓库。';

  @override
  String get scmRemoteErrInvalidName => '该分支名或远端名不合法。';

  @override
  String get scmRemoteErrNameRequired => '请输入分支名。';

  @override
  String get scmRemoteErrNoSuchRemote => '该远端已不存在。';

  @override
  String get scmRemoteErrNoSuchRemoteBranch => '该远端分支已不存在。';

  @override
  String get scmRemoteErrLocalBranchExists => '同名本地分支已存在，请换一个名字。';

  @override
  String get scmRemoteErrNoSuchLocalBranch => '该本地分支已不存在。';

  @override
  String get scmRemoteErrNoUpstream => '该分支没有可取消的上游。';

  @override
  String get scmRemoteErrDetached => '分离头指针无法发布。';

  @override
  String get scmOpenConflicts => '解决冲突';

  @override
  String get scmOpenStash => '管理储藏（Stash）';

  @override
  String get scmOpenRevision => '拣选或还原提交';

  @override
  String get scmOpenInspect => '使用 Pi 审阅代码';

  @override
  String get scmOpenPullRequests => 'GitHub 拉取请求';

  @override
  String get scmInspectTitle => 'AI 代码审阅';

  @override
  String get scmInspectScopeLabel => '审阅范围';

  @override
  String get scmInspectScopeStaged => '已暂存更改';

  @override
  String get scmInspectScopeUnstaged => '未暂存更改';

  @override
  String get scmInspectPreparing => '正在读取本地更改…';

  @override
  String get scmInspectRiskNotice =>
      '尚未发送任何内容。开始审阅会将以上文本发送给本地 Pi CLI 及其配置的模型提供方，回复只保留在此对话框中。';

  @override
  String get scmInspectGenerating => '正在使用 Pi 审阅…';

  @override
  String get scmInspectPendingTitle => '待发送内容';

  @override
  String get scmInspectSystemPromptLabel => '系统提示词';

  @override
  String get scmInspectPromptLabel => '提示词（通过标准输入发送）';

  @override
  String get scmInspectIncludedFilesLabel => '包含的文件';

  @override
  String get scmInspectSkippedSensitiveLabel => '已跳过的敏感文件';

  @override
  String get scmInspectTruncatedNotice => '差异已按大小限制截断。';

  @override
  String get scmInspectRedactedNotice => '发送前已对疑似密钥的行进行脱敏。';

  @override
  String get scmInspectStaleDiff => '本地更改已发生变化，发送前请刷新预览。';

  @override
  String get scmInspectConsentLabel => '我同意将以上内容发送给本地 Pi CLI';

  @override
  String get scmInspectStart => '开始审阅';

  @override
  String get scmInspectCancel => '取消';

  @override
  String get scmInspectClose => '关闭';

  @override
  String get scmInspectRefreshPreview => '刷新预览';

  @override
  String get scmInspectRetry => '重试';

  @override
  String get scmInspectRegenerate => '重新生成';

  @override
  String get scmInspectCopy => '复制结果';

  @override
  String get scmInspectCopied => '审阅结果已复制。';

  @override
  String get scmInspectResultTitle => '审阅结果';

  @override
  String get scmInspectReadOnlyNotice =>
      '只读审阅：回复仅在此显示和复制，不会应用、执行、提交或发送到任何外部系统。';

  @override
  String get scmInspectNoFindings => '未返回可阅读的审阅内容。';

  @override
  String get scmInspectNoChanges => '此范围内没有可审阅的本地更改。';

  @override
  String get scmInspectAllFiltered => '所有更改均因敏感内容被过滤。';

  @override
  String get scmInspectUnreadable => '无法读取本地更改。';

  @override
  String get scmInspectPiUnavailable => '未找到 Pi CLI，请安装 Pi 或将其加入 PATH。';

  @override
  String get scmInspectTimedOut => '审阅请求超时，未改动任何内容。';

  @override
  String get scmInspectCancelled => '已取消审阅。';

  @override
  String get scmInspectEmptyResponse => '模型返回了空的审阅结果。';

  @override
  String get scmInspectRepoChanged => '仓库已切换，此对话框已失效。';

  @override
  String get scmInspectFailed => '无法完成审阅。';

  @override
  String get scmPhonePatchLines => '选择行';

  @override
  String get scmPhoneStageLines => '暂存所选行';

  @override
  String get scmPhoneUnstageLines => '取消暂存所选行';

  @override
  String get scmPhonePreview => '预览';

  @override
  String get scmPhonePreviewTitle => '补丁预览';

  @override
  String get scmPhonePreviewFailed => '当前选择无法按行应用，请改选整块改动。';

  @override
  String get scmPhoneSelectedLines => '已选行';

  @override
  String get scmPhoneConfirmStageLines => '暂存此文件的所选行？';

  @override
  String get scmPhoneConfirmUnstageLines => '取消暂存此文件的所选行？';

  @override
  String get scmPhonePatchStale => '选择已失效，diff 已重新加载，请重新选择行。';

  @override
  String get scmPhonePatchApplied => '所选行已应用。';

  @override
  String get scmPhonePatchUnsupported => '此文件不支持按行暂存。';

  @override
  String get scmPhonePatchEmpty => '此文件没有可选择的行。';

  @override
  String get scmPhoneNoLines => '请至少选择一行。';

  @override
  String get scmPhoneTooManyLines => '所选行过多。';

  @override
  String get scmPrTitle => 'GitHub 拉取请求';

  @override
  String get scmPrRefresh => '刷新';

  @override
  String get scmPrClose => '关闭';

  @override
  String get scmPrRetry => '重试';

  @override
  String get scmPrCancel => '取消';

  @override
  String get scmPrLoadFailed => '无法加载拉取请求';

  @override
  String get scmPrEmpty => '没有打开的拉取请求';

  @override
  String get scmPrRepoLabel => '仓库';

  @override
  String get scmPrBaseBranch => '目标分支';

  @override
  String get scmPrHeadBranch => '源分支';

  @override
  String get scmPrHeadCommit => 'Head 提交';

  @override
  String get scmPrTitleLabel => '标题';

  @override
  String get scmPrBodyLabel => '描述';

  @override
  String get scmPrDraft => '草稿';

  @override
  String get scmPrCreate => '创建拉取请求';

  @override
  String get scmPrCreateConfirmTitle => '创建拉取请求？';

  @override
  String get scmPrCreateConfirmBody => '将在 GitHub 上为此仓库创建拉取请求。';

  @override
  String get scmPrCreateSubmit => '创建';

  @override
  String get scmPrSelectHint => '选择一个拉取请求查看详情';

  @override
  String get scmPrLoadingDetail => '正在加载拉取请求…';

  @override
  String get scmPrDiff => '差异';

  @override
  String get scmPrDiffEmpty => '无可用差异';

  @override
  String get scmPrAuthor => '作者';

  @override
  String get scmPrStateOpen => '打开';

  @override
  String get scmPrChanges => '变更文件';

  @override
  String get scmPrReviewComment => '评论';

  @override
  String get scmPrReviewApprove => '批准';

  @override
  String get scmPrReviewRequestChanges => '请求修改';

  @override
  String get scmPrReviewBodyLabel => '审阅评论';

  @override
  String get scmPrReviewConfirmTitle => '提交审阅：';

  @override
  String get scmPrReviewConfirmBody => '审阅将提交到 GitHub。';

  @override
  String get scmPrMerge => '合并';

  @override
  String get scmPrMergeConfirmTitle => '合并拉取请求：';

  @override
  String get scmPrMergeConfirmBody => '将在 GitHub 上按所示 Head 提交合并该拉取请求。';

  @override
  String get scmPrMergeMethod => '合并方式';

  @override
  String get scmPrMergeMethodMerge => '合并提交';

  @override
  String get scmPrMergeMethodSquash => '压缩合并';

  @override
  String get scmPrMergeMethodRebase => '变基合并';

  @override
  String get scmPrStale => '仓库或拉取请求已变化，已重新加载。';

  @override
  String get scmPrActionFailed => 'GitHub 请求失败';

  @override
  String get scmPrErrInvalidRoot => '未打开仓库';

  @override
  String get scmPrErrNotRepository => '该目录不是 Git 仓库';

  @override
  String get scmPrErrGhUnavailable => '未安装 GitHub CLI（gh）';

  @override
  String get scmPrErrNoGithubRepo => '该仓库没有 GitHub 远程';

  @override
  String get scmPrErrInvalidNumber => '拉取请求编号无效';

  @override
  String get scmPrErrInvalidBranch => '分支选择无效';

  @override
  String get scmPrErrNotPushed => '该分支尚未推送';

  @override
  String get scmPrErrNoBranch => '请选择分支';

  @override
  String get scmPrErrSameBranch => '目标分支与源分支不能相同';

  @override
  String get scmPrErrTitleRequired => '请输入标题';

  @override
  String get scmPrErrReviewBodyRequired => '请输入审阅评论';

  @override
  String get scmPrErrPrNotOpen => '该拉取请求已不是打开状态';

  @override
  String get scmPrErrInvalidHeadOid => 'Head 提交未知';

  @override
  String get scmRevisionTitle => '拣选或还原提交';

  @override
  String get scmRevisionPick => '拣选（Cherry-pick）';

  @override
  String get scmRevisionRevert => '还原（Revert）';

  @override
  String get scmRevisionSearch => '搜索分支、SHA、作者或提交标题';

  @override
  String get scmRevisionRecent => '每个本地分支最近 30 条提交。选择提交后可预览操作。';

  @override
  String get scmRevisionEmpty => '没有匹配的提交。';

  @override
  String get scmRevisionTarget => '目标位置';

  @override
  String get scmRevisionSelected => '选中的提交';

  @override
  String get scmRevisionMerge => '不支持合并提交。';

  @override
  String get scmRevisionDirty => '请先提交或储藏所有改动（含未跟踪文件），然后刷新。';

  @override
  String get scmRevisionBlocked => '有其他 Git 操作或多提交任务正在进行。请先在终端处理，再刷新。';

  @override
  String get scmRevisionInvalid => '提交不可用或完整 SHA 无效。';

  @override
  String get scmRevisionStale => '仓库状态或改动已变化，请刷新后重新核对。';

  @override
  String get scmRevisionFailed => 'Git 未能完成操作。请检查仓库状态后再试。';

  @override
  String get scmRevisionSuccess => '操作已完成。';

  @override
  String get scmRevisionPending => '进行中';

  @override
  String get scmRevisionConflicts => '请先解决冲突并暂存已解决的文件，再刷新以继续。';

  @override
  String get scmRevisionStage => '继续前需有暂存改动，且没有未暂存或未跟踪文件。请核对暂存区并刷新。空提交请在终端处理。';

  @override
  String get scmRevisionResume => '继续';

  @override
  String get scmRevisionAbort => '中止';

  @override
  String get scmRevisionPickEffect => '将所选改动应用到目标 HEAD 之上并创建新提交。遇到冲突时操作会暂停。';

  @override
  String get scmRevisionRevertEffect => '创建新提交以反向应用所选改动，原提交保留在历史中。遇到冲突时操作会暂停。';

  @override
  String get scmRevisionResumeEffect =>
      '使用 Git 已准备的提交说明完成操作，提交全部已暂存改动，包括可能混入的无关编辑。';

  @override
  String get scmRevisionAbortEffect =>
      '返回本次操作前的状态。暂存改动、冲突解决结果和操作期间的编辑可能丢失，请先另存需要保留的内容。';

  @override
  String get scmRevisionImpact => '请核对以下改动';

  @override
  String get scmRevisionNoDiff => '没有可显示的文件差异。';

  @override
  String get scmRevisionConfirm => '确认执行';

  @override
  String get scmRevisionBack => '返回';

  @override
  String get scmRevisionClose => '关闭';

  @override
  String get scmRevisionRefresh => '刷新';

  @override
  String get scmStashTitle => 'Git 储藏';

  @override
  String get scmStashRefresh => '刷新储藏和工作区变更';

  @override
  String get scmStashClose => '关闭';

  @override
  String get scmStashBack => '返回储藏列表';

  @override
  String get scmStashEmpty => '此仓库暂无储藏';

  @override
  String get scmStashDiff => '查看差异';

  @override
  String get scmStashEmptyDiff => '没有可显示的文件差异';

  @override
  String get scmStashMessage => '储藏说明（可选）';

  @override
  String get scmStashUntracked => '包含未跟踪文件';

  @override
  String get scmStashTrackedOnly => '未跟踪文件留在工作区';

  @override
  String get scmStashSave => '保存储藏';

  @override
  String get scmStashApply => '应用';

  @override
  String get scmStashPop => '弹出';

  @override
  String get scmStashDrop => '删除储藏';

  @override
  String get scmStashCancel => '取消';

  @override
  String get scmStashSaveWarning =>
      'Git 将保存已暂存和未暂存的变更，并从当前工作区移除已保存的变更。选中的未跟踪文件也会被移除。已忽略的文件会保留。';

  @override
  String get scmStashApplyWarning => '将这些变更合入当前工作区并保留储藏。如有冲突，需要手动解决。';

  @override
  String get scmStashPopWarning =>
      '将这些变更合入当前工作区，成功后删除该储藏。如有冲突，将保留储藏，工作区可能已应用部分变更。';

  @override
  String get scmStashDropWarning => '确定直接删除这条储藏吗？其中的变更不会应用到工作区，可能永久丢失。此操作无法撤销。';

  @override
  String get scmStashStaged => '已暂存';

  @override
  String get scmStashUnstaged => '未暂存的已跟踪文件';

  @override
  String get scmStashNewFiles => '未跟踪';

  @override
  String get scmStashDetached => '分离的 HEAD';

  @override
  String get scmStashFailed => 'Git 未能完成操作。请检查仓库并刷新后再继续。';

  @override
  String get scmStashStale => '仓库、文件变更或储藏列表已变化。请核对最新状态后再继续。';

  @override
  String get scmStashConflicts => '请先解决工作区冲突，再刷新后继续。';

  @override
  String get scmStashNothing => '当前选项下没有可储藏的变更。';

  @override
  String get scmStashInvalidMessage => '请使用较短的单行说明，且不要包含控制字符。';

  @override
  String get scmStashApplyFailed => '应用未完成，已保留储藏。请先检查冲突和已应用的部分变更。';

  @override
  String get scmStashKept => '变更已应用，但未确认删除成功。再次应用前请检查储藏列表。';

  @override
  String get scmStashSaved => '储藏已保存';

  @override
  String get scmStashApplied => '变更已应用，储藏已保留';

  @override
  String get scmStashPopped => '变更已应用，储藏已删除';

  @override
  String get scmStashDropped => '储藏已删除';

  @override
  String get scmConflictTitle => '解决合并冲突';

  @override
  String get scmConflictReload => '重新读取冲突';

  @override
  String get scmConflictClose => '关闭';

  @override
  String get scmConflictNone => '没有待解决的冲突文件。';

  @override
  String get scmConflictUnsupported =>
      '请在终端处理此冲突。编辑器仅支持本机同路径的三方文本冲突，请检查是否有改名、删除、链接或自定义合并规则。';

  @override
  String get scmConflictInvalid => '仅支持不超过 512 KiB 的 UTF-8 文本。请检查二进制内容，或在终端处理。';

  @override
  String get scmConflictStale => '无法安全保存。请先复制需要保留的修改，检查仓库、文件和索引后重新读取。';

  @override
  String get scmConflictUnverified => '结果已写入，但未能确认暂存状态。请先在终端检查文件和 Git 状态。';

  @override
  String get scmConflictSaved => '已保存并暂存解决结果，未创建提交。';

  @override
  String get scmConflictResult => '编辑结果';

  @override
  String get scmConflictWorking => '工作区原文';

  @override
  String get scmConflictBase => '共同基础';

  @override
  String get scmConflictOurs => '当前版本（ours）';

  @override
  String get scmConflictTheirs => '传入版本（theirs）';

  @override
  String get scmConflictBlock => '冲突块';

  @override
  String get scmConflictPrevious => '上一个冲突块';

  @override
  String get scmConflictNext => '下一个冲突块';

  @override
  String get scmConflictTakeOurs => '保留当前';

  @override
  String get scmConflictTakeTheirs => '采用传入';

  @override
  String get scmConflictTakeBoth => '保留两者';

  @override
  String get scmConflictManual => '在此手动编辑解决结果';

  @override
  String get scmConflictMarkers => '请逐块选择版本，或手动编辑结果，清除全部冲突标记。';

  @override
  String get scmConflictReady => '已清除冲突标记，请在保存前核对结果。';

  @override
  String get scmConflictPreview => '预览结果';

  @override
  String get scmConflictConfirmHint => '确认替换该工作区文件并暂存以标记已解决？不会创建提交。';

  @override
  String get scmConflictConfirm => '保存并暂存';

  @override
  String get scmConflictEmptyText => '（空内容）';

  @override
  String get scmConflictEmptyWarning => '保存将清空此文件并暂存，不会创建提交。确认继续？';

  @override
  String get scmConflictCancel => '取消';

  @override
  String get scmConflictDiscardTitle => '放弃尚未保存的解决结果？';

  @override
  String get scmConflictDiscard => '放弃修改';

  @override
  String get scmRevisionDetached => '分离的 HEAD';

  @override
  String get scmRevisionRefreshFailed => 'Git 已完成操作，但面板刷新失败。请在下次操作前核对 HEAD。';
}
