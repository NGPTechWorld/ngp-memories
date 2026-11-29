/// Translation keys. The texts live in `assets/lang/ar.json` and `en.json`; a test checks both
/// files have exactly these keys.
abstract final class StringManager {
  static const appTitle = 'app_title';

  static const navHome = 'nav_home';
  static const navDevices = 'nav_devices';
  static const navSettings = 'nav_settings';

  static const actionRetry = 'action_retry';
  static const actionOpenFolder = 'action_open_folder';
  static const actionChooseFolder = 'action_choose_folder';
  static const actionSave = 'action_save';
  static const actionCancel = 'action_cancel';
  static const actionRemove = 'action_remove';
  static const actionNewCode = 'action_new_code';
  static const actionStart = 'action_start';
  static const actionChangeFolder = 'action_change_folder';
  static const actionGotIt = 'action_got_it';
  static const loading = 'loading';

  static const errorGeneric = 'error_generic';
  static const errorIndexCorrupt = 'error_index_corrupt';
  static const errorIndexCorruptFile = 'error_index_corrupt_file';
  static const errorCertificateUnreadable = 'error_certificate_unreadable';
  static const errorLibraryUnavailable = 'error_library_unavailable';
  static const errorServerStart = 'error_server_start';
  static const errorServerNotRunning = 'error_server_not_running';
  static const errorSettings = 'error_settings';
  static const errorOpenFolder = 'error_open_folder';
  static const errorPortInvalid = 'error_port_invalid';
  static const errorNameEmpty = 'error_name_empty';
  static const errorFolderEmpty = 'error_folder_empty';
  static const alreadyRunningTitle = 'already_running_title';
  static const alreadyRunningBody = 'already_running_body';

  static const firstRunTitle = 'first_run_title';
  static const firstRunBody = 'first_run_body';
  static const fieldLibraryFolder = 'field_library_folder';
  static const fieldLaptopName = 'field_laptop_name';
  static const fieldLaptopNameHint = 'field_laptop_name_hint';
  static const fieldPort = 'field_port';
  static const fieldPortHint = 'field_port_hint';

  static const pairTitle = 'pair_title';
  static const pairBody = 'pair_body';
  static const pairExpiresIn = 'pair_expires_in';
  static const pairExpired = 'pair_expired';
  static const pairNetwork = 'pair_network';
  static const pairNoNetwork = 'pair_no_network';
  static const pairSingleUse = 'pair_single_use';

  static const statusTitle = 'status_title';
  static const statusRunning = 'status_running';
  static const statusStopped = 'status_stopped';
  static const statusPort = 'status_port';
  static const statusPortFellBack = 'status_port_fell_back';
  static const statusLibrary = 'status_library';
  static const statusNotAdvertising = 'status_not_advertising';
  static const certRegenerated = 'cert_regenerated';

  static const coverageTitle = 'coverage_title';
  static const coverageAllSafe = 'coverage_all_safe';
  static const coverageAllShared = 'coverage_all_shared';
  static const coveragePermissionLimited = 'coverage_permission_limited';
  static const coverageNothingShared = 'coverage_nothing_shared';
  static const coverageThrough = 'coverage_through';
  static const coverageNone = 'coverage_none';
  static const coverageWaitingInventory = 'coverage_waiting_inventory';
  static const coverageFrom = 'coverage_from';
  static const coverageBasis = 'coverage_basis';
  static const remainingPhotos = 'remaining_photos';
  static const remainingVideos = 'remaining_videos';
  static const chipVerified = 'chip_verified';
  static const chipCopying = 'chip_copying';
  static const chipPending = 'chip_pending';
  static const chipError = 'chip_error';
  static const progressBatch = 'progress_batch';
  static const progressCorrupt = 'progress_corrupt';
  static const progressCurrent = 'progress_current';
  static const progressChunks = 'progress_chunks';
  static const lastSeen = 'last_seen';
  static const lastSeenNever = 'last_seen_never';
  static const lastInventory = 'last_inventory';
  static const progressLastEvent = 'progress_last_event';

  static const dayToday = 'day_today';
  static const dayYesterday = 'day_yesterday';
  static const dayTodayAt = 'day_today_at';
  static const dayYesterdayAt = 'day_yesterday_at';

  /// `weekday_1` (Monday) … `weekday_7` (Sunday), as [DateTime.weekday].
  static String weekday(int weekday) => 'weekday_$weekday';

  /// `month_1` … `month_12`.
  static String month(int month) => 'month_$month';

  static const devicesTitle = 'devices_title';
  static const devicesEmpty = 'devices_empty';
  static const platformAndroid = 'platform_android';
  static const platformIos = 'platform_ios';
  static const removeTitle = 'remove_title';
  static const removeBody = 'remove_body';
  static const removeDone = 'remove_done';

  static const settingsTitle = 'settings_title';
  static const settingsStartWithSystem = 'settings_start_with_system';
  static const settingsStartWithSystemNote = 'settings_start_with_system_note';
  static const settingsStartupFailed = 'settings_startup_failed';
  static const settingsStartupInWindows = 'settings_startup_in_windows';
  static const settingsStartupOpen = 'settings_startup_open';
  static const settingsLanguage = 'settings_language';
  static const languageArabic = 'language_arabic';
  static const languageEnglish = 'language_english';
  static const settingsSaved = 'settings_saved';
  static const settingsRestartNote = 'settings_restart_note';
  static const settingsFolderWarning = 'settings_folder_warning';
  static const settingsRollbackFailed = 'settings_rollback_failed';

  static const trayOpen = 'tray_open';
  static const trayQuit = 'tray_quit';

  // Gallery.
  static const navGallery = 'nav_gallery';
  static const galleryTitle = 'gallery_title';
  static const galleryBody = 'gallery_body';
  static const galleryChooseDevice = 'gallery_choose_device';
  static const galleryRemovedDevice = 'gallery_removed_device';
  static const galleryByMonth = 'gallery_by_month';
  static const galleryByAlbum = 'gallery_by_album';
  static const galleryAllFiles = 'gallery_all_files';
  static const galleryNoAlbum = 'gallery_no_album';
  static const galleryCount = 'gallery_count';
  static const gallerySearchHint = 'gallery_search_hint';
  static const galleryFilterAll = 'gallery_filter_all';
  static const galleryFilterPhotos = 'gallery_filter_photos';
  static const galleryFilterVideos = 'gallery_filter_videos';
  static const galleryEmpty = 'gallery_empty';
  static const galleryNoResults = 'gallery_no_results';
  static const galleryVideoNote = 'gallery_video_note';
  static const galleryFileMissing = 'gallery_file_missing';
  static const galleryPosition = 'gallery_position';
  static const actionBack = 'action_back';
  static const actionRefresh = 'action_refresh';
  static const actionClose = 'action_close';
  static const actionPrevious = 'action_previous';
  static const actionNext = 'action_next';
  static const actionOpenDefault = 'action_open_default';
  static const actionShowInFolder = 'action_show_in_folder';
  static const errorOpenFile = 'error_open_file';
  static const sizeKb = 'size_kb';
  static const sizeMb = 'size_mb';
  static const sizeGb = 'size_gb';

  // About and legal.
  static const settingsAbout = 'settings_about';
  static const legalPrivacy = 'legal_privacy';
  static const legalTerms = 'legal_terms';
  static const legalUnavailable = 'legal_unavailable';
  static const aboutVersion = 'about_version';
  static const aboutContact = 'about_contact';
}
