import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'widgets.dart';

/// Kısa notlar: "Tekrar eden kombinasyon formülü öğrenildi" gibi.
class JournalPage extends StatefulWidget {
  const JournalPage({super.key});

  @override
  State<JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<JournalPage> {
  final _input = TextEditingController();
  final _search = TextEditingController();
  bool _searching = false;

  /// Selected tag filter, as a [JournalEntry.tagKey] (null = no filter).
  String? _tag;

  @override
  void dispose() {
    _input.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    await context.read<AppState>().addJournal(text);
  }

  void _toggleTag(String tag) {
    final key = JournalEntry.tagKey(tag);
    setState(() => _tag = _tag == key ? null : key);
  }

  /// All tags with their counts, grouped without regard to case. The label is
  /// the spelling used in the newest entry.
  List<({String key, String label, int count})> _tagCounts(
      List<JournalEntry> entries) {
    final labels = <String, String>{};
    final counts = <String, int>{};
    for (final e in entries) {
      for (final t in e.uniqueTags) {
        final k = JournalEntry.tagKey(t);
        labels.putIfAbsent(k, () => t);
        counts[k] = (counts[k] ?? 0) + 1;
      }
    }
    final keys = counts.keys.toList()
      ..sort((a, b) {
        final c = counts[b]!.compareTo(counts[a]!);
        return c != 0 ? c : a.compareTo(b);
      });
    return [for (final k in keys) (key: k, label: labels[k]!, count: counts[k]!)];
  }

  String _dayHeader(String day, String today) {
    final diff = daysBetween(day, today);
    final name = DateFormat('d MMMM EEEE', S.dateLocale).format(parseDay(day));
    if (diff == 0) return '${S.today} · $name';
    if (diff == 1) return '${S.yesterday} · $name';
    return name;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final q = _search.text.trim().toLowerCase();
    final tags = _tagCounts(s.journal);
    if (_tag != null && !tags.any((t) => t.key == _tag)) _tag = null;
    final entries = s.journal.where((e) {
      if (_tag != null &&
          !e.uniqueTags.any((t) => JournalEntry.tagKey(t) == _tag)) {
        return false;
      }
      return q.isEmpty || JournalEntry.tagKey(e.text).contains(JournalEntry.tagKey(q));
    }).toList();

    final children = <Widget>[];
    String? lastDay;
    for (final e in entries) {
      if (e.date != lastDay) {
        lastDay = e.date;
        children.add(Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 6),
          child: Text(_dayHeader(e.date, s.today),
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary)),
        ));
      }
      children.add(_EntryCard(entry: e, onTag: _toggleTag, selectedTag: _tag));
    }

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                    hintText: S.searchNotes, border: InputBorder.none),
              )
            : Text(S.journalTitle),
        actions: [
          IconButton(
            tooltip: _searching ? S.closeSearch : S.search,
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: () => setState(() {
              _searching = !_searching;
              _search.clear();
            }),
          ),
        ],
      ),
      body: Column(
        children: [
          if (tags.isNotEmpty)
            SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
                children: [
                  for (final t in tags)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text('${t.label} ${t.count}'),
                        selected: _tag == t.key,
                        showCheckmark: false,
                        onSelected: (_) => _toggleTag(t.label),
                      ),
                    ),
                ],
              ),
            ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.menu_book_outlined,
                              size: 64, color: theme.colorScheme.outline),
                          const SizedBox(height: 12),
                          Text(
                            q.isEmpty && _tag == null
                                ? S.noNotes
                                : S.noResults,
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          if (q.isEmpty && _tag == null)
                            Text(
                              S.noNotesHint,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 16),
                    children: children,
                  ),
          ),
          Material(
            color: theme.colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText: S.journalInputHint,
                        isDense: true,
                        filled: true,
                        fillColor: theme.colorScheme.surfaceContainerHigh,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(20),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filled(
                    tooltip: S.save,
                    onPressed: _submit,
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard(
      {required this.entry, required this.onTag, this.selectedTag});
  final JournalEntry entry;
  final ValueChanged<String> onTag;
  final String? selectedTag;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final time = DateFormat('HH:mm').format(DateTime.parse(entry.createdAt));
    final tags = entry.uniqueTags;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => _showEditor(context, entry),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.text, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final t in tags)
                          GestureDetector(
                            onTap: () => onTag(t),
                            child: Text(t,
                                style: theme.textTheme.bodySmall?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w600,
                                    decoration:
                                        JournalEntry.tagKey(t) == selectedTag
                                            ? TextDecoration.underline
                                            : null)),
                          ),
                      ],
                    ),
                  ),
                  Text(time, style: theme.textTheme.bodySmall),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _showEditor(BuildContext context, JournalEntry entry) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: _EntryEditor(entry: entry),
    ),
  );
}

class _EntryEditor extends StatefulWidget {
  const _EntryEditor({required this.entry});
  final JournalEntry entry;

  @override
  State<_EntryEditor> createState() => _EntryEditorState();
}

class _EntryEditorState extends State<_EntryEditor> {
  late final _ctl = TextEditingController(text: widget.entry.text);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final theme = Theme.of(context);
    return Padding(
      padding: sheetPadding(context),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(formatDayLong(widget.entry.date), style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          TextField(
            controller: _ctl,
            autofocus: true,
            minLines: 2,
            maxLines: 8,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(border: OutlineInputBorder()),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              TextButton.icon(
                onPressed: () async {
                  final nav = Navigator.of(context);
                  if (await confirmDialog(context,
                      title: S.deleteNoteTitle,
                      message: S.deleteNoteMsg)) {
                    nav.pop();
                    await s.deleteJournal(widget.entry);
                  }
                },
                icon: const Icon(Icons.delete_outline),
                label: Text(S.delete),
                style: TextButton.styleFrom(
                    foregroundColor: theme.colorScheme.error),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () async {
                  final text = _ctl.text.trim();
                  if (text.isEmpty) return;
                  Navigator.of(context).pop();
                  await s.updateJournal(widget.entry, text);
                },
                child: Text(S.save),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
