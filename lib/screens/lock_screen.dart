import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/security_service.dart';

class LockScreen extends StatefulWidget {
  final String expectedPin;
  final bool biometricEnabled;
  final AppStrings strings;
  final VoidCallback onUnlocked;

  const LockScreen({
    super.key,
    required this.expectedPin,
    required this.biometricEnabled,
    required this.strings,
    required this.onUnlocked,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _entered = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.biometricEnabled) {
      Future.delayed(const Duration(milliseconds: 300), _tryBiometric);
    }
  }

  Future<void> _tryBiometric() async {
    final ok = await SecurityService.authenticateBiometric(widget.strings.unlockBiometric);
    if (ok && mounted) {
      widget.onUnlocked();
    }
  }

  void _onDigit(String d) {
    if (_entered.length >= 6) return;
    setState(() {
      _entered += d;
      _error = null;
    });
    if (_entered == widget.expectedPin) {
      widget.onUnlocked();
    } else if (_entered.length >= widget.expectedPin.length) {
      setState(() {
        _error = widget.strings.wrongPin;
        _entered = '';
      });
    }
  }

  void _onBackspace() {
    if (_entered.isEmpty) return;
    setState(() {
      _entered = _entered.substring(0, _entered.length - 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.lock_rounded, size: 64, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(widget.strings.appName, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(widget.strings.enterPin, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(widget.expectedPin.length, (i) {
                  final filled = i < _entered.length;
                  return Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    width: 16,
                    height: 16,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: filled ? theme.colorScheme.primary : theme.colorScheme.outlineVariant,
                    ),
                  );
                }),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error, fontWeight: FontWeight.bold)),
              ],
              const SizedBox(height: 32),
              Directionality(
                textDirection: TextDirection.ltr,
                child: Column(
                  children: [
                    for (final row in [
                      ['1', '2', '3'],
                      ['4', '5', '6'],
                      ['7', '8', '9'],
                    ])
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: row.map((d) => _numButton(d)).toList(),
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        widget.biometricEnabled
                            ? _actionButton(Icons.fingerprint, _tryBiometric)
                            : const SizedBox(width: 84, height: 72),
                        _numButton('0'),
                        _actionButton(Icons.backspace_outlined, _onBackspace),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _numButton(String digit) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: SizedBox(
        width: 68,
        height: 68,
        child: FilledButton.tonal(
          onPressed: () => _onDigit(digit),
          style: FilledButton.styleFrom(shape: const CircleBorder()),
          child: Text(digit, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Widget _actionButton(IconData icon, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: SizedBox(
        width: 68,
        height: 68,
        child: IconButton(
          onPressed: onTap,
          icon: Icon(icon, size: 28),
        ),
      ),
    );
  }
}
