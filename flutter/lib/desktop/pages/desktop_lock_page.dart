import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:window_manager/window_manager.dart';

// Local option key where the (hashed) dashboard password is stored.
const String kDashboardLockHashKey = 'dashboard-lock-hash';

String _hashPassword(String s) =>
    sha256.convert(utf8.encode('dashlock::$s')).toString();

/// Wraps the real dashboard with an honest info page that is locked behind a
/// password. The page plainly states that this is a remote-desktop tool and
/// that the computer can be accessed remotely by its owner. Entering the
/// password opens the dashboard; closing or backgrounding the window locks it
/// again so the password is required next time.
class DashboardLockGate extends StatefulWidget {
  final Widget child;
  const DashboardLockGate({Key? key, required this.child}) : super(key: key);

  @override
  State<DashboardLockGate> createState() => _DashboardLockGateState();
}

class _DashboardLockGateState extends State<DashboardLockGate>
    with WindowListener {
  bool _unlocked = false;
  final _controller = TextEditingController();
  String _error = '';

  @override
  void initState() {
    super.initState();
    windowManager.addListener(this);
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    _controller.dispose();
    super.dispose();
  }

  void _lock() {
    if (mounted && _unlocked) {
      setState(() {
        _unlocked = false;
        _controller.clear();
        _error = '';
      });
    }
  }

  // Re-lock whenever the window goes to the background or is closed.
  @override
  void onWindowMinimize() => _lock();
  @override
  void onWindowHide() => _lock();
  @override
  void onWindowClose() => _lock();

  Future<void> _submit() async {
    final entered = _controller.text;
    if (entered.isEmpty) {
      setState(() => _error = translate('Please enter the password'));
      return;
    }
    final stored = bind.mainGetLocalOption(key: kDashboardLockHashKey);
    if (stored.isEmpty) {
      // First run: the first password entered becomes the dashboard password.
      await bind.mainSetLocalOption(
          key: kDashboardLockHashKey, value: _hashPassword(entered));
      _enter();
    } else if (_hashPassword(entered) == stored) {
      _enter();
    } else {
      setState(() => _error = translate('Wrong Password'));
    }
  }

  void _enter() {
    setState(() {
      _unlocked = true;
      _controller.clear();
      _error = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocked) return widget.child;

    final firstRun =
        bind.mainGetLocalOption(key: kDashboardLockHashKey).isEmpty;
    final appName = bind.mainGetAppNameSync();

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.background,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  appName,
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Text(
                  '$appName is a remote-desktop tool. This computer can be '
                  'viewed and controlled remotely over the internet by its '
                  'authorized owner, who connects using a password. Its screen, '
                  'keyboard and mouse can be shared with whoever holds that '
                  'password.\n\n'
                  'Enter the dashboard password below to open the control '
                  'panel.',
                  style: const TextStyle(fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _controller,
                  obscureText: true,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: firstRun
                        ? 'Create a dashboard password'
                        : 'Dashboard password',
                    border: const OutlineInputBorder(),
                    errorText: _error.isEmpty ? null : _error,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _submit,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Text(firstRun
                          ? 'Set password and open dashboard'
                          : 'Open dashboard'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
