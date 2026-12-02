// The iOS simulator reaches the Mac as localhost; an Android emulator needs
// --dart-define=LODE_SERVER=http://10.0.2.2:8000.
const lodeServer = String.fromEnvironment(
  'LODE_SERVER',
  defaultValue: 'http://localhost:8000',
);

const feedPageSize = 10;

// How close to the end of the loaded notes the next page is asked for.
const feedPrefetchDistance = 3;
