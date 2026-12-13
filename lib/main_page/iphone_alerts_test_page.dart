import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../parsing/bank_alert.dart';

/// A test screen for the iPhone alert route: shows every alert a Shortcuts
/// automation has handed to the app, and what the parser made of each.
///
/// Shows only what is still queued: the import removes each alert once it
/// is recorded, so an empty list here means everything reached tracking.
class IphoneAlertsTestPage extends StatefulWidget {
  const IphoneAlertsTestPage({super.key});

  @override
  State<IphoneAlertsTestPage> createState() => _IphoneAlertsTestPageState();
}

class _IphoneAlertsTestPageState extends State<IphoneAlertsTestPage> {
  static const _channel = MethodChannel('bankal/ios_alerts');
  List<Map<Object?, Object?>>? _alerts;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>('pending');
      setState(() {
        _alerts = (raw ?? const []).reversed.toList();
        _error = null;
      });
    } on PlatformException catch (e) {
      setState(() => _error = e.message ?? e.code);
    } on MissingPluginException {
      setState(() => _error = 'Only available on iPhone.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final alerts = _alerts;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Waiting to be recorded', style: TextStyle(fontSize: 18)),
        actions: [IconButton(icon: const Icon(Icons.refresh), onPressed: _load)],
      ),
      body: _error != null
          ? Center(child: Text(_error!))
          : alerts == null
              ? const Center(child: CircularProgressIndicator())
              : alerts.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          'Nothing waiting.\n\nEvery alert handed in so far has '
                          'been recorded and should show in your tracking.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        itemCount: alerts.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) => _AlertTile(alerts[i]),
                      ),
                    ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  const _AlertTile(this.raw);
  final Map<Object?, Object?> raw;

  @override
  Widget build(BuildContext context) {
    final sender = raw['sender'] as String? ?? '';
    final body = raw['body'] as String? ?? '';
    final at = DateTime.fromMillisecondsSinceEpoch(raw['receivedAt'] as int? ?? 0);
    final parsed = parseAlert(sender, body);
    final th = Theme.of(context).textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${sender.isEmpty ? '(no sender)' : sender} · '
            '${DateFormat('d MMM, HH:mm').format(at)}',
            style: th.labelSmall,
          ),
          const SizedBox(height: 4),
          Text(body, style: th.bodySmall),
          const SizedBox(height: 6),
          Text(
            parsed == null
                ? 'Parser: could not read this one'
                : 'Parser: ${parsed.bank} · ${parsed.kind.name} · '
                    '${parsed.amount?.toStringAsFixed(2) ?? 'no amount'}',
            style: th.labelSmall?.copyWith(
              color: parsed == null ? Colors.red.shade700 : Colors.green.shade700,
            ),
          ),
        ],
      ),
    );
  }
}
