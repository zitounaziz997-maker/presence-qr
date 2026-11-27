import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';

class SyntheseIAPage extends StatefulWidget {
  final String matiereId;
  final String titre;
  final List<String> groupes;
  const SyntheseIAPage({
    super.key,
    required this.matiereId,
    required this.titre,
    required this.groupes,
  });

  @override
  State<SyntheseIAPage> createState() => _SyntheseIAPageState();
}

class _SyntheseIAPageState extends State<SyntheseIAPage> {
  bool _loading = false;
  String? _erreur;
  Map<String, dynamic>? _bilan;
  final Map<String, String> _noms = {};

  int _ms(dynamic t) => t is Timestamp ? t.millisecondsSinceEpoch : 0;

  Future<String> _stats() async {
    final db = FirebaseFirestore.instance;
    final sSnap = await db
        .collection('seances')
        .where('matiereId', isEqualTo: widget.matiereId)
        .get();
    final seances = sSnap.docs.toList()
      ..sort((a, b) => _ms(a['creeLe']).compareTo(_ms(b['creeLe'])));
    if (seances.isEmpty) throw 'Aucune séance pour cette matière.';

    final uSnap =
    await db.collection('users').where('role', isEqualTo: 'etudiant').get();
    final etus = uSnap.docs
        .where((u) => widget.groupes.contains('${u['groupe']}'))
        .toList();
    if (etus.isEmpty) throw 'Aucun étudiant dans ces groupes.';

    final presents = <String, Set<String>>{};
    for (final s in seances) {
      final p = await s.reference.collection('presences').get();
      presents[s.id] = p.docs.map((d) => d.id).toSet();
    }

    _noms.clear();
    final liste = <Map<String, dynamic>>[];
    for (var i = 0; i < etus.length; i++) {
      final u = etus[i];
      final code = 'E${(i + 1).toString().padLeft(2, '0')}';
      _noms[code] = '${u['nom']}';
      final siennes =
      seances.where((s) => '${s['groupe']}' == '${u['groupe']}').toList();
      final flags = [for (final s in siennes) presents[s.id]!.contains(u.id)];
      var consec = 0;
      for (var k = flags.length - 1; k >= 0 && !flags[k]; k--) {
        consec++;
      }
      final p = flags.where((f) => f).length;
      liste.add({
        'code': code,
        'seances': flags.length,
        'presences': p,
        'taux': flags.isEmpty ? 0 : (p * 100 / flags.length).round(),
        'absencesConsecutives': consec,
        'historique': flags.map((f) => f ? 1 : 0).toList(),
      });
    }
    final total = liste.fold<int>(0, (a, e) => a + (e['seances'] as int));
    final pres = liste.fold<int>(0, (a, e) => a + (e['presences'] as int));
    return jsonEncode({
      'matiere': widget.titre,
      'nombreSeances': seances.length,
      'tauxGlobal': total == 0 ? 0 : (pres * 100 / total).round(),
      'etudiants': liste,
    });
  }

  Future<void> _generer() async {
    setState(() {
      _loading = true;
      _erreur = null;
      _bilan = null;
    });
    try {
      final stats = await _stats();
      final model = FirebaseAI.googleAI().generativeModel(
        model: 'gemini-3.5-flash-lite',
        generationConfig: GenerationConfig(
          responseMimeType: 'application/json',
        ),
      );
      final prompt = '''
Tu es un assistant d'assiduité pour un enseignant. Ton neutre et bienveillant.
Voici des statistiques pseudonymisées (historique: 1 = présent, 0 = absent, par ordre chronologique) :
$stats

Réponds UNIQUEMENT avec un JSON de cette forme :
{"synthese": "texte court", "tendance": "hausse|stable|baisse",
 "etudiants_a_suivre": [{"code": "E01", "raison": "texte court"}],
 "suggestion": "texte court"}
Utilise uniquement les codes fournis. Tu ne prends aucune décision sur un étudiant.
''';
      final rep = await model
          .generateContent([Content.text(prompt)])
          .timeout(const Duration(seconds: 120));
      final data = jsonDecode(rep.text ?? '');
      _verifier(data);
      if (mounted) setState(() => _bilan = data as Map<String, dynamic>);
    } catch (e) {
      if (mounted) setState(() => _erreur = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _verifier(dynamic d) {
    if (d is! Map) throw 'Réponse IA invalide.';
    if (d['synthese'] is! String || d['suggestion'] is! String) {
      throw 'Champs manquants dans la réponse IA.';
    }
    if (!['hausse', 'stable', 'baisse'].contains(d['tendance'])) {
      throw 'Tendance invalide.';
    }
    if (d['etudiants_a_suivre'] is! List) throw 'Liste invalide.';
    for (final e in d['etudiants_a_suivre']) {
      if (e is! Map ||
          !_noms.containsKey(e['code']) ||
          e['raison'] is! String) {
        throw 'Code étudiant inconnu dans la réponse IA.';
      }
    }
  }

  String _texte() {
    final b = _bilan!;
    final buf = StringBuffer('${widget.titre}\n${b['synthese']}\n'
        'Tendance : ${b['tendance']}\nÀ suivre :\n');
    for (final e in b['etudiants_a_suivre']) {
      buf.writeln('- ${_noms[e['code']]} : ${e['raison']}');
    }
    buf.write('Suggestion : ${b['suggestion']}');
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Synthèse IA · ${widget.titre}'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ElevatedButton.icon(
                onPressed: _loading ? null : _generer,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Générer la synthèse'),
              ),
              const SizedBox(height: 16),
              if (_loading) const Center(child: CircularProgressIndicator()),
              if (_erreur != null)
                Text('Service IA indisponible : $_erreur',
                    style: const TextStyle(color: Colors.red)),
              if (_bilan != null) ...[
                Text('${_bilan!['synthese']}',
                    style: const TextStyle(fontSize: 18)),
                const SizedBox(height: 8),
                Chip(label: Text('Tendance : ${_bilan!['tendance']}')),
                const SizedBox(height: 12),
                const Text('Étudiants à suivre',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                for (final e in _bilan!['etudiants_a_suivre'])
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.person_search),
                    title: Text('${_noms[e['code']]}'),
                    subtitle: Text('${e['raison']}'),
                  ),
                const SizedBox(height: 8),
                Text('Suggestion : ${_bilan!['suggestion']}'),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: _texte()));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Bilan copié.')),
                    );
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copier'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}