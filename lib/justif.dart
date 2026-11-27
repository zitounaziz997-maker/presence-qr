import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:image_picker/image_picker.dart';

class JustifierPage extends StatefulWidget {
  const JustifierPage({super.key});
  @override
  State<JustifierPage> createState() => _JustifierPageState();
}

class _JustifierPageState extends State<JustifierPage> {
  final _uid = FirebaseAuth.instance.currentUser!.uid;
  final _motif = TextEditingController();
  Map<String, dynamic> _profil = {};
  DocumentSnapshot<Map<String, dynamic>>? _seance;
  String? _photo;
  String _msg = '';
  bool _envoi = false;

  @override
  void initState() {
    super.initState();
    FirebaseFirestore.instance.collection('users').doc(_uid).get().then((d) {
      if (mounted) setState(() => _profil = d.data() ?? {});
    });
  }

  Future<void> _prendre(ImageSource src) async {
    final f = await ImagePicker()
        .pickImage(source: src, maxWidth: 900, imageQuality: 50);
    if (f == null) return;
    final b = await f.readAsBytes();
    setState(() => _photo = base64Encode(b));
  }

  Future<void> _envoyer() async {
    if (_seance == null || _photo == null) {
      setState(() => _msg = 'Choisis une séance et une photo.');
      return;
    }
    setState(() { _envoi = true; _msg = ''; });
    try {
      final s = _seance!.data()!;
      await FirebaseFirestore.instance
          .collection('justifications')
          .doc('${_seance!.id}_$_uid')
          .set({
        'uid': _uid,
        'nom': _profil['nom'] ?? '',
        'groupe': s['groupe'],
        'seanceId': _seance!.id,
        'matiere': s['matiere'],
        'enseignant': s['enseignant'],
        'motif': _motif.text.trim(),
        'photo': _photo,
        'statut': 'en_attente',
        'creeLe': FieldValue.serverTimestamp(),
      });
      setState(() => _msg = 'Justification envoyée ✅');
    } catch (e) {
      setState(() => _msg = 'Erreur : $e');
    }
    setState(() => _envoi = false);
  }

  @override
  Widget build(BuildContext context) {
    final groupe = _profil['groupe'];
    return Scaffold(
      appBar: AppBar(title: const Text('Justifier une absence')),
      body: groupe == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
        StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('seances')
              .where('groupe', isEqualTo: groupe)
              .snapshots(),
          builder: (c, snap) {
            final docs = snap.data?.docs ?? [];
            return DropdownButtonFormField<String>(
              decoration: const InputDecoration(
                  labelText: 'Séance manquée',
                  border: OutlineInputBorder()),
              isExpanded: true,
              items: docs.map((d) {
                final s = d.data();
                final t = (s['creeLe'] as Timestamp?)?.toDate();
                final date = t == null
                    ? ''
                    : '${t.day}/${t.month} ${t.hour}:${t.minute.toString().padLeft(2, '0')}';
                return DropdownMenuItem(
                    value: d.id, child: Text('${s['matiere']} · $date'));
              }).toList(),
              onChanged: (v) => setState(
                      () => _seance = docs.firstWhere((d) => d.id == v)),
            );
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _motif,
          decoration: const InputDecoration(
              labelText: 'Motif (ex: certificat médical)',
              border: OutlineInputBorder()),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: OutlinedButton.icon(
                  onPressed: () => _prendre(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera),
                  label: const Text('Caméra'))),
          const SizedBox(width: 8),
          Expanded(
              child: OutlinedButton.icon(
                  onPressed: () => _prendre(ImageSource.gallery),
                  icon: const Icon(Icons.photo),
                  label: const Text('Galerie'))),
        ]),
        if (_photo != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Image.memory(base64Decode(_photo!), height: 200)),
        const SizedBox(height: 12),
        FilledButton(
            onPressed: _envoi ? null : _envoyer,
            child: Text(_envoi ? 'Envoi...' : 'Envoyer')),
        const SizedBox(height: 8),
        Text(_msg),
      ]),
    );
  }
}