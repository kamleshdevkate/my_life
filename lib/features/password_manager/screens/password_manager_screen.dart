import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../models/password_entry.dart';
import '../services/password_vault_service.dart';

enum _VaultPage { loading, setup, locked, list, form, details }

class PasswordManagerScreen extends StatefulWidget {
  const PasswordManagerScreen({super.key});

  @override
  State<PasswordManagerScreen> createState() => _PasswordManagerScreenState();
}

class _PasswordManagerScreenState extends State<PasswordManagerScreen>
    with WidgetsBindingObserver {
  final _vault = PasswordVaultService(AppDatabase.instance);
  final _masterController = TextEditingController();
  final _confirmController = TextEditingController();
  final _searchController = TextEditingController();
  final _titleController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _websiteController = TextEditingController();
  final _notesController = TextEditingController();

  _VaultPage _page = _VaultPage.loading;
  bool _vaultExists = false;
  bool _busy = false;
  bool _showPassword = false;
  bool _appIsActive = true;
  String? _error;
  List<PasswordEntry> _entries = [];
  PasswordEntry? _selected;
  String? _copiedPassword;
  Timer? _clipboardTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadVaultState();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (_appIsActive && mounted) setState(() => _appIsActive = false);
      unawaited(_lockVault());
    } else if (state == AppLifecycleState.resumed && !_appIsActive && mounted) {
      setState(() => _appIsActive = true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clipboardTimer?.cancel();
    unawaited(_clearCopiedPassword());
    unawaited(_vault.lock());
    _masterController.dispose();
    _confirmController.dispose();
    _searchController.dispose();
    _titleController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _websiteController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  /// Reads vault setup metadata and selects setup or PIN-unlock UI on entry.
  Future<void> _loadVaultState() async {
    try {
      final exists = await _vault.hasVault();
      if (!mounted) return;
      setState(() {
        _vaultExists = exists;
        _page = exists ? _VaultPage.locked : _VaultPage.setup;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not open the local password vault.';
        _page = _VaultPage.locked;
      });
    }
  }

  /// Validates matching four-digit PIN fields, creates the vault, then loads entries.
  Future<void> _createVault() async {
    final pin = _masterController.text;
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) {
      setState(() => _error = 'Choose exactly 4 numbers for your vault PIN.');
      return;
    }
    if (pin != _confirmController.text) {
      setState(() => _error = 'The two PINs do not match.');
      return;
    }
    await _runBusy(() async {
      await _vault.createVault(pin);
      _masterController.clear();
      _confirmController.clear();
      await _showEntries();
    });
  }

  /// Verifies the entered PIN and decrypts saved entries after the unlock action.
  Future<void> _unlockVault() async {
    if (_masterController.text.isEmpty) {
      setState(() => _error = 'Enter your 4-digit vault PIN.');
      return;
    }
    final pin = _masterController.text;
    await _runBusy(() async {
      await _vault.unlock(pin);
      _masterController.clear();
      await _showEntries();
    });
  }

  /// Wraps an async screen operation with loading/error state and lock checks.
  Future<void> _runBusy(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!_appIsActive && _vault.isUnlocked) await _lockVault();
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = error is PasswordVaultException
              ? error.message
              : 'The operation could not be completed. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Loads decrypted records and switches the vault UI to its list page.
  Future<void> _showEntries() async {
    late final List<PasswordEntry> entries;
    try {
      entries = await _vault.getEntries();
    } catch (_) {
      await _vault.lock();
      _clearSensitiveFields();
      if (mounted) {
        setState(() {
          _entries = [];
          _selected = null;
          _page = _VaultPage.locked;
        });
      }
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _vaultExists = true;
      _selected = null;
      _page = _VaultPage.list;
      _error = null;
    });
  }

  /// Clears decrypted data, clipboard content, and encryption key on lock/background.
  Future<void> _lockVault() async {
    _clipboardTimer?.cancel();
    final clearClipboard = _clearCopiedPassword();
    await _vault.lock();
    _clearSensitiveFields();
    await clearClipboard;
    if (!mounted) return;
    setState(() {
      _entries = [];
      _selected = null;
      _showPassword = false;
      _page = _vaultExists ? _VaultPage.locked : _VaultPage.setup;
      _error = null;
    });
  }

  /// Clears password/PIN form controllers so secrets are not retained in widgets.
  void _clearSensitiveFields() {
    _masterController.clear();
    _confirmController.clear();
    _titleController.clear();
    _usernameController.clear();
    _passwordController.clear();
    _websiteController.clear();
    _notesController.clear();
    _copiedPassword = null;
  }

  /// Clears the clipboard only if it still contains the password MyLife copied.
  Future<void> _clearCopiedPassword() async {
    final copied = _copiedPassword;
    _copiedPassword = null;
    if (copied == null) return;
    try {
      final current = await Clipboard.getData(Clipboard.kTextPlain);
      if (current?.text == copied) {
        await Clipboard.setData(const ClipboardData(text: ''));
      }
    } catch (_) {
      // Clipboard access can be unavailable on some platforms.
    }
  }

  /// Clears the editor and opens the form for a new password record.
  void _openNewEntry() {
    _selected = null;
    _titleController.clear();
    _usernameController.clear();
    _passwordController.clear();
    _websiteController.clear();
    _notesController.clear();
    _showPassword = true;
    setState(() => _page = _VaultPage.form);
  }

  /// Copies the selected entry into form controllers before opening edit mode.
  void _editSelected() {
    final entry = _selected;
    if (entry == null) return;
    _titleController.text = entry.title;
    _usernameController.text = entry.username;
    _passwordController.text = entry.password;
    _websiteController.text = entry.website;
    _notesController.text = entry.notes;
    setState(() {
      _showPassword = true;
      _page = _VaultPage.form;
    });
  }

  /// Validates required fields, encrypts through the service, and refreshes the list.
  Future<void> _saveEntry() async {
    final title = _titleController.text.trim();
    final password = _passwordController.text;
    if (title.isEmpty || password.isEmpty) {
      setState(() => _error = 'A name and password are required.');
      return;
    }
    final current = _selected;
    await _runBusy(() async {
      await _vault.saveEntry(
        id: current?.id,
        createdAt: current?.createdAt,
        title: title,
        username: _usernameController.text,
        password: password,
        website: _websiteController.text,
        notes: _notesController.text,
      );
      _titleController.clear();
      _usernameController.clear();
      _passwordController.clear();
      _websiteController.clear();
      _notesController.clear();
      await _showEntries();
    });
  }

  /// Confirms deletion, removes the selected encrypted record, and reloads entries.
  Future<void> _deleteSelected() async {
    final entry = _selected;
    if (entry == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this password?'),
        content: Text('“${entry.title}” will be removed from this vault.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runBusy(() async {
      await _vault.deleteEntry(entry.id);
      await _showEntries();
    });
  }

  /// Confirms destructive vault reset, then clears its settings and password records.
  Future<void> _resetVault() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Reset password vault?'),
        content: const Text(
          'This permanently deletes the encrypted password entries on this device. '
          'The vault PIN cannot be recovered. Password entries and journal entries encrypted with this PIN will become unreadable. Your MyLife money records will not be deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete vault'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _runBusy(() async {
      await _vault.resetVault();
      _clearSensitiveFields();
      if (!mounted) return;
      setState(() {
        _vaultExists = false;
        _entries = [];
        _page = _VaultPage.setup;
      });
    });
  }

  /// Copies a revealed password temporarily and starts the clipboard-clear timer.
  Future<void> _copyPassword(String password) async {
    await Clipboard.setData(ClipboardData(text: password));
    _clipboardTimer?.cancel();
    _copiedPassword = password;
    _clipboardTimer = Timer(const Duration(seconds: 30), () {
      unawaited(_clearCopiedPassword());
    });
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password copied; clipboard clears in 30 seconds.'),
        ),
      );
    }
  }

  /// Opens password generator controls and fills the password field on acceptance.
  Future<void> _showGenerator() async {
    var length = 20.0;
    final generated = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Generate a password'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${length.round()} characters'),
              Slider(
                min: 12,
                max: 40,
                divisions: 28,
                value: length,
                onChanged: (value) => setDialogState(() => length = value),
              ),
              const Text(
                'Uses uppercase and lowercase letters, numbers, and symbols.',
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(context, _generatePassword(length.round())),
              child: const Text('Use password'),
            ),
          ],
        ),
      ),
    );
    if (generated != null && mounted) {
      setState(() => _passwordController.text = generated);
    }
  }

  /// Builds a random password from the character groups selected in the dialog.
  String _generatePassword(int length) {
    const lower = 'abcdefghijkmnopqrstuvwxyz';
    const upper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    const digits = '23456789';
    const symbols = '!@#\$%^&*()-_=+[]{}:,.?';
    final random = Random.secure();
    final groups = [lower, upper, digits, symbols];
    final chars = <String>[
      for (final group in groups) group[random.nextInt(group.length)],
    ];
    final all = groups.join();
    while (chars.length < length) {
      chars.add(all[random.nextInt(all.length)]);
    }
    for (var index = chars.length - 1; index > 0; index--) {
      final other = random.nextInt(index + 1);
      final value = chars[index];
      chars[index] = chars[other];
      chars[other] = value;
    }
    return chars.join();
  }

  /// Applies the vault search text to decrypted title, username, and website fields.
  List<PasswordEntry> get _visibleEntries {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _entries;
    return _entries.where((entry) {
      return entry.title.toLowerCase().contains(query) ||
          entry.username.toLowerCase().contains(query) ||
          entry.website.toLowerCase().contains(query);
    }).toList();
  }

  String get _appBarTitle => switch (_page) {
    _VaultPage.form => _selected == null ? 'Add password' : 'Edit password',
    _VaultPage.details => _selected?.title ?? 'Password details',
    _ => 'Password Manager',
  };

  /// Renders setup, locked, list, edit, or details UI based on [_page].
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop:
          _page == _VaultPage.list ||
          _page == _VaultPage.locked ||
          _page == _VaultPage.setup ||
          _page == _VaultPage.loading,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          setState(() {
            _error = null;
            _page = _page == _VaultPage.form
                ? (_selected == null ? _VaultPage.list : _VaultPage.details)
                : _VaultPage.list;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_appIsActive ? _appBarTitle : 'MyLife'),
          leading: _page == _VaultPage.details || _page == _VaultPage.form
              ? IconButton(
                  tooltip: 'Back',
                  onPressed: () => setState(() {
                    _error = null;
                    _page = _page == _VaultPage.form
                        ? (_selected == null
                              ? _VaultPage.list
                              : _VaultPage.details)
                        : _VaultPage.list;
                  }),
                  icon: const Icon(Icons.arrow_back_rounded),
                )
              : null,
          actions: [
            if (_appIsActive &&
                (_page == _VaultPage.list || _page == _VaultPage.details))
              IconButton(
                tooltip: 'Lock vault',
                onPressed: _lockVault,
                icon: const Icon(Icons.lock_rounded),
              ),
          ],
        ),
        body: SafeArea(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _buildPage(),
              if (!_appIsActive)
                const ColoredBox(
                  color: AppTheme.background,
                  child: Center(child: Icon(Icons.lock_rounded, size: 42)),
                ),
            ],
          ),
        ),
        floatingActionButton: _page == _VaultPage.list
            ? FloatingActionButton.extended(
                onPressed: _openNewEntry,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add password'),
              )
            : null,
      ),
    );
  }

  Widget _buildPage() => switch (_page) {
    _VaultPage.loading => const Center(child: CircularProgressIndicator()),
    _VaultPage.setup => _buildSetup(),
    _VaultPage.locked => _buildUnlock(),
    _VaultPage.list => _buildList(),
    _VaultPage.form => _buildForm(),
    _VaultPage.details => _buildDetails(),
  };

  Widget _buildSetup() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const _VaultIcon(),
      const SizedBox(height: 22),
      Text(
        'Create your vault',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      const Text(
        'Choose a separate 4-digit numeric PIN for saved credentials. It is not your MyLife sign-in password.',
      ),
      const SizedBox(height: 12),
      const _SecurityNote(
        text: 'Your vault is encrypted on this device. A 4-digit PIN is easier to guess if someone gets a copy of your database or Drive backup. If you forget it, reset will erase the saved password entries.',
      ),
      const SizedBox(height: 22),
      TextField(
        controller: _masterController,
        obscureText: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        maxLength: 4,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(labelText: '4-digit PIN'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _confirmController,
        obscureText: true,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        maxLength: 4,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Confirm 4-digit PIN'),
        onSubmitted: (_) => _busy ? null : _createVault(),
      ),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _busy ? null : _createVault,
        icon: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.lock_open_rounded),
        label: Text(_busy ? 'Creating vault…' : 'Create and unlock'),
      ),
    ],
  );

  Widget _buildUnlock() => ListView(
    padding: const EdgeInsets.all(24),
    children: [
      const _VaultIcon(),
      const SizedBox(height: 22),
      Text(
        'Unlock your vault',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
      const SizedBox(height: 8),
      const Text(
        'Enter your 4-digit PIN. If you already created a vault before this update, use its existing master password.',
      ),
      const SizedBox(height: 22),
      TextField(
        controller: _masterController,
        obscureText: true,
        enableSuggestions: false,
        autocorrect: false,
        decoration: const InputDecoration(labelText: '4-digit PIN'),
        onSubmitted: (_) => _busy ? null : _unlockVault(),
      ),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 18),
      FilledButton.icon(
        onPressed: _busy ? null : _unlockVault,
        icon: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.lock_open_rounded),
        label: Text(_busy ? 'Unlocking…' : 'Unlock'),
      ),
      TextButton(
        onPressed: _busy ? null : _resetVault,
        child: const Text('Forgot PIN? Reset the vault'),
      ),
    ],
  );

  Widget _buildList() {
    final entries = _visibleEntries;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
          child: TextField(
            controller: _searchController,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search titles, usernames, or websites',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() {});
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _ErrorText(_error!),
          ),
        Expanded(
          child: entries.isEmpty
              ? _EmptyVault(hasSearch: _entries.isNotEmpty)
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 96),
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 9),
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 5,
                        ),
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFFFF3E2),
                          foregroundColor: Color(0xFFBA741A),
                          child: Icon(Icons.key_rounded),
                        ),
                        title: Text(
                          entry.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          entry.username.isEmpty
                              ? 'Password saved'
                              : entry.username,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => setState(() {
                          _selected = entry;
                          _showPassword = false;
                          _page = _VaultPage.details;
                        }),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildDetails() {
    final entry = _selected;
    if (entry == null) return const SizedBox.shrink();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _DetailLine(label: 'Username / email', value: entry.username),
                if (entry.website.isNotEmpty)
                  _DetailLine(label: 'Website', value: entry.website),
                const SizedBox(height: 18),
                const Text(
                  'Password',
                  style: TextStyle(color: Color(0xFF737487), fontSize: 12),
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _showPassword ? entry.password : '••••••••••••',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _showPassword
                          ? 'Hide password'
                          : 'Show password',
                      onPressed: () =>
                          setState(() => _showPassword = !_showPassword),
                      icon: Icon(
                        _showPassword
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Copy password',
                      onPressed: () => _copyPassword(entry.password),
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
                if (entry.notes.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  _DetailLine(label: 'Notes', value: entry.notes),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _editSelected,
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit entry'),
        ),
        TextButton.icon(
          onPressed: _deleteSelected,
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text('Delete entry'),
          style: TextButton.styleFrom(foregroundColor: AppTheme.red),
        ),
      ],
    );
  }

  Widget _buildForm() => ListView(
    padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
    children: [
      const Text(
        'Saved information is encrypted before it is written to the database.',
      ),
      const SizedBox(height: 18),
      TextField(
        controller: _titleController,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Name *',
          hintText: 'For example, Email',
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _usernameController,
        keyboardType: TextInputType.emailAddress,
        autocorrect: false,
        enableSuggestions: false,
        decoration: const InputDecoration(labelText: 'Username or email'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _websiteController,
        keyboardType: TextInputType.url,
        autocorrect: false,
        decoration: const InputDecoration(labelText: 'Website or app'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _passwordController,
        obscureText: !_showPassword,
        enableSuggestions: false,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Password *',
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: _showPassword ? 'Hide' : 'Show',
                onPressed: () => setState(() => _showPassword = !_showPassword),
                icon: Icon(
                  _showPassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Generate password',
                onPressed: _showGenerator,
                icon: const Icon(Icons.auto_awesome_outlined),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _notesController,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(labelText: 'Notes (optional)'),
      ),
      if (_error != null) _ErrorText(_error!),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: _busy ? null : _saveEntry,
        icon: _busy
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.save_outlined),
        label: Text(_busy ? 'Saving…' : 'Save securely'),
      ),
    ],
  );
}

class _VaultIcon extends StatelessWidget {
  const _VaultIcon();

  @override
  Widget build(BuildContext context) => Container(
    width: 58,
    height: 58,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: const Color(0xFFFFF3E2),
      borderRadius: BorderRadius.circular(18),
    ),
    child: const Icon(
      Icons.enhanced_encryption_rounded,
      color: Color(0xFFBA741A),
      size: 28,
    ),
  );
}

class _SecurityNote extends StatelessWidget {
  const _SecurityNote({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xFFFFF7EB),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 19,
          color: Color(0xFF9A641E),
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 13))),
      ],
    ),
  );
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Text(
      text,
      style: TextStyle(color: Theme.of(context).colorScheme.error),
    ),
  );
}

class _EmptyVault extends StatelessWidget {
  const _EmptyVault({required this.hasSearch});
  final bool hasSearch;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            hasSearch ? Icons.search_off_rounded : Icons.key_off_rounded,
            size: 42,
            color: const Color(0xFF9A9BA9),
          ),
          const SizedBox(height: 12),
          Text(
            hasSearch ? 'No matching passwords' : 'Your vault is empty',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            hasSearch
                ? 'Try another search.'
                : 'Tap “Add password” to save your first login.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF77798B)),
          ),
        ],
      ),
    ),
  );
}

class _DetailLine extends StatelessWidget {
  const _DetailLine({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF737487), fontSize: 12),
        ),
        const SizedBox(height: 5),
        SelectableText(
          value,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
      ],
    ),
  );
}
