enum LogLevel { info, warn, error }

extension LogLevelLabel on LogLevel {
  String get label {
    switch (this) {
      case LogLevel.info:
        return '信息';
      case LogLevel.warn:
        return '警告';
      case LogLevel.error:
        return '错误';
    }
  }

  String get code {
    switch (this) {
      case LogLevel.info:
        return 'INFO';
      case LogLevel.warn:
        return 'WARN';
      case LogLevel.error:
        return 'ERROR';
    }
  }

  static LogLevel parse(String raw) {
    switch (raw.toUpperCase()) {
      case 'WARN':
      case 'WARNING':
        return LogLevel.warn;
      case 'ERROR':
        return LogLevel.error;
      default:
        return LogLevel.info;
    }
  }
}
