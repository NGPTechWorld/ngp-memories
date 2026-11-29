/// Bytes per upload request. Big enough to keep overhead low on Wi-Fi, small enough that a cut
/// connection loses little work.
const int kChunkSize = 4 * 1024 * 1024;

const String kApiPrefix = '/v1';
