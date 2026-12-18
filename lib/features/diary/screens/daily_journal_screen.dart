import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/app_theme.dart';
import '../../../core/database/app_database.dart';
import '../../password_manager/screens/password_manager_screen.dart';
import '../../password_manager/services/password_vault_service.dart';
import '../models/journal_entry.dart';

/// Provides the PIN-locked journal list, search, and dated entry editor.
/// The screen encrypts entry text through the shared password vault service.
class DailyJournalScreen extends StatefulWidget {
  const DailyJournalScreen({super.key});

  @override
  State<DailyJournalScreen> createState() => _DailyJournalScreenState();
}

/// Loads local entries and controls vault, search, editing, and date navigation.
class _DailyJournalScreenState extends State<DailyJournalScreen>
    with WidgetsBindingObserver {
  final _database = AppDatabase.instance;
  final _vault = PasswordVaultService(AppDatabase.instance);
  final _pinController = TextEditingController();
  final _pinFocusNode = FocusNode();
  final _searchController = TextEditingController();
  List<JournalEntry> _entries = [];
  bool _checkingVault = true;
  bool _vaultExists = false;
  bool _unlocked = false;
  bool _busy = false;
  bool _loading = true;
  String? _error;

  /// Starts lifecycle observation and checks whether the shared vault is set up.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkVault();
  }

  /// Locks and clears journal text when the app is backgrounded.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        _unlocked) {
      unawaited(_lockJournal());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_vault.lock());
    _pinController.dispose();
    _pinFocusNode.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Decides whether this screen can show PIN entry or needs vault setup first.
  Future<void> _checkVault() async {
    try {
      final exists = await _vault.hasVault();
      if (!mounted) return;
      setState(() {
        _vaultExists = exists;
        _checkingVault = false;
        _unlocked = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _checkingVault = false;
        _error = 'Could not check the password vault.';
      });
    }
  }

  /// Opens the shared Password Manager setup if no master PIN exists yet.
  Future<void> _openPasswordManager() async {
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const PasswordManagerScreen()));
    if (mounted) await _checkVault();
  }

  /// Validates the four-digit PIN, decrypts entries, and reveals the journal.
  Future<void> _unlockJournal() async {
    final pin = _pinController.text;
    if (!RegExp(r'^[0-9]{4}$').hasMatch(pin)) {
      setState(() => _error = 'Enter your 4-digit Password Manager PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _vault.unlock(pin);
      _pinController.clear();
      await _loadEntries(rethrowOnError: true);
      if (mounted) setState(() => _unlocked = true);
    } catch (_) {
      await _vault.lock();
      _pinController.clear();
      if (mounted) {
        setState(() {
          _entries = [];
          _unlocked = false;
          _error = 'That PIN did not unlock your vault.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Clears journal content from memory and destroys the active vault key.
  Future<void> _lockJournal() async {
    await _vault.lock();
    if (!mounted) return;
    setState(() {
      _entries = [];
      _unlocked = false;
      _searchController.clear();
      _error = null;
    });
  }

  /// Reads SQLite, decrypts entries, and migrates legacy plaintext into encryption.
  Future<void> _loadEntries({bool rethrowOnError = false}) async {
    try {
      final storedEntries = await _database.getJournalEntries();
      final entries = <JournalEntry>[];
      for (final entry in storedEntries) {
        final content = await _vault.decryptJournalContent(entry.content);
        if (!_vault.isJournalContentEncrypted(entry.content)) {
          final encrypted = await _vault.encryptJournalContent(content);
          await _database.updateJournalEntryContent(entry.id, encrypted);
        }
        entries.add(
          JournalEntry(
            id: entry.id,
            entryDate: entry.entryDate,
            content: content,
            createdAt: entry.createdAt,
            updatedAt: entry.updatedAt,
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
      if (rethrowOnError) rethrow;
      if (mounted) {
        _showMessage(
          'Could not load journal entries. Please try again.',
          error: true,
        );
      }
    }
  }

  /// Filters entries by searching their body text while preserving date order.
  List<JournalEntry> get _visibleEntries {
    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return _entries;
    return _entries
        .where((entry) => entry.content.toLowerCase().contains(query))
        .toList();
  }

  /// Opens the multi-entry editor; returned drafts are encrypted and saved to SQLite.
  Future<void> _editEntry({JournalEntry? entry}) async {
    final visibleEntries = _visibleEntries;
    final startIndex = entry == null
        ? 0
        : visibleEntries.indexWhere((item) => item.id == entry.id);
    final drafts = await showDialog<List<_JournalDraft>>(
      context: context,
      builder: (_) => _JournalEntryDialog(
        entries: visibleEntries,
        startIndex: startIndex < 0 ? 0 : startIndex,
        newEntry: entry == null,
      ),
    );
    if (drafts == null) return;
    for (final draft in drafts) {
      final encrypted = await _vault.encryptJournalContent(draft.content);
      await _database.saveJournalEntry(
        id: draft.id,
        entryDate: draft.date,
        content: encrypted,
      );
    }
    await _loadEntries();
    if (mounted) {
      _showMessage(
        entry == null ? 'Journal entry saved.' : 'Journal changes saved.',
      );
    }
  }

  /// Confirms deletion, removes one date's entry from SQLite, and reloads the list.
  Future<void> _deleteEntry(JournalEntry entry) async {
    final delete = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete journal entry?'),
        content: Text(
          'The entry for ${_dateLabel(entry.entryDate)} will be deleted.',
        ),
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
    if (delete != true) return;
    await _database.deleteJournalEntry(entry.id);
    await _loadEntries();
  }

  /// Shows a short success/error result after an entry operation.
  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppTheme.red : null,
      ),
    );
  }

  /// Chooses PIN gate or searchable journal list based on vault/loading state.
  @override
  Widget build(BuildContext context) {
    final entries = _visibleEntries;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Daily Journal'),
        actions: [
          if (_unlocked)
            IconButton(
              tooltip: 'Lock journal',
              onPressed: _lockJournal,
              icon: const Icon(Icons.lock_rounded),
            ),
        ],
      ),
      floatingActionButton: _unlocked
          ? FloatingActionButton.extended(
              onPressed: () => _editEntry(),
              icon: const Icon(Icons.edit_note_rounded),
              label: const Text('New entry'),
            )
          : null,
      body: SafeArea(
        child: _checkingVault
            ? const Center(child: CircularProgressIndicator())
            : !_unlocked
            ? _buildVaultGate()
            : Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search your words',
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
                  Expanded(
                    child: _loading
                        ? const Center(child: CircularProgressIndicator())
                        : entries.isEmpty
                        ? _JournalEmptyState(
                            searching: _searchController.text.trim().isNotEmpty,
                            onAdd: () => _editEntry(),
                          )
                        : RefreshIndicator(
                            onRefresh: _loadEntries,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(
                                20,
                                0,
                                20,
                                100,
                              ),
                              itemCount: entries.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (context, index) {
                                final entry = entries[index];
                                return _JournalEntryCard(
                                  entry: entry,
                                  onTap: () => _editEntry(entry: entry),
                                  onDelete: () => _deleteEntry(entry),
                                );
                              },
                            ),
                          ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildVaultGate() {
    if (!_vaultExists) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 48),
              const SizedBox(height: 16),
              Text(
                'Set up Password Manager first',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Daily Journal uses the same 4-digit PIN as Password Manager.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _openPasswordManager,
                icon: const Icon(Icons.lock_rounded),
                label: const Text('Open Password Manager'),
              ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.lock_rounded, size: 48),
              const SizedBox(height: 16),
              Text(
                'Unlock your journal',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              const Text(
                'Enter the same 4-digit PIN you use for Password Manager.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _pinController,
                focusNode: _pinFocusNode,
                obscureText: true,
                keyboardType: TextInputType.number,
                autofocus: true,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                maxLength: 4,
                onChanged: (value) {
                  if (value.length == 4 && !_busy) _unlockJournal();
                },
                decoration: const InputDecoration(labelText: '4-digit PIN'),
              ),
              if (_error != null) ...[
                Text(_error!, style: const TextStyle(color: AppTheme.red)),
                const SizedBox(height: 12),
              ],
              if (_busy)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(12),
                    child: CircularProgressIndicator(),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalEntryCard extends StatelessWidget {
  const _JournalEntryCard({
    required this.entry,
    required this.onTap,
    required this.onDelete,
  });
  final JournalEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final words = entry.content.trim().split(RegExp(r'\s+'));
    final lead = words.take(7).join(' ');
    final rest = entry.content.trim().length > lead.length
        ? entry.content.trim().substring(lead.length)
        : '';
    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _dateLabel(entry.entryDate),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF77798B),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.45,
                          color: AppTheme.navy,
                        ),
                        children: [
                          TextSpan(
                            text: lead,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          TextSpan(text: rest),
                        ],
                      ),
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (value) {
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JournalEmptyState extends StatelessWidget {
  const _JournalEmptyState({required this.searching, required this.onAdd});
  final bool searching;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            searching ? Icons.search_off_rounded : Icons.auto_stories_outlined,
            size: 50,
            color: const Color(0xFFB4B7C6),
          ),
          const SizedBox(height: 12),
          Text(
            searching ? 'No matching entries' : 'Start your journal',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppTheme.navy,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            searching
                ? 'Try a different word.'
                : 'Save a few words about what happened today.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xFF77798B), fontSize: 12),
          ),
          if (!searching) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Write an entry'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _JournalDraft {
  const _JournalDraft({
    required this.id,
    required this.date,
    required this.content,
  });
  final int? id;
  final DateTime date;
  final String content;
}

class _JournalEntryDialog extends StatefulWidget {
  const _JournalEntryDialog({
    required this.entries,
    required this.startIndex,
    required this.newEntry,
  });

  final List<JournalEntry> entries;
  final int startIndex;
  final bool newEntry;

  @override
  State<_JournalEntryDialog> createState() => _JournalEntryDialogState();
}

class _JournalEntryDialogState extends State<_JournalEntryDialog> {
  late final TextEditingController _contentController;
  late DateTime _date;
  late int _index;
  final Map<int, _JournalDraft> _drafts = {};
  String? _error;

  @override
  void initState() {
    super.initState();
    _index = widget.startIndex.clamp(
      0,
      widget.entries.isEmpty ? 0 : widget.entries.length - 1,
    );
    if (widget.newEntry) {
      _date = DateTime.now();
      _contentController = TextEditingController();
    } else {
      final entry = _currentEntry;
      _date = entry.entryDate;
      _contentController = TextEditingController(text: entry.content);
    }
  }

  JournalEntry get _currentEntry => widget.entries[_index];

  /// Stores the currently edited body/date before switching entries in the dialog.
  void _captureCurrent() {
    if (widget.newEntry) return;
    final entry = _currentEntry;
    _drafts[entry.id] = _JournalDraft(
      id: entry.id,
      date: _date,
      content: _contentController.text.trim(),
    );
  }

  /// Moves the editor to a different existing entry after capturing current edits.
  void _showEntry(int index) {
    _captureCurrent();
    final entry = widget.entries[index];
    final draft = _drafts[entry.id];
    setState(() {
      _index = index;
      _date = draft?.date ?? entry.entryDate;
      _contentController.text = draft?.content ?? entry.content;
      _error = null;
    });
    FocusScope.of(context).unfocus();
  }

  @override
  void dispose() {
    _contentController.dispose();
    super.dispose();
  }

  /// Opens the date picker and updates the date for the currently edited draft.
  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );
    if (date != null && mounted) setState(() => _date = date);
  }

  /// Validates all drafts and returns them to the parent for encrypted persistence.
  void _save() {
    if (widget.newEntry) {
      final content = _contentController.text.trim();
      if (content.isEmpty) {
        setState(() => _error = 'Write something before saving.');
        return;
      }
      Navigator.pop(context, [
        _JournalDraft(id: null, date: _date, content: content),
      ]);
      return;
    }

    _captureCurrent();
    final emptyDraft = _drafts.values.where(
      (draft) => draft.content.trim().isEmpty,
    );
    if (emptyDraft.isNotEmpty) {
      final invalidId = emptyDraft.first.id;
      final index = widget.entries.indexWhere((entry) => entry.id == invalidId);
      _showEntry(index);
      setState(
        () => _error =
            'An entry cannot be empty. Add text or cancel your changes.',
      );
      return;
    }
    Navigator.pop(context, _drafts.values.toList());
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final height = (media.size.height - media.viewInsets.bottom - 48)
        .clamp(280.0, 680.0)
        .toDouble();
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SizedBox(
        width: 640,
        height: height,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.newEntry
                          ? 'New journal entry'
                          : 'Edit journal entry',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  if (!widget.newEntry)
                    Text(
                      '${_index + 1} of ${widget.entries.length}',
                      style: const TextStyle(color: Color(0xFF77798B)),
                    ),
                ],
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(_dateLabel(_date)),
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: TextField(
                  controller: _contentController,
                  autofocus: true,
                  expands: true,
                  minLines: null,
                  maxLines: null,
                  maxLength: 5000,
                  textCapitalization: TextCapitalization.sentences,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: const InputDecoration(
                    hintText: 'What happened today?',
                    alignLabelWithHint: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _error!,
                    style: const TextStyle(color: AppTheme.red, fontSize: 12),
                  ),
                ),
              ],
              if (!widget.newEntry && widget.entries.length > 1) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _index > 0
                          ? () => _showEntry(_index - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left_rounded),
                      label: const Text('Previous'),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: _index < widget.entries.length - 1
                          ? () => _showEntry(_index + 1)
                          : null,
                      iconAlignment: IconAlignment.end,
                      icon: const Icon(Icons.chevron_right_rounded),
                      label: const Text('Next'),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(onPressed: _save, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Formats journal dates in the long day/month/year style used by entry cards.
String _dateLabel(DateTime date) {
  const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}
