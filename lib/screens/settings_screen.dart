import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../l10n/app_strings.dart';
import '../services/file_vault_service.dart';
import '../services/security_service.dart';

class SettingsScreen extends StatefulWidget {
  final AppStrings strings;
  final bool isDarkMode;
  final bool showHiddenFolders;
  final ValueChanged<bool> onThemeChanged;
  final ValueChanged<bool> onLanguageChanged;
  final ValueChanged<bool> onShowHiddenChanged;
  final VoidCallback onDataRestored;

  const SettingsScreen({
    super.key,
    required this.strings,
    required this.isDarkMode,
    required this.showHiddenFolders,
    required this.onThemeChanged,
    required this.onLanguageChanged,
    required this.onShowHiddenChanged,
    required this.onDataRestored,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _currentPin;
  bool _biometricEnabled = false;
  bool _canBiometric = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _loadSecurity();
  }

  Future<void> _loadSecurity() async {
    final pin = await SecurityService.getPin();
    final bio = await SecurityService.isBiometricEnabled();
    final canBio = await SecurityService.canUseBiometrics();
    if (mounted) {
      setState(() {
        _currentPin = pin;
        _biometricEnabled = bio;
        _canBiometric = canBio;
      });
    }
  }

  Future<void> _promptSetPin() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(widget.strings.setPin),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          maxLength: 6,
          obscureText: true,
          decoration: const InputDecoration(hintText: '4 - 6 digits'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(widget.strings.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: Text(widget.strings.save),
          ),
        ],
      ),
    );
    if (result != null && result.length >= 4) {
      await SecurityService.setPin(result);
      await _loadSecurity();
    }
  }

  Future<void> _toggleHiddenFolders(bool wantShow) async {
    if (wantShow && _currentPin != null) {
      final ctrl = TextEditingController();
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(widget.strings.enterPin),
          content: TextField(
            controller: ctrl,
            keyboardType: TextInputType.number,
            obscureText: true,
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(widget.strings.cancel)),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim() == _currentPin),
              child: Text(widget.strings.save),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    widget.onShowHiddenChanged(wantShow);
  }

  Future<void> _exportBackup() async {
    setState(() => _busy = true);
    try {
      await FileVaultService.exportFullBackupZip();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.strings.backupSuccess)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(widget.strings.errorOccurred)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importBackup() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['zip']);
    if (res == null || res.files.single.path == null) return;

    setState(() => _busy = true);
    try {
      final ok = await FileVaultService.importBackupZip(res.files.single.path!);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ok ? widget.strings.restoreSuccess : widget.strings.errorOccurred)),
        );
        if (ok) widget.onDataRestored();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.strings;
    return Scaffold(
      appBar: AppBar(title: Text(s.settings)),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Icon(Icons.shield_rounded, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s.offlineNotice)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(s.security, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.pin_rounded),
                title: Text(s.setPin),
                subtitle: Text(_currentPin == null ? (s.isArabic ? 'غير مفعل' : 'Disabled') : '••••'),
                onTap: _promptSetPin,
                trailing: _currentPin != null
                    ? TextButton(
                        onPressed: () async {
                          await SecurityService.setPin(null);
                          await _loadSecurity();
                        },
                        child: Text(s.removePin),
                      )
                    : null,
              ),
              if (_currentPin != null && _canBiometric)
                SwitchListTile(
                  secondary: const Icon(Icons.fingerprint),
                  title: Text(s.enableBiometric),
                  value: _biometricEnabled,
                  onChanged: (v) async {
                    await SecurityService.setBiometricEnabled(v);
                    setState(() => _biometricEnabled = v);
                  },
                ),
              SwitchListTile(
                secondary: const Icon(Icons.visibility_off_rounded),
                title: Text(s.showHidden),
                value: widget.showHiddenFolders,
                onChanged: _toggleHiddenFolders,
              ),
              const Divider(height: 32),
              Text(s.backupRestore, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.upload_file_rounded),
                title: Text(s.exportBackup),
                onTap: _busy ? null : _exportBackup,
              ),
              ListTile(
                leading: const Icon(Icons.download_for_offline_rounded),
                title: Text(s.importBackup),
                onTap: _busy ? null : _importBackup,
              ),
              const Divider(height: 32),
              Text(s.appearance, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              SwitchListTile(
                secondary: const Icon(Icons.dark_mode_rounded),
                title: Text(s.darkMode),
                value: widget.isDarkMode,
                onChanged: widget.onThemeChanged,
              ),
              SwitchListTile(
                secondary: const Icon(Icons.language_rounded),
                title: Text(s.language),
                subtitle: Text(s.isArabic ? 'العربية' : 'English'),
                value: widget.strings.isArabic,
                onChanged: widget.onLanguageChanged,
              ),
            ],
          ),
          if (_busy)
            Container(
              color: Colors.black45,
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text(s.processing),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
