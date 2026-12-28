import 'package:flutter/material.dart';

class ArenaAdmin extends StatelessWidget {
  final Map monitor;
  final List categories;
  final Future<void> Function(Map<String, dynamic>) save;

  const ArenaAdmin({
    super.key,
    required this.monitor,
    required this.categories,
    required this.save,
  });

  Future<void> edit(BuildContext context, [Map? category]) async {
    final change = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _CategoryEditor(category),
    );
    if (change == null || !context.mounted) return;
    if (category == null &&
        categories.any((c) => c['stake'] == change['stake'])) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('That entry already exists. Tap it to edit.'),
        ),
      );
      return;
    }
    await save(change);
  }

  @override
  Widget build(BuildContext context) {
    final events = monitor['events'] as List? ?? [];
    return Card(
      child: ExpansionTile(
        title: const Text('Manage coin games'),
        leading: const Icon(Icons.tune),
        childrenPadding: const EdgeInsets.all(12),
        children: [
          Text(
            '${monitor["online"]} online · ${monitor["active"]} active games · ${monitor["completed"]} completed · ${monitor["disconnected"]} disconnected',
          ),
          Text(
            '${monitor["latencyMs"]} ms · ${(monitor["successPercent"] as num).toStringAsFixed(1)}% matched',
          ),
          for (final c in categories)
            ListTile(
              title: Text(c['stake'] == 0 ? 'FREE' : 'Entry ${c["stake"]}'),
              subtitle: Text(
                'Prize ${c["prize"]} · ${c["enabled"] ? "Enabled" : "Disabled"} · ${c["waiting"]} waiting',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => edit(context, c),
            ),
          OutlinedButton.icon(
            onPressed: () => edit(context),
            icon: const Icon(Icons.add),
            label: const Text('Add category'),
          ),
          if (events.isNotEmpty)
            ExpansionTile(
              title: const Text('Recent activity'),
              children: [
                for (final e in events)
                  ListTile(
                    title: Text(
                      '${e["key"].toString().split(":").first}  ${e["delta"]}',
                    ),
                    subtitle: SelectableText(
                      '${e["at"]}\n${e["player"]}\n${e["detail"]}',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _CategoryEditor extends StatefulWidget {
  final Map? category;
  const _CategoryEditor(this.category);
  @override
  State<_CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends State<_CategoryEditor> {
  late int? stake = widget.category?['stake'];
  late int? prize = widget.category?['prize'];
  late bool enabled = widget.category?['enabled'] ?? true;
  String? error;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.category == null ? 'Add category' : 'Edit category'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextFormField(
          initialValue: stake?.toString(),
          enabled: widget.category == null,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Entry coins'),
          onChanged: (value) => stake = int.tryParse(value),
        ),
        TextFormField(
          initialValue: prize?.toString(),
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Winner prize'),
          onChanged: (value) => prize = int.tryParse(value),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Enabled'),
          value: enabled,
          onChanged: (v) => setState(() => enabled = v),
        ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (stake == null || stake! < 0 || stake! > 1000000) {
            setState(() => error = 'Enter 0 to 1,000,000 coins.');
          } else if (prize == null || prize! < 0 || prize! > 2 * stake!) {
            setState(
              () => error = 'Prize must be between 0 and ${2 * stake!}.',
            );
          } else {
            Navigator.pop(context, {
              'stake': stake,
              'prize': prize,
              'enabled': enabled,
            });
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}
