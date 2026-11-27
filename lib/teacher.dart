import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'seance.dart';
import 'stats.dart';
import 'ia.dart';
import 'justif_prof.dart';

class TeacherHome extends StatelessWidget {
  final String uid;
  final String nom;
  const TeacherHome({super.key, required this.uid, required this.nom});

  CollectionReference<Map<String, dynamic>> get _matieres =>
      FirebaseFirestore.instance.collection('matieres');

  void _snack(BuildContext context, String msg) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg)),
      );
    }
  }

  Future<void> _addMatiere(BuildContext context) async {
    final nomCtrl = TextEditingController();
    final groupesCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nouvelle matière'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nomCtrl,
              decoration: const InputDecoration(
                labelText: 'Nom de la matière',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: groupesCtrl,
              decoration: const InputDecoration(
                labelText: 'Groupes (séparés par une virgule)',
                hintText: 'BC3-1, BC3-2',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Enregistrer'),
          ),
        ],
      ),
    );
    if (ok != true) return;

    final n = nomCtrl.text.trim();
    final groupes = groupesCtrl.text
        .split(',')
        .map((g) => g.trim())
        .where((g) => g.isNotEmpty)
        .toList();

    if (n.isEmpty || groupes.isEmpty) {
      _snack(context, 'Nom et au moins un groupe requis.');
      return;
    }

    await _matieres.add({
      'nom': n,
      'enseignant': uid,
      'groupes': groupes,
    });
  }

  Future<void> _delete(
      BuildContext context,
      DocumentReference<Map<String, dynamic>> ref,
      String nomMatiere,
      ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ?'),
        content: Text('Supprimer la matière « $nomMatiere » ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Non'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Oui'),
          ),
        ],
      ),
    );
    if (ok == true) await ref.delete();
  }

  Future<void> _ouvrirSeance(
      BuildContext context,
      String matiereId,
      String matiereNom,
      List<String> groupes,
      ) async {
    if (groupes.isEmpty) {
      _snack(context, 'Cette matière n\'a pas de groupe.');
      return;
    }
    String groupe = groupes.first;
    final salleCtrl = TextEditingController();

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSt) => AlertDialog(
          title: const Text('Ouvrir une séance'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: groupe,
                items: [
                  for (final g in groupes)
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setSt(() => groupe = v ?? groupe),
                decoration: const InputDecoration(
                  labelText: 'Groupe',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: salleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Salle',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Ouvrir'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    if (salleCtrl.text.trim().isEmpty) {
      _snack(context, 'Veuillez saisir la salle.');
      return;
    }

    try {
      LocationPermission perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        _snack(context, 'Veuillez autoriser la localisation.');
        return;
      }
      final pos = await Geolocator.getCurrentPosition();
      final jeton = SeancePage.newToken();

      final ref = await FirebaseFirestore.instance.collection('seances').add({
        'matiere': matiereNom,
        'matiereId': matiereId,
        'groupe': groupe,
        'salle': salleCtrl.text.trim(),
        'enseignant': uid,
        'lat': pos.latitude,
        'lng': pos.longitude,
        'ouverte': true,
        'jeton': jeton,
        'jetonPrecedent': '',
        'jetonLe': FieldValue.serverTimestamp(),
        'creeLe': FieldValue.serverTimestamp(),
      });

      if (context.mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => SeancePage(
              seanceId: ref.id,
              initialJeton: jeton,
              titre: '$matiereNom · $groupe',
            ),
          ),
        );
      }
    } catch (e) {
      _snack(context, 'Erreur : $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bonjour $nom',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              const Text('Mes matières et groupes'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _addMatiere(context),
                  icon: const Icon(Icons.add),
                  label: const Text('Ajouter une matière'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const JustifProfPage()),
                  ),
                  icon: const Icon(Icons.attach_file),
                  label: const Text('Justifications reçues'),
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream:
                  _matieres.where('enseignant', isEqualTo: uid).snapshots(),
                  builder: (context, snap) {
                    if (snap.hasError) {
                      return Text('Erreur : ${snap.error}');
                    }
                    if (!snap.hasData) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snap.data!.docs;
                    if (docs.isEmpty) {
                      return const Center(
                        child: Text('Aucune matière pour le moment.'),
                      );
                    }
                    return ListView.builder(
                      itemCount: docs.length,
                      itemBuilder: (context, i) {
                        final d = docs[i];
                        final data = d.data();
                        final groupes =
                        List<String>.from(data['groupes'] ?? []);
                        final nomMat = '${data['nom']}';
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.menu_book),
                            title: Text(nomMat),
                            subtitle: Wrap(
                              spacing: 6,
                              children: [
                                for (final g in groupes) Chip(label: Text(g)),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.auto_awesome,
                                      color: Colors.purple),
                                  tooltip: 'Synthèse IA',
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => SyntheseIAPage(
                                        matiereId: d.id,
                                        titre: nomMat,
                                        groupes: groupes,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.bar_chart,
                                      color: Colors.green),
                                  tooltip: 'Statistiques',
                                  onPressed: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => TeacherStatsPage(
                                        matiereId: d.id,
                                        titre: nomMat,
                                        groupes: groupes,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.qr_code,
                                      color: Colors.blue),
                                  tooltip: 'Ouvrir une séance',
                                  onPressed: () => _ouvrirSeance(
                                      context, d.id, nomMat, groupes),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.delete,
                                      color: Colors.red),
                                  onPressed: () =>
                                      _delete(context, d.reference, nomMat),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}