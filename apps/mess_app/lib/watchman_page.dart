import 'package:flutter/material.dart';
import 'package:mess_core/mess_core.dart';

String _two(int n) => n.toString().padLeft(2, '0');
String _d(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _t(TimeOfDay t) => '${_two(t.hour)}:${_two(t.minute)}:00';

/// Watchman: type the TOTAL IN / OUT from the logbook. The database does the subtraction.
class WatchmanPage extends StatefulWidget {
  const WatchmanPage({super.key, required this.user});
  final AppUser user;
  @override
  State<WatchmanPage> createState() => _WatchmanPageState();
}

class _WatchmanPageState extends State<WatchmanPage> {
  final _db = DataClient.instance;
  final _in = TextEditingController();
  final _out = TextEditingController();
  final _opening = TextEditingController();
  final _note = TextEditingController();

  List<Map<String, dynamic>> _hostels = [];
  List<Map<String, dynamic>> _entries = [];
  Map<String, dynamic>? _before; // last entry of an earlier day (when today has none)
  String? _hostelId;
  DateTime _date = DateTime.now();
  TimeOfDay _time = TimeOfDay.now();
  String _slot = 'Night';
  String _dayType = 'Normal';
  bool _loading = true;
  bool _saving = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      _hostels = await _db.select('hostel', query: {'order': 'hostel_id.asc'});
      _hostelId = _hostels.isNotEmpty ? _hostels.first['hostel_id'] as String : null;
      await _loadContext();
    } on DataException catch (e) {
      _loadError = e.message;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadContext() async {
    if (_hostelId == null) return;
    final day = _d(_date);
    _entries = await _db.select('inout_log',
        query: {'hostel_id': 'eq.$_hostelId', 'log_date': 'eq.$day', 'order': 'log_time.asc'});
    _before = null;
    if (_entries.isEmpty) {
      final b = await _db.select('inout_log', query: {
        'hostel_id': 'eq.$_hostelId',
        'log_date': 'lt.$day',
        'order': 'log_date.desc,log_time.desc',
        'limit': '1',
      });
      _before = b.isEmpty ? null : b.first;
    }
    if (mounted) setState(() {});
  }

  bool get _needsOpening => _entries.isEmpty && _before == null;

  /// What the database will calculate (shown before saving).
  ({int slotIn, int slotOut, int count})? _preview() {
    final tin = int.tryParse(_in.text);
    final tout = int.tryParse(_out.text);
    if (tin == null || tout == null) return null;
    int baseIn = 0, baseOut = 0;
    int? baseCount;
    if (_entries.isNotEmpty) {
      final last = _entries.last;
      baseIn = last['total_in'] as int;
      baseOut = last['total_out'] as int;
      baseCount = last['hostel_count'] as int?;
    } else if (_before != null) {
      baseCount = _before!['hostel_count'] as int?;
    } else {
      baseCount = int.tryParse(_opening.text);
    }
    if (baseCount == null || tin < baseIn || tout < baseOut) return null;
    final si = tin - baseIn, so = tout - baseOut;
    return (slotIn: si, slotOut: so, count: baseCount + si - so);
  }

  void _snack(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    final tin = int.tryParse(_in.text);
    final tout = int.tryParse(_out.text);
    if (tin == null || tout == null) return _snack('Type both totals (numbers only).');
    final opening = int.tryParse(_opening.text);
    if (_needsOpening && opening == null) return _snack('First entry: type the opening count (students inside now).');
    setState(() => _saving = true);
    try {
      await _db.insert('inout_log', {
        'hostel_id': _hostelId,
        'log_date': _d(_date),
        'log_time': _t(_time),
        'slot': _slot,
        'day_type': _dayType,
        'total_in': tin,
        'total_out': tout,
        if (_needsOpening) 'opening_count': opening,
        if (_note.text.trim().isNotEmpty) 'note': _note.text.trim(),
      });
      _in.clear();
      _out.clear();
      _note.clear();
      _snack('Saved.');
      await _loadContext();
    } on DataException catch (e) {
      _snack(e.message);
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview();
    return Scaffold(
      appBar: AppBar(title: Text('Watchman: ${widget.user.name}'), actions: [
        TextButton(onPressed: Session.instance.signOut, child: const Text('Sign out')),
      ]),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_loadError!)))
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: ListView(padding: const EdgeInsets.all(16), children: [
                      DropdownButtonFormField<String>(
                        value: _hostelId,
                        decoration: const InputDecoration(labelText: 'Hostel'),
                        items: [
                          for (final h in _hostels)
                            DropdownMenuItem(value: h['hostel_id'] as String, child: Text('${h['name']} (${h['type']})')),
                        ],
                        onChanged: (v) async {
                          _hostelId = v;
                          await _loadContext();
                        },
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.calendar_today),
                            label: Text(_d(_date)),
                            onPressed: () async {
                              final x = await showDatePicker(
                                  context: context, initialDate: _date, firstDate: DateTime(2024), lastDate: DateTime(2100));
                              if (x != null) {
                                _date = x;
                                await _loadContext();
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            icon: const Icon(Icons.access_time),
                            label: Text('${_two(_time.hour)}:${_two(_time.minute)}'),
                            onPressed: () async {
                              final x = await showTimePicker(context: context, initialTime: _time);
                              if (x != null) setState(() => _time = x);
                            },
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _slot,
                            decoration: const InputDecoration(labelText: 'Slot'),
                            items: const [
                              DropdownMenuItem(value: 'Night', child: Text('Night (5 PM-6 AM)')),
                              DropdownMenuItem(value: 'Morning', child: Text('Morning (6-10 AM)')),
                              DropdownMenuItem(value: 'Day', child: Text('Day (10 AM-5 PM)')),
                              DropdownMenuItem(value: 'Custom', child: Text('Custom time')),
                            ],
                            onChanged: (v) => setState(() => _slot = v!),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            value: _dayType,
                            decoration: const InputDecoration(labelText: 'Day type'),
                            items: const [
                              DropdownMenuItem(value: 'Normal', child: Text('Normal')),
                              DropdownMenuItem(value: 'Before holiday', child: Text('Before holiday')),
                              DropdownMenuItem(value: 'After holiday', child: Text('After holiday')),
                            ],
                            onChanged: (v) => setState(() => _dayType = v!),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Text('Type the TOTAL since 5 PM yesterday, as written in the logbook.',
                          style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _in,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: 'Total IN', helperText: _lastHint('total_in')),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _out,
                            keyboardType: TextInputType.number,
                            decoration: InputDecoration(labelText: 'Total OUT', helperText: _lastHint('total_out')),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                      ]),
                      if (_needsOpening) ...[
                        const SizedBox(height: 12),
                        TextField(
                          controller: _opening,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                              labelText: 'Opening count (first entry only)', helperText: 'Students inside the hostel right now'),
                          onChanged: (_) => setState(() {}),
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(controller: _note, decoration: const InputDecoration(labelText: 'Note (optional)')),
                      const SizedBox(height: 12),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            p == null
                                ? 'Preview appears when the totals are valid.'
                                : 'Slot IN ${p.slotIn}   |   Slot OUT ${p.slotOut}   |   Students inside: ${p.count}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Save entry'),
                      ),
                      const SizedBox(height: 24),
                      Text("Today's log", style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 8),
                      if (_entries.isEmpty)
                        const Text('No entries for this hostel and date yet.')
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: DataTable(
                            columns: const [
                              DataColumn(label: Text('Time')),
                              DataColumn(label: Text('Slot')),
                              DataColumn(label: Text('Total IN')),
                              DataColumn(label: Text('Total OUT')),
                              DataColumn(label: Text('Slot IN')),
                              DataColumn(label: Text('Slot OUT')),
                              DataColumn(label: Text('Inside')),
                            ],
                            rows: [
                              for (final e in _entries)
                                DataRow(cells: [
                                  DataCell(Text((e['log_time'] as String).substring(0, 5))),
                                  DataCell(Text('${e['slot']}')),
                                  DataCell(Text('${e['total_in']}')),
                                  DataCell(Text('${e['total_out']}')),
                                  DataCell(Text('${e['slot_in']}')),
                                  DataCell(Text('${e['slot_out']}')),
                                  DataCell(Text('${e['hostel_count']}')),
                                ]),
                            ],
                          ),
                        ),
                    ]),
                  ),
                ),
    );
  }

  String? _lastHint(String key) => _entries.isEmpty ? null : 'Last: ${_entries.last[key]}';
}
