/// A tiny FIFO mutex: actions run one at a time, in the order they were queued.
class AsyncLock {
  Future<void> _tail = Future<void>.value();
  int _waiting = 0;

  /// True while an action is running or queued.
  bool get isBusy => _waiting > 0;

  Future<T> synchronized<T>(Future<T> Function() action) {
    _waiting++;
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _) {}).whenComplete(() {
      _waiting--;
    });
    return result;
  }
}
