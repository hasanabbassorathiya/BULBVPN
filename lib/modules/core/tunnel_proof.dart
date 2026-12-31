import 'dart:async';

/// What the first HTTP answer through a fresh tunnel proved.
class TunnelProof {
  /// Bytes received by the winning probe. Zero means neither probe answered.
  /// A negative value means the bulk probe host itself returned an error.
  final int bytes;

  /// True when a small lookup answered before the bulk download finished.
  final bool smallLookup;

  const TunnelProof(this.bytes, {this.smallLookup = false});
}

/// Returns as soon as either probe proves the tunnel forwards bytes.
///
/// Both probes start together. A positive result from [bulk] or [small] wins
/// at once, so a working relay is not held at "checking" while a slow bulk
/// host runs out its full deadline. A negative bulk result is a probe-host
/// error, not a dead tunnel, so it also decides at once. Only when both
/// probes return zero is the tunnel judged empty.
Future<TunnelProof> firstTunnelProof({
  required Future<int> bulk,
  required Future<int> small,
}) {
  final done = Completer<TunnelProof>();
  var bulkDone = false;
  var smallDone = false;

  void finish(TunnelProof proof) {
    if (!done.isCompleted) done.complete(proof);
  }

  void maybeEmpty() {
    if (bulkDone && smallDone) finish(const TunnelProof(0));
  }

  bulk.then(
    (bytes) {
      bulkDone = true;
      if (bytes > 0) {
        finish(TunnelProof(bytes));
        return;
      }
      if (bytes < 0) {
        finish(TunnelProof(bytes));
        return;
      }
      maybeEmpty();
    },
    onError: (_) {
      bulkDone = true;
      maybeEmpty();
    },
  );
  small.then(
    (bytes) {
      smallDone = true;
      if (bytes > 0) {
        finish(TunnelProof(bytes, smallLookup: true));
        return;
      }
      maybeEmpty();
    },
    onError: (_) {
      smallDone = true;
      maybeEmpty();
    },
  );
  return done.future;
}

/// Returns the first positive byte count from [probes], or zero when every
/// probe fails or reports nothing.
///
/// A positive answer wins at once and the other probes are not awaited: one
/// slow host must not hold a working tunnel at "checking" until it times out.
Future<int> firstPositiveBytes(Iterable<Future<int>> probes) {
  final done = Completer<int>();
  var pending = 0;
  for (final probe in probes) {
    pending++;
    probe.then(
      (bytes) {
        if (bytes > 0) {
          if (!done.isCompleted) done.complete(bytes);
          return;
        }
        pending--;
        if (pending == 0 && !done.isCompleted) done.complete(0);
      },
      onError: (_) {
        pending--;
        if (pending == 0 && !done.isCompleted) done.complete(0);
      },
    );
  }
  if (pending == 0 && !done.isCompleted) done.complete(0);
  return done.future;
}
