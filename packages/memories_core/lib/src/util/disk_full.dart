import 'dart:io';

/// True for "no space left on device": 28 on Linux, macOS, Android and iOS; 39 and 112 on Windows.
bool isDiskFullError(FileSystemException error) {
  final code = error.osError?.errorCode;
  return code == 28 /* ENOSPC */ ||
      code == 39 /* ERROR_HANDLE_DISK_FULL */ ||
      code == 112 /* ERROR_DISK_FULL */;
}
