/// Where the backend lives. Override per build, e.g. for a physical iPhone:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.50:8000
///
/// The default 127.0.0.1 works for an Android phone or emulator after
/// `adb reverse tcp:8000 tcp:8000`, and for the iOS Simulator.
const apiBaseUrl = String.fromEnvironment(
  'API_BASE_URL',
  defaultValue: 'http://127.0.0.1:8000',
);
