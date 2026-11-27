import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'export_csv.dart';

class SeancePage extends StatefulWidget {
  final String seanceId;
  final String initialJeton;
  final String titre;

  const SeancePage({
    super.key,
    required this.seanceId,
    required this.initialJeton,
    required this.titre,
  });

  static String newToken() {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final r = Random.secure();
    return List.generate(16, (_) => chars[r.nextInt(chars.length)]).join();
  }

  @override
  State<SeancePage> createState() => _SeancePageState();
}

class _SeancePageState extends State<SeancePage> {
  late String _jeton;
  Timer? _timer;
  Timer? _tick;
  int _reste = 10;
  int _compteur = 1;

  DocumentReference<Map<String, dynamic>> get _ref => FirebaseFirestore
      .instance
      .collection('seances')
      .doc(widget.seanceId);

  @override
  void initState() {
    super.initState();
    _jeton = widget.initialJeton;
    _timer = Timer.periodic(const Duration(seconds: 10), (_) => _rotate());
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _reste = _reste > 1 ? _reste - 1 : 10);
    });
  }

  Future<void> _rotate() async {
    final ancien = _jeton;
    final nouveau = SeancePage.newToken();
    try {
      await _ref.update({
        'jetonPrecedent': ancien,
        'jeton': nouveau,
        'jetonLe': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        setState(() {
          _jeton = nouveau;
          _compteur++;
        });
      }
    } catch (_) {
      // On réessaiera au prochain tour.
    }
  }

  Future<void> _cloturer() async {
    _timer?.cancel();
    _tick?.cancel();
    await _ref.update({'ouverte': false});
    if (mounted) Navigator.of(context).pop();
  }

  // Ajout manuel d'un étudiant du groupe (téléphone en panne).
  Future<void> _ajoutManuel() async {
    try {
      final seance = await _ref.get();
      final groupe = '${seance.data()?['groupe']}';
      final deja = (await _ref.collection('presences').get())
          .docs
          .map((d) => d.id)
          .toSet();
      final users = await FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'etudiant')
          .where('groupe', isEqualTo: groupe)
          .get();
      final candidats =
      users.docs.where((d) => !deja.contains(d.id)).toList();

      if (!mounted) return;
      if (candidats.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aucun étudiant à ajouter.')),
        );
        return;
      }

      final choisi =
      await showDialog<QueryDocumentSnapshot<Map<String, dynamic>>>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Ajouter un étudiant'),
          children: [
            for (final d in candidats)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, d),
                child: Text('${d['nom']} · N° ${d['numeroInscription']}'),
              ),
          ],
        ),
      );
      if (choisi == null) return;

      final u = choisi.data();
      await _ref.collection('presences').doc(choisi.id).set({
        'nom': u['nom'],
        'numeroInscription': u['numeroInscription'],
        'groupe': u['groupe'],
        'scanneLe': FieldValue.serverTimestamp(),
        'distance': null,
        'manuel': true,
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erreur : $e')),
        );
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fin = _jeton.substring(_jeton.length - 4);
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titre),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              children: [
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.all(12),
                  child: QrImageView(
                    data: '${widget.seanceId}|$_jeton',
                    version: QrVersions.auto,
                    size: 260,
                  ),
                ),
                const SizedBox(height: 12),
                LinearProgressIndicator(value: _reste / 10),
                const SizedBox(height: 8),
                Text(
                  'Nouveau code dans $_reste s',
                  style: const TextStyle(fontSize: 16),
                ),
                const SizedBox(height: 4),
                Text('Code n° $_compteur  ·  …$fin'),
                const SizedBox(height: 8),
                SelectableText(
                  '${widget.seanceId}|$_jeton',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const Divider(height: 32),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _ref.collection('presences').snapshots(),
                  builder: (context, snap) {
                    final docs = [...?snap.data?.docs];
                    docs.sort((a, b) =>
                        '${a['nom']}'.compareTo('${b['nom']}'));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Text(
                            'Présents : ${docs.length}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        for (final d in docs)
                          Card(
                            child: ListTile(
                              dense: true,
                              leading: Icon(
                                d['manuel'] == true
                                    ? Icons.edit
                                    : Icons.qr_code_scanner,
                                color: Colors.blue,
                              ),
                              title: Text('${d['nom']}'),
                              subtitle: Text(
                                'N° ${d['numeroInscription']} · '
                                    '${d['manuel'] == true ? 'ajout manuel' : 'scan'}',
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _ajoutManuel,
                  icon: const Icon(Icons.person_add),
                  label: const Text('Ajouter un étudiant'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => exportSeanceCsv(
                      context, widget.seanceId, widget.titre),
                  icon: const Icon(Icons.download),
                  label: const Text('Exporter CSV'),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: _cloturer,
                  icon: const Icon(Icons.stop),
                  label: const Text('Clôturer la séance'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}