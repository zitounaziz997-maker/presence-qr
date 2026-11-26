import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

int _ms(dynamic ts) => ts is Timestamp ? ts.millisecondsSinceEpoch : 0;

String _date(dynamic ts) {
  if (ts is! Timestamp) return '—';
  final d = ts.toDate();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)} ${two(d.hour)}:${two(d.minute)}';
}

Color _couleur(double taux) {
  if (taux >= 0.75) return Colors.green;
  if (taux >= 0.5) return Colors.orange;
  return Colors.red;
}

Widget _barre(double taux) {
  return ClipRRect(
    borderRadius: BorderRadius.circular(6),
    child: LinearProgressIndicator(
      value: taux,
      minHeight: 12,
      color: _couleur(taux),
      backgroundColor: Colors.grey[300],
    ),
  );
}

// ---------------------------------------------------------------
//  Historique de l'étudiant
// ---------------------------------------------------------------
class _Ligne {
  final String matiere;
  final dynamic date;
  final bool present;
  _Ligne(this.matiere, this.date, this.present);
}

class StudentHistoryPage extends StatelessWidget {
  final String uid;
  final String groupe;
  const StudentHistoryPage({super.key, required this.uid, required this.groupe});

  Future<List<_Ligne>> _load() async {
    final db = FirebaseFirestore.instance;
    final seances =
    await db.collection('seances').where('groupe', isEqualTo: groupe).get();
    final lignes = <_Ligne>[];
    for (final s in seances.docs) {
      final p = await s.reference.collection('presences').doc(uid).get();
      lignes.add(_Ligne('${s['matiere']}', s['creeLe'], p.exists));
    }
    lignes.sort((a, b) => _ms(b.date).compareTo(_ms(a.date)));
    return lignes;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mon historique'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<List<_Ligne>>(
        future: _load(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final lignes = snap.data!;
          if (lignes.isEmpty) {
            return const Center(child: Text('Aucune séance pour le moment.'));
          }
          final parMatiere = <String, List<_Ligne>>{};
          for (final l in lignes) {
            parMatiere.putIfAbsent(l.matiere, () => []).add(l);
          }
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final e in parMatiere.entries)
                    _carteMatiere(e.key, e.value),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _carteMatiere(String nom, List<_Ligne> l) {
    final presents = l.where((x) => x.present).length;
    final taux = presents / l.length;
    return Card(
      child: ExpansionTile(
        title: Text(nom, style: const TextStyle(fontWeight: FontWeight.bold)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _barre(taux),
              const SizedBox(height: 4),
              Text(
                'Présent $presents / ${l.length} · '
                    'Absences ${l.length - presents} · ${(taux * 100).round()} %',
              ),
            ],
          ),
        ),
        children: [
          for (final x in l)
            ListTile(
              dense: true,
              leading: Icon(
                x.present ? Icons.check_circle : Icons.cancel,
                color: x.present ? Colors.green : Colors.red,
              ),
              title: Text(_date(x.date)),
              trailing: Text(x.present ? 'Présent' : 'Absent'),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------
//  Statistiques de l'enseignant pour une matière
// ---------------------------------------------------------------
class _Stats {
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> seances;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> etudiants;
  final Map<String, Set<String>> presents; // id séance -> uids présents
  _Stats(this.seances, this.etudiants, this.presents);
}

class TeacherStatsPage extends StatelessWidget {
  final String matiereId;
  final String titre;
  final List<String> groupes;

  const TeacherStatsPage({
    super.key,
    required this.matiereId,
    required this.titre,
    required this.groupes,
  });

  Future<_Stats> _load() async {
    final db = FirebaseFirestore.instance;
    final sSnap = await db
        .collection('seances')
        .where('matiereId', isEqualTo: matiereId)
        .get();
    final seances = sSnap.docs.toList()
      ..sort((a, b) => _ms(a['creeLe']).compareTo(_ms(b['creeLe'])));

    final uSnap =
    await db.collection('users').where('role', isEqualTo: 'etudiant').get();
    final etudiants =
    uSnap.docs.where((u) => groupes.contains('${u['groupe']}')).toList()
      ..sort((a, b) => '${a['nom']}'.compareTo('${b['nom']}'));

    final presents = <String, Set<String>>{};
    for (final s in seances) {
      final p = await s.reference.collection('presences').get();
      presents[s.id] = p.docs.map((d) => d.id).toSet();
    }
    return _Stats(seances, etudiants, presents);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Statistiques · $titre'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: FutureBuilder<_Stats>(
        future: _load(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final st = snap.data!;
          if (st.seances.isEmpty) {
            return const Center(
              child: Text('Aucune séance pour cette matière.'),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _titre('Taux de présence par étudiant'),
              for (final u in st.etudiants) _ligneEtudiant(u, st),
              const SizedBox(height: 20),
              _titre('Présents par séance'),
              for (final s in st.seances) _ligneSeance(s, st),
              const SizedBox(height: 20),
              _titre('Tableau détaillé'),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: _tableau(st),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _titre(String t) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      t,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
    ),
  );

  // Séances concernant le groupe de l'étudiant.
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _siennes(
      QueryDocumentSnapshot<Map<String, dynamic>> u,
      _Stats st,
      ) =>
      st.seances.where((s) => '${s['groupe']}' == '${u['groupe']}').toList();

  Widget _ligneEtudiant(
      QueryDocumentSnapshot<Map<String, dynamic>> u,
      _Stats st,
      ) {
    final siennes = _siennes(u, st);
    final p = siennes.where((s) => st.presents[s.id]!.contains(u.id)).length;
    final taux = siennes.isEmpty ? 0.0 : p / siennes.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${u['nom']}  (${u['groupe']})'),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _barre(taux)),
              const SizedBox(width: 8),
              Text('$p/${siennes.length} · ${(taux * 100).round()} %'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _ligneSeance(
      QueryDocumentSnapshot<Map<String, dynamic>> s,
      _Stats st,
      ) {
    final taille =
        st.etudiants.where((u) => '${u['groupe']}' == '${s['groupe']}').length;
    final n = st.presents[s.id]!.length;
    final taux = taille == 0 ? 0.0 : (n / taille).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${_date(s['creeLe'])} · ${s['groupe']}'),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: _barre(taux)),
              const SizedBox(width: 8),
              Text('$n/$taille'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tableau(_Stats st) {
    return DataTable(
      columns: [
        const DataColumn(label: Text('Étudiant')),
        for (final s in st.seances)
          DataColumn(label: Text(_date(s['creeLe']))),
        const DataColumn(label: Text('Taux')),
      ],
      rows: [
        for (final u in st.etudiants)
          DataRow(
            cells: [
              DataCell(Text('${u['nom']}')),
              for (final s in st.seances) DataCell(_cellule(u, s, st)),
              DataCell(Text(_tauxTexte(u, st))),
            ],
          ),
      ],
    );
  }

  Widget _cellule(
      QueryDocumentSnapshot<Map<String, dynamic>> u,
      QueryDocumentSnapshot<Map<String, dynamic>> s,
      _Stats st,
      ) {
    if ('${s['groupe']}' != '${u['groupe']}') return const Text('—');
    final ok = st.presents[s.id]!.contains(u.id);
    return Icon(
      ok ? Icons.check_circle : Icons.cancel,
      color: ok ? Colors.green : Colors.red,
      size: 20,
    );
  }

  String _tauxTexte(QueryDocumentSnapshot<Map<String, dynamic>> u, _Stats st) {
    final siennes = _siennes(u, st);
    if (siennes.isEmpty) return '—';
    final p = siennes.where((s) => st.presents[s.id]!.contains(u.id)).length;
    return '${(p / siennes.length * 100).round()} %';
  }
}