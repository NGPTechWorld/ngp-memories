import 'package:memories_core/memories_core.dart';

/// A client whose downloads are scripted; every other call is unsupported.
class ScriptedClient implements MemoriesClient {
  ScriptedClient(this.onDownload);

  final Future<Stream<List<int>>> Function(String sha256, int fromByte)
  onDownload;
  int calls = 0;

  @override
  Future<Stream<List<int>>> downloadContent(String sha256, {int fromByte = 0}) {
    calls++;
    return onDownload(sha256, fromByte);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
