/// Keys used with [CacheService].
const kLanguageCode = 'kLanguageCode';
const kBackupMode = 'kBackupMode';
const kScheduleWeekday = 'kScheduleWeekday';
const kScheduleMinuteOfDay = 'kScheduleMinuteOfDay';

/// The two-week "no backup" reminder is on (default) or off.
const kInactivityReminder = 'kInactivityReminder';

/// UTC ISO time of the first launch: the reminder counts from it until a backup completes.
const kFirstLaunchAt = 'kFirstLaunchAt';

/// Album choice for backups: an `AlbumFilterMode` name and a list of album names.
const kAlbumFilterMode = 'kAlbumFilterMode';
const kAlbumFilterAlbums = 'kAlbumFilterAlbums';

/// The first-launch privacy notice was shown and dismissed.
const kPrivacyNoticeSeen = 'kPrivacyNoticeSeen';

/// The system photo permission dialog was shown once in this install (never asked in a loop).
const kGalleryAccessAsked = 'kGalleryAccessAsked';

/// The settings the OS background schedule was last built from.
const kAppliedScheduleSignature = 'kAppliedScheduleSignature';

/// Pairing with the laptop. All of them live in secure storage (see `kSecretKeys`).
const kDeviceId = 'kDeviceId';
const kDeviceToken = 'kDeviceToken';
const kLaptopName = 'kLaptopName';
const kCertSha256 = 'kCertSha256';
const kLaptopHost = 'kLaptopHost';
const kLaptopPort = 'kLaptopPort';
