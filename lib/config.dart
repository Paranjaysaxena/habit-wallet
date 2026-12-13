/// Build-time feature flags.
///
/// Google Drive backup is off by default. Turn it on for a build with:
///   flutter build apk --release --dart-define=DRIVE_ENABLED=true
/// (the GitHub workflow reads the DRIVE_ENABLED repository variable).
const bool kDriveEnabled = bool.fromEnvironment('DRIVE_ENABLED', defaultValue: false);
