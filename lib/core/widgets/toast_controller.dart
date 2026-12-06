import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../design/app_motion.dart';

/// Ephemeral toast messages shown above the bottom nav.
final toastProvider = NotifierProvider<ToastNotifier, ToastMessage?>(
  ToastNotifier.new,
);

/// A button on a toast, such as "Undo".
@immutable
class ToastAction {
  const ToastAction({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;
}

@immutable
class ToastMessage {
  const ToastMessage({
    required this.id,
    required this.text,
    required this.duration,
    this.action,
  });

  /// Distinguishes two toasts with the same text.
  final int id;
  final String text;
  final Duration duration;
  final ToastAction? action;
}

class ToastNotifier extends Notifier<ToastMessage?> {
  /// How long a toast with an action stays up, so there is time to use it.
  static const actionDuration = Duration(seconds: 4);

  Timer? _timer;
  VoidCallback? _onExpired;
  var _nextId = 0;

  @override
  ToastMessage? build() {
    // Dropped on dispose: whatever was waiting on expiry simply never runs.
    ref.onDispose(() {
      _timer?.cancel();
      _onExpired = null;
    });
    return null;
  }

  /// Shows [message], replacing any toast on screen.
  ///
  /// [onExpired] runs once the toast goes away without its [action] being
  /// used: when it times out, is replaced, or is cleared. Use it to commit
  /// whatever the action would have undone.
  void show(
    String message, {
    ToastAction? action,
    Duration? duration,
    VoidCallback? onExpired,
  }) {
    _dismiss(expired: true);
    final toast = ToastMessage(
      id: _nextId++,
      text: message,
      action: action,
      duration: duration ?? (action == null ? AppMotion.toast : actionDuration),
    );
    _onExpired = onExpired;
    state = toast;
    _timer = Timer(toast.duration, () {
      if (state?.id == toast.id) {
        _dismiss(expired: true);
      }
    });
  }

  /// Runs the visible toast's action, then hides it without calling its
  /// `onExpired`.
  void runAction() {
    final action = state?.action;
    _dismiss(expired: false);
    action?.onPressed();
  }

  void clear() => _dismiss(expired: true);

  void _dismiss({required bool expired}) {
    _timer?.cancel();
    _timer = null;
    final onExpired = _onExpired;
    _onExpired = null;
    if (state != null) {
      state = null;
    }
    if (expired) {
      onExpired?.call();
    }
  }
}
