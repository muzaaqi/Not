abstract final class AppStrings {
  static const String appName = 'Not';

  static const String signInWithGoogle = 'Sign in with Google';
  static const String signOut = 'Sign out';
  static const String signOutConfirmTitle = 'Sign out?';
  static const String signOutConfirmBody =
      'Unsynced changes stay on this device until you sign in again.';
  static const String sessionExpired = 'Your session expired. Sign in again.';
  static const String signInCancelled = 'Sign in was cancelled.';
  static const String signInFailed = 'Could not sign in right now. Try again.';
  static const String welcomeSlide1Title = 'Projects and boards';
  static const String welcomeSlide1Body =
      'Organize tasks across projects with Todo, Doing, and Done views.';
  static const String welcomeSlide2Title = 'Linked notes and diagrams';
  static const String welcomeSlide2Body =
      'Write Markdown notes with Mermaid diagrams linked straight to tasks.';
  static const String welcomeSlide3Title = 'Built for humans and agents';
  static const String welcomeSlide3Body =
      'AI agents connect through MCP and every change shows who made it.';
  static const String welcomeSignInHint =
      'Syncs across devices. Works offline first.';
  static const String welcomeSlideIndicator = 'Slide';
  static const String welcomePreviewDiagramLabel = 'Flow diagram';
  static const String welcomePreviewMcpLabel = 'MCP';
  static const String welcomePreviewAgentTaskLabel = 'Draft API notes';
  static const String emptyActiveBody =
      'Start a task from any project board to see it here.';
  static const String emptyNotesBody =
      'Capture Markdown notes and Mermaid diagrams for your work.';

  static const String offlineBanner = 'Offline';
  static const String pendingChangesLabel = 'Pending changes';
  static const String syncFailedBanner = 'Sync failed';
  static const String retry = 'Retry';
  static const String conflictUpdatedElsewhere =
      'Updated on another device. Review before retrying.';

  static const String errorNetwork = 'No connection. Changes stay on device.';
  static const String errorUnauthorized = 'Please sign in again to continue.';
  static const String errorForbidden = 'You do not have access to this action.';
  static const String errorNotFound = 'This item is no longer available.';
  static const String errorConflict = 'This item changed since your last sync.';
  static const String errorValidation =
      'Check the entered fields and try again.';
  static const String errorRateLimited = 'Too many requests. Wait a moment.';
  static const String errorServer = 'Server error. Try again shortly.';
  static const String errorUnknown = 'Something went wrong. Try again.';
  static const String errorLoadProjects =
      'Could not load projects from device storage.';

  static const String generalProjectName = 'General';
  static const String generalProtectedError =
      'General cannot be archived or deleted.';
  static const String projectArchivedReadOnlyError =
      'Archived projects are read only. Unarchive to edit.';
  static const String emptyProjectsTitle = 'No projects yet';
  static const String emptyProjectsBody =
      'Create your first project to organize tasks and linked notes.';
  static const String createProject = 'Create project';

  static const String statusTodo = 'Todo';
  static const String statusDoing = 'Doing';
  static const String statusDone = 'Done';
  static const String emptyTasksTitle = 'No tasks yet';
  static const String emptyActiveTitle = 'Nothing in progress';
  static const String taskTitleLabel = 'Task title';
  static const String projectLabel = 'Project';

  static const String emptyNotesTitle = 'No notes yet';
  static const String noteTitleLabel = 'Note title';
  static const String noteModeRead = 'Read';
  static const String noteModeEdit = 'Edit';
  static const String noteModeSource = 'Source';

  static const String quickCapture = 'Quick capture';
  static const String addTask = 'Add task';
  static const String cancel = 'Cancel';
  static const String save = 'Save';
  static const String delete = 'Delete';
  static const String archive = 'Archive';
  static const String unarchive = 'Unarchive';
  static const String undo = 'Undo';
  static const String searchHint = 'Search';
  static const String clearSearchLabel = 'Clear search';
  static const String navHome = 'Home';
  static const String navProjects = 'Projects';
  static const String navActive = 'Active';
  static const String navNotes = 'Notes';
  static const String quickAddLabel = 'Quick capture';
  static const String taskTitleHint = 'What needs to be done?';
  static const String taskTitleRequired = 'Enter a task title.';
  static const String quickCaptureProjectHelper =
      'Tasks go to General unless you pick another project.';
  static const String taskCreated = 'Task added';
  static const String projectNameLabel = 'Project name';
  static const String projectNameHint = 'Course, thesis, or side project';
  static const String projectNameRequired = 'Enter a project name.';
  static const String cardColorLabel = 'Card color';
  static const String cardColorDefault = 'Default';
  static const String cardColorSlate = 'Slate';
  static const String cardColorLavender = 'Lavender';
  static const String cardColorSky = 'Sky';
  static const String cardColorSage = 'Sage';
  static const String cardColorAmber = 'Amber';
  static const String cardColorRose = 'Rose';
  static const String renameProject = 'Rename project';
  static const String pin = 'Pin';
  static const String unpin = 'Unpin';
  static const String projectActionsLabel = 'Project actions';
  static const String projectArchived = 'Project archived';
  static const String projectUnarchived = 'Project unarchived';
  static const String projectDeleted = 'Project deleted';
  static const String deleteProjectConfirmTitle = 'Delete project?';
  static const String deleteProjectConfirmBody =
      'Tasks and notes in this project will be moved to trash.';
  static const String filterAll = 'All';
  static const String filterPinned = 'Pinned';
  static const String filterArchived = 'Archived';
  static const String noMatchingProjectsTitle = 'No matching projects';
  static const String noMatchingProjectsBody =
      'Try a different search or filter.';
  static const String clearFilters = 'Clear filters';
  static const String boardComingSoon = 'Board view coming next.';
  static const String pinnedLabel = 'Pinned';
  static const String contextLabel = 'Context';
  static const String setAsProjectContext = 'Set as project context';
  static const String removeProjectContext = 'Remove as project context';
  static const String archivedLabel = 'Archived';
  static const String viewArchived = 'View archived';
  static const String onlyArchivedProjectsBody =
      'All your projects are archived. View archived projects or create a new one.';
  static const String advanceStatus = 'Advance status';
  static const String moveBackStatus = 'Move back';
  static const String reorderTaskLabel = 'Reorder task';
  static const String reorderSubtaskLabel = 'Reorder subtask';
  static const String movedToStatus = 'Moved to';
  static const String moveToProject = 'Move to project';
  static const String taskMoved = 'Task moved';
  static const String duplicate = 'Duplicate';
  static const String taskDuplicated = 'Task duplicated';
  static const String taskDeleted = 'Task deleted';
  static const String deleteTaskConfirmTitle = 'Delete task?';
  static const String deleteTaskConfirmBody =
      'This task and its subtasks will be moved to trash.';
  static const String descriptionLabel = 'Description';
  static const String descriptionHint = 'Add details or context';
  static const String subtasksLabel = 'Subtasks';
  static const String addSubtaskHint = 'Add a subtask';
  static const String addSubtask = 'Add subtask';
  static const String linkedNotesLabel = 'Linked notes';
  static const String linkedNotesPlaceholder =
      'Notes linked to this task will appear here in Phase 2.';
  static const String taskActionsLabel = 'Task actions';
  static const String noOtherProjects = 'Create another project to move tasks.';
  static const String notesCountSingular = 'note';
  static const String notesCountPlural = 'notes';
  static const String emptyColumnBody =
      'Tasks in this status will appear here.';
  static const String projectNotFound = 'Project not found';
  static const String removeSubtaskLabel = 'Remove subtask';
  static const String moveClearsLinksWarning =
      'Moving this task removes its linked notes.';
  static const String savingLabel = 'Saving...';
  static const String savedLabel = 'Saved';
  static const String draftRestoredLabel = 'Draft restored';
  static const String taskDetailsTitle = 'Task details';
  static const String filterHuman = 'Human';
  static const String filterAgent = 'Agent';
  static const String noMatchingTasksTitle = 'No matching tasks';
  static const String noMatchingTasksBody = 'Try a different search or filter.';
  static const String errorLoadTasks =
      'Could not load tasks from device storage.';
  static const String openProjectBoardLabel = 'Open project board';
  static const String createNote = 'Create note';
  static const String newNote = 'New note';
  static const String untitledNote = 'Untitled note';
  static const String noteCreated = 'Note created';
  static const String noteMoved = 'Note moved';
  static const String noteDeleted = 'Note deleted';
  static const String noteActionsLabel = 'Note actions';
  static const String moveNoteClearsLinksWarning =
      'Moving this note removes its linked tasks.';
  static const String deleteNoteConfirmTitle = 'Delete note?';
  static const String deleteNoteConfirmBody =
      'This note will be moved to trash.';
  static const String copyMarkdown = 'Copy as Markdown';
  static const String markdownCopied = 'Markdown copied';
  static const String exportMarkdown = 'Export .md';
  static const String markdownExported = 'Exported to documents';
  static const String filterWithDiagrams = 'With diagrams';
  static const String noMatchingNotesTitle = 'No matching notes';
  static const String noMatchingNotesBody = 'Try a different search or filter.';
  static const String errorLoadNotes =
      'Could not load notes from device storage.';
  static const String diagramRenderError = 'Diagram could not render';
  static const String diagramShowCode = 'Source';
  static const String diagramBadgeLabel = 'Diagram';
  static const String diagramTemplateFlowchart = 'Flowchart';
  static const String diagramTemplateEr = 'ER diagram';
  static const String diagramTemplateClass = 'Class diagram';
  static const String diagramTemplateSequence = 'Sequence diagram';
  static const String insertDiagram = 'Insert diagram';
  static const String linkedTasksLabel = 'Linked tasks';
  static const String linkTask = 'Link task';
  static const String linkNote = 'Link note';
  static const String unlink = 'Unlink';
  static const String createLinkedNote = 'Create note';
  static const String noLinkedTasks = 'No tasks linked to this note yet.';
  static const String noLinkedNotes = 'No notes linked to this task yet.';
  static const String selectTaskToLink = 'Select a task to link';
  static const String selectNoteToLink = 'Select a note to link';
  static const String tabBoard = 'Board';
  static const String tabNotes = 'Notes';
  static const String openNoteLabel = 'Open note';
  static const String noteNotFound = 'Note not found';
  static const String wikiLinkNotFound =
      'Linked note not found in this project.';
  static const String quickCaptureTypeTask = 'Task';
  static const String quickCaptureTypeNote = 'Note';
  static const String toolbarHeading = 'Heading';
  static const String toolbarBold = 'Bold';
  static const String toolbarItalic = 'Italic';
  static const String toolbarStrike = 'Strikethrough';
  static const String toolbarBulletList = 'Bullet list';
  static const String toolbarChecklist = 'Checklist';
  static const String toolbarLink = 'Link';
  static const String toolbarCode = 'Code block';
  static const String toolbarQuote = 'Quote';
  static const String toolbarTable = 'Table';
  static const String toolbarWikiLink = 'Wiki link';
  static const String tasksCountSingular = 'task';
  static const String tasksCountPlural = 'tasks';
  static const String agentLabel = 'Agent';
  static const String noteBodyHint = 'Write in Markdown...';
  static const String noteTitleRequired = 'Enter a note title.';
  static const String saveFailed = 'Could not save changes.';
  static const String externalLinkCopied = 'Link copied';
  static const String settingsTitle = 'Settings';
  static const String settingsAccountSection = 'Account';
  static const String settingsAppearanceSection = 'Appearance';
  static const String settingsThemeSystem = 'System';
  static const String settingsThemeLight = 'Light';
  static const String settingsThemeDark = 'Dark';
  static const String settingsSwipeSection = 'Swipe actions';
  static const String settingsProjectSwipeRight = 'Project swipe right';
  static const String settingsProjectSwipeLeft = 'Project swipe left';
  static const String settingsNoteSwipeRight = 'Note swipe right';
  static const String settingsNoteSwipeLeft = 'Note swipe left';
  static const String swipeActionNone = 'None';
  static const String settingsApiKeysSection = 'Agent API keys';
  static const String settingsApiKeysDescription =
      'Create scoped keys so AI agents can connect to MCP.';
  static const String createApiKey = 'Create API key';
  static const String apiKeyNameLabel = 'Key name';
  static const String apiKeyNameHint = 'Claude Desktop or Cursor';
  static const String apiKeyNameRequired = 'Enter a key name.';
  static const String apiKeyCreatedTitle = 'API key created';
  static const String apiKeyCreatedWarning =
      'Copy this key now. It will not be shown again.';
  static const String copyApiKey = 'Copy key';
  static const String apiKeyCopied = 'API key copied';
  static const String revokeApiKey = 'Revoke key';
  static const String revokeApiKeyConfirmTitle = 'Revoke API key?';
  static const String revokeApiKeyConfirmBody =
      'Agents using this key will lose access immediately.';
  static const String apiKeyRevoked = 'API key revoked';
  static const String emptyApiKeysTitle = 'No API keys yet';
  static const String emptyApiKeysBody =
      'Create a key to connect Claude, Cursor, or another MCP agent.';
  static const String errorLoadApiKeys = 'Could not load API keys right now.';
  static const String apiKeyExpiresLabel = 'Expires';
  static const String apiKeyNoExpiryLabel = 'No expiry';
  static const String apiKeyDisabledLabel = 'Disabled';
  static const String doneLabel = 'Done';
  static const String offlineSessionLabel = 'Offline session';
  static const String apiKeyScopeReadOnly = 'Read only';
  static const String apiKeyScopeReadWrite = 'Read and write';
  static const String apiKeyProjectsLabel = 'Project access';
  static const String apiKeyAllProjects = 'All projects';
  static const String apiKeyProjectsSelectedSuffix = 'projects';
  static const String apiKeyProjectSingular = 'project';
  static const String settingsConnectedAppsSection = 'Connected apps';
  static const String settingsConnectedAppsDescription =
      'AI assistants connected through OAuth.';
  static const String emptyConnectedAppsTitle = 'No connected apps';
  static const String emptyConnectedAppsBody =
      'Apps you authorize with OAuth appear here.';
  static const String errorLoadConnectedApps =
      'Could not load connected apps right now.';
  static const String revokeConnection = 'Revoke';
  static const String revokeConnectionConfirmTitle = 'Revoke app access?';
  static const String revokeConnectionConfirmBody =
      'This app will lose access to your workspace immediately.';
  static const String connectionRevoked = 'App access revoked';
  static const String oauthScopeReadOnly = 'Read only';
  static const String oauthScopeReadWrite = 'Read and write';
  static const String agentActivityTitle = 'Agent activity';
  static const String agentActivitySubtitle =
      'Review and revert changes made by AI agents.';
  static const String emptyAgentActivityTitle = 'No agent activity yet';
  static const String emptyAgentActivityBody =
      'Changes made by MCP agents appear here with one-tap revert.';
  static const String errorLoadAgentActivity =
      'Could not load agent activity right now.';
  static const String agentActivityRevert = 'Revert';
  static const String agentActivityReverted = 'Reverted';
  static const String agentActivityRevertConfirmTitle = 'Revert agent change?';
  static const String agentActivityRevertConfirmBody =
      'This restores the previous state or removes the created item.';
  static const String agentActivityRevertSuccess = 'Change reverted';
  static const String agentActionCreateProject = 'Created project';
  static const String agentActionUpdateProject = 'Updated project';
  static const String agentActionDeleteProject = 'Deleted project';
  static const String agentActionCreateTask = 'Created task';
  static const String agentActionUpdateTask = 'Updated task';
  static const String agentActionMoveTask = 'Moved task';
  static const String agentActionDuplicateTask = 'Duplicated task';
  static const String agentActionReorderTasks = 'Reordered tasks';
  static const String agentActionDeleteTask = 'Deleted task';
  static const String agentActionCreateNote = 'Created note';
  static const String agentActionUpdateNote = 'Updated note';
  static const String agentActionAppendNote = 'Appended to note';
  static const String agentActionMoveNote = 'Moved note';
  static const String agentActionRestoreNoteRevision = 'Restored note version';
  static const String agentActionDeleteNote = 'Deleted note';
  static const String agentActionLinkTaskNote = 'Linked task and note';
  static const String agentActionUnlinkTaskNote = 'Unlinked task and note';
  static const String searchTitle = 'Search';
  static const String searchGlobalHint = 'Search tasks and notes...';
  static const String emptySearchTitle = 'Search your workspace';
  static const String emptySearchBody =
      'Find tasks and notes across all active projects.';
  static const String noSearchResultsTitle = 'No matches found';
  static const String noSearchResultsBody =
      'Try a different keyword or filter.';
  static const String errorLoadSearch = 'Could not search right now.';
  static const String trashTitle = 'Trash';
  static const String trashRestore = 'Restore';
  static const String trashRestored = 'Item restored';
  static const String emptyTrashTitle = 'Trash is empty';
  static const String emptyTrashBody =
      'Deleted projects, tasks, and notes appear here.';
  static const String errorLoadTrash = 'Could not load Trash right now.';
  static const String noteRevisionsTitle = 'Version history';
  static const String noteRevisionRestore = 'Restore version';
  static const String noteRevisionRestored = 'Version restored';
  static const String emptyRevisionsTitle = 'No previous versions';
  static const String emptyRevisionsBody =
      'Edits and appends save snapshots automatically.';
  static const String errorLoadRevisions =
      'Could not load version history right now.';
  static const String settingsDataSection = 'Data and privacy';
  static const String exportDataTitle = 'Export data (.zip)';
  static const String exportDataSuccess = 'Export saved';
  static const String exportEmptyArchiveError =
      'Export returned an empty archive.';
  static const String trashRestoreConfirmTitle = 'Restore item?';
  static const String trashRestoreConfirmBody =
      'This item will move back to its project.';
  static const String deleteAccountTitle = 'Delete account';
  static const String deleteAccountConfirmTitle = 'Delete account permanently?';
  static const String deleteAccountConfirmBody =
      'This deletes all projects, tasks, notes, and API keys. Type DELETE MY ACCOUNT to confirm.';
  static const String deleteAccountConfirmPhrase = 'DELETE MY ACCOUNT';
  static const String deleteAccountHint = 'Type DELETE MY ACCOUNT';
  static const String homeInProgressTitle = 'In progress';
  static const String homeRecentNotesTitle = 'Recent notes';
  static const String homeRecentAgentActivityTitle = 'Recent agent activity';
  static const String seeAll = 'See all';
  static const String searchFilterTasks = 'Tasks';
  static const String searchFilterNotes = 'Notes';
  static const String statsActiveLabel = 'Active';
  static const String statsProjectsLabel = 'Projects';
  static const String statsNotesLabel = 'Notes';
  static const String addSubtasksAction = 'Add subtasks';
  static const String copyAsMarkdown = 'Copy as Markdown';
  static const String shareAsText = 'Share as text';
  static const String taskCopiedMarkdown = 'Copied as Markdown';
  static const String quickSwitcherTitle = 'Quick switcher';
  static const String quickSwitcherHint = 'Jump to a project, task, or note...';
  static const String recentlyOpenedTitle = 'Recently opened';
  static const String quickSwitcherEmpty = 'No matching items found.';
  static const String selectTasks = 'Select';
  static const String selectAll = 'Select all';
  static const String selectedSuffix = 'selected';
  static const String bulkMove = 'Move';
  static const String bulkStatus = 'Status';
  static const String bulkDeleteConfirmTitle = 'Delete selected tasks?';
  static const String bulkDeleteConfirmBody =
      'Selected tasks move to Trash and can be restored later.';
  static const String bulkDeletedToast = 'Tasks moved to Trash';
  static const String collapseDone = 'Collapse done';
  static const String expandDone = 'Show done';
  static const String archiveAllDone = 'Archive all done';
  static const String archiveAllDoneConfirmTitle = 'Archive all done tasks?';
  static const String archiveAllDoneConfirmBody =
      'Completed tasks in this project move to Trash and can be restored later.';
  static const String archivedDoneToast = 'Completed tasks archived';
  static const String saveAndAddAnother = 'Save and add another';
  static const String noteOutlineTitle = 'Outline';
  static const String noteOutlineEmpty = 'Add headings to see an outline.';
  static const String noteTemplateLabel = 'Template';
  static const String noteTemplateBlank = 'Blank';
  static const String noteTemplateLecture = 'Lecture notes';
  static const String noteTemplateDecision = 'Technical decision';
  static const String noteTemplateMeeting = 'Meeting notes';
  static const String shortcutMatchedPrefix = 'Project:';
  static const String insertImage = 'Insert image';
  static const String uploadingImage = 'Uploading image...';
  static const String imageUploadFailed = 'Could not upload image.';
  static const String imageTooLarge = 'Image must be 5 MB or smaller.';
  static const String settingsCodeLigaturesTitle = 'Code ligatures';
  static const String settingsCodeLigaturesSubtitle = '-> => != ===';
  static const String codeCopied = 'Code copied';
  static const String copyCodeLabel = 'Copy code';
  static const String plainCodeLabel = 'Code';
  static const String calloutNoteLabel = 'Note';
  static const String calloutTipLabel = 'Tip';
  static const String calloutImportantLabel = 'Important';
  static const String calloutWarningLabel = 'Warning';
  static const String calloutCautionLabel = 'Caution';
  static const String closeImageViewerLabel = 'Close image viewer';
  static const String settingsCodeThemeTitle = 'Code theme';
  static const String codeThemeAppDefault = 'App theme';
  static const String codeThemeOneDark = 'One Dark';
  static const String codeThemeGithubDark = 'GitHub Dark';
  static const String codeThemeGithubLight = 'GitHub Light';
  static const String codeThemeCatppuccinMocha = 'Catppuccin Mocha';
  static const String codeThemeCatppuccinLatte = 'Catppuccin Latte';
  static const String appUpdatesSection = 'App updates';
  static const String appVersionLabel = 'Version';
  static const String checkForUpdates = 'Check for updates';
  static const String checkingForUpdates = 'Checking for updates...';
  static const String includeBetaReleases = 'Include beta releases';
  static const String includeBetaReleasesSubtitle =
      'Get early pre-release builds from GitHub.';
  static const String updateAvailableTitle = 'Update available';
  static const String appUpToDate = 'You are on the latest version.';
  static const String downloadAndInstall = 'Download and install';
  static const String downloadingUpdate = 'Downloading update...';
  static const String installingUpdate = 'Opening installer...';
  static const String installPermissionTitle = 'Allow app installs';
  static const String installPermissionBody =
      'Enable Install unknown apps for Not in Android settings, then try again.';
  static const String openAndroidSettings = 'Open settings';
  static const String updateChecksumFailed =
      'Downloaded file failed integrity verification.';
  static const String updateCheckFailed =
      'Could not check for updates right now.';
  static const String updateDownloadFailed = 'Could not download the update.';
  static const String later = 'Later';

  static const List<String> allValues = [
    appName,
    signInWithGoogle,
    signOut,
    signOutConfirmTitle,
    signOutConfirmBody,
    sessionExpired,
    signInCancelled,
    signInFailed,
    welcomeSlide1Title,
    welcomeSlide1Body,
    welcomeSlide2Title,
    welcomeSlide2Body,
    welcomeSlide3Title,
    welcomeSlide3Body,
    welcomeSignInHint,
    welcomeSlideIndicator,
    welcomePreviewDiagramLabel,
    welcomePreviewMcpLabel,
    welcomePreviewAgentTaskLabel,
    emptyActiveBody,
    emptyNotesBody,
    offlineBanner,
    pendingChangesLabel,
    syncFailedBanner,
    retry,
    conflictUpdatedElsewhere,
    errorNetwork,
    errorUnauthorized,
    errorForbidden,
    errorNotFound,
    errorConflict,
    errorValidation,
    errorRateLimited,
    errorServer,
    errorUnknown,
    errorLoadProjects,
    generalProjectName,
    generalProtectedError,
    projectArchivedReadOnlyError,
    emptyProjectsTitle,
    emptyProjectsBody,
    createProject,
    statusTodo,
    statusDoing,
    statusDone,
    emptyTasksTitle,
    emptyActiveTitle,
    taskTitleLabel,
    projectLabel,
    emptyNotesTitle,
    noteTitleLabel,
    noteModeRead,
    noteModeEdit,
    noteModeSource,
    quickCapture,
    addTask,
    cancel,
    save,
    delete,
    archive,
    unarchive,
    undo,
    searchHint,
    clearSearchLabel,
    navProjects,
    navActive,
    navNotes,
    quickAddLabel,
    taskTitleHint,
    taskTitleRequired,
    quickCaptureProjectHelper,
    taskCreated,
    projectNameLabel,
    projectNameHint,
    projectNameRequired,
    renameProject,
    pin,
    unpin,
    projectActionsLabel,
    projectArchived,
    projectUnarchived,
    projectDeleted,
    deleteProjectConfirmTitle,
    deleteProjectConfirmBody,
    filterAll,
    filterPinned,
    filterArchived,
    noMatchingProjectsTitle,
    noMatchingProjectsBody,
    clearFilters,
    boardComingSoon,
    pinnedLabel,
    contextLabel,
    setAsProjectContext,
    removeProjectContext,
    archivedLabel,
    viewArchived,
    onlyArchivedProjectsBody,
    advanceStatus,
    moveBackStatus,
    reorderTaskLabel,
    reorderSubtaskLabel,
    movedToStatus,
    moveToProject,
    taskMoved,
    duplicate,
    taskDuplicated,
    taskDeleted,
    deleteTaskConfirmTitle,
    deleteTaskConfirmBody,
    descriptionLabel,
    descriptionHint,
    subtasksLabel,
    addSubtaskHint,
    addSubtask,
    linkedNotesLabel,
    linkedNotesPlaceholder,
    taskActionsLabel,
    noOtherProjects,
    notesCountSingular,
    notesCountPlural,
    emptyColumnBody,
    projectNotFound,
    removeSubtaskLabel,
    moveClearsLinksWarning,
    savingLabel,
    savedLabel,
    draftRestoredLabel,
    taskDetailsTitle,
    filterHuman,
    filterAgent,
    noMatchingTasksTitle,
    noMatchingTasksBody,
    errorLoadTasks,
    openProjectBoardLabel,
    createNote,
    newNote,
    untitledNote,
    noteCreated,
    noteMoved,
    noteDeleted,
    noteActionsLabel,
    moveNoteClearsLinksWarning,
    deleteNoteConfirmTitle,
    deleteNoteConfirmBody,
    copyMarkdown,
    markdownCopied,
    exportMarkdown,
    markdownExported,
    filterWithDiagrams,
    noMatchingNotesTitle,
    noMatchingNotesBody,
    errorLoadNotes,
    diagramRenderError,
    diagramShowCode,
    diagramBadgeLabel,
    diagramTemplateFlowchart,
    diagramTemplateEr,
    diagramTemplateClass,
    diagramTemplateSequence,
    insertDiagram,
    linkedTasksLabel,
    linkTask,
    linkNote,
    unlink,
    createLinkedNote,
    noLinkedTasks,
    noLinkedNotes,
    selectTaskToLink,
    selectNoteToLink,
    tabBoard,
    tabNotes,
    openNoteLabel,
    noteNotFound,
    wikiLinkNotFound,
    quickCaptureTypeTask,
    quickCaptureTypeNote,
    toolbarHeading,
    toolbarBold,
    toolbarItalic,
    toolbarStrike,
    toolbarBulletList,
    toolbarChecklist,
    toolbarLink,
    toolbarCode,
    toolbarQuote,
    toolbarTable,
    toolbarWikiLink,
    tasksCountSingular,
    tasksCountPlural,
    agentLabel,
    noteBodyHint,
    noteTitleRequired,
    saveFailed,
    externalLinkCopied,
    settingsTitle,
    settingsAccountSection,
    settingsAppearanceSection,
    settingsThemeSystem,
    settingsThemeLight,
    settingsThemeDark,
    settingsSwipeSection,
    settingsProjectSwipeRight,
    settingsProjectSwipeLeft,
    settingsNoteSwipeRight,
    settingsNoteSwipeLeft,
    swipeActionNone,
    settingsApiKeysSection,
    settingsApiKeysDescription,
    createApiKey,
    apiKeyNameLabel,
    apiKeyNameHint,
    apiKeyNameRequired,
    apiKeyCreatedTitle,
    apiKeyCreatedWarning,
    copyApiKey,
    apiKeyCopied,
    revokeApiKey,
    revokeApiKeyConfirmTitle,
    revokeApiKeyConfirmBody,
    apiKeyRevoked,
    emptyApiKeysTitle,
    emptyApiKeysBody,
    errorLoadApiKeys,
    apiKeyExpiresLabel,
    apiKeyNoExpiryLabel,
    apiKeyDisabledLabel,
    doneLabel,
    offlineSessionLabel,
    apiKeyScopeReadOnly,
    apiKeyScopeReadWrite,
    apiKeyProjectsLabel,
    apiKeyAllProjects,
    apiKeyProjectsSelectedSuffix,
    apiKeyProjectSingular,
    settingsConnectedAppsSection,
    settingsConnectedAppsDescription,
    emptyConnectedAppsTitle,
    emptyConnectedAppsBody,
    errorLoadConnectedApps,
    revokeConnection,
    revokeConnectionConfirmTitle,
    revokeConnectionConfirmBody,
    connectionRevoked,
    oauthScopeReadOnly,
    oauthScopeReadWrite,
    agentActivityTitle,
    agentActivitySubtitle,
    emptyAgentActivityTitle,
    emptyAgentActivityBody,
    errorLoadAgentActivity,
    agentActivityRevert,
    agentActivityReverted,
    agentActivityRevertConfirmTitle,
    agentActivityRevertConfirmBody,
    agentActivityRevertSuccess,
    agentActionCreateProject,
    agentActionUpdateProject,
    agentActionDeleteProject,
    agentActionCreateTask,
    agentActionUpdateTask,
    agentActionMoveTask,
    agentActionDuplicateTask,
    agentActionReorderTasks,
    agentActionDeleteTask,
    agentActionCreateNote,
    agentActionUpdateNote,
    agentActionAppendNote,
    agentActionMoveNote,
    agentActionRestoreNoteRevision,
    agentActionDeleteNote,
    agentActionLinkTaskNote,
    agentActionUnlinkTaskNote,
    appUpdatesSection,
    appVersionLabel,
    checkForUpdates,
    checkingForUpdates,
    includeBetaReleases,
    includeBetaReleasesSubtitle,
    updateAvailableTitle,
    appUpToDate,
    downloadAndInstall,
    downloadingUpdate,
    installingUpdate,
    installPermissionTitle,
    installPermissionBody,
    openAndroidSettings,
    updateChecksumFailed,
    updateCheckFailed,
    updateDownloadFailed,
    later,
    searchTitle,
    searchGlobalHint,
    emptySearchTitle,
    emptySearchBody,
    noSearchResultsTitle,
    noSearchResultsBody,
    errorLoadSearch,
    trashTitle,
    trashRestore,
    trashRestored,
    emptyTrashTitle,
    emptyTrashBody,
    errorLoadTrash,
    noteRevisionsTitle,
    noteRevisionRestore,
    noteRevisionRestored,
    emptyRevisionsTitle,
    emptyRevisionsBody,
    errorLoadRevisions,
    settingsDataSection,
    exportDataTitle,
    exportDataSuccess,
    exportEmptyArchiveError,
    trashRestoreConfirmTitle,
    trashRestoreConfirmBody,
    deleteAccountTitle,
    deleteAccountConfirmTitle,
    deleteAccountConfirmBody,
    deleteAccountConfirmPhrase,
    deleteAccountHint,
    navHome,
    homeInProgressTitle,
    homeRecentNotesTitle,
    homeRecentAgentActivityTitle,
    seeAll,
    searchFilterTasks,
    searchFilterNotes,
    statsActiveLabel,
    statsProjectsLabel,
    statsNotesLabel,
    addSubtasksAction,
    copyAsMarkdown,
    shareAsText,
    taskCopiedMarkdown,
    quickSwitcherTitle,
    quickSwitcherHint,
    recentlyOpenedTitle,
    quickSwitcherEmpty,
    selectTasks,
    selectAll,
    selectedSuffix,
    bulkMove,
    bulkStatus,
    bulkDeleteConfirmTitle,
    bulkDeleteConfirmBody,
    bulkDeletedToast,
    collapseDone,
    expandDone,
    archiveAllDone,
    archiveAllDoneConfirmTitle,
    archiveAllDoneConfirmBody,
    archivedDoneToast,
    saveAndAddAnother,
    noteOutlineTitle,
    noteOutlineEmpty,
    noteTemplateLabel,
    noteTemplateBlank,
    noteTemplateLecture,
    noteTemplateDecision,
    noteTemplateMeeting,
    shortcutMatchedPrefix,
    insertImage,
    uploadingImage,
    imageUploadFailed,
    imageTooLarge,
  ];
}
