import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

String _cell(Object? v) {
  final s = (v ?? '').toString().replaceAll('"', '""');
  return '"$s"';
}

Future<void> exportSeanceCsv(
    BuildContext context, String seanceId, String titre) async {
  try {
    final snap = await FirebaseFirestore.instance
        .collection('seances')
        .doc(seanceId)
        .collection('presences')
        .get();

    final lignes = <String>[
      'Nom,Numero inscription,Groupe,Heure,Distance (m),Mode',
    ];
    for (final d in snap.docs) {
      final p = d.data();
      final t = (p['scanneLe'] as Timestamp?)?.toDate();
      final heure = t == null
          ? ''
          : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
      final dist = p['distance'] is num
          ? (p['distance'] as num).round().toString()
          : '';
      lignes.add([
        _cell(p['nom']),
        _cell(p['numeroInscription']),
        _cell(p['groupe']),
        _cell(heure),
        _cell(dist),
        _cell(p['manuel'] == true ? 'manuel' : 'QR'),
      ].join(','));
    }
    final csv = lignes.join('\n');
    await Clipboard.setData(ClipboardData(text: csv));

    if (!context.mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('CSV copié · $titre'),
        content: SingleChildScrollView(
          child: SelectableText(csv,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Fermer')),
        ],
      ),
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Erreur : $e')));
    }
  }
}