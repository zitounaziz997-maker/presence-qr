import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class JustifProfPage extends StatelessWidget {
  const JustifProfPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser!.uid;
    return Scaffold(
      appBar: AppBar(title: const Text('Justifications reçues')),
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('justifications')
            .where('enseignant', isEqualTo: uid)
            .snapshots(),
        builder: (c, snap) {
          if (snap.hasError) return Center(child: Text('${snap.error}'));
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snap.data!.docs;
          if (docs.isEmpty) {
            return const Center(child: Text('Aucune justification.'));
          }
          return ListView(
            padding: const EdgeInsets.all(12),
            children: docs.map((d) {
              final j = d.data();
              final st = j['statut'] ?? 'en_attente';
              final color = st == 'accepte'
                  ? Colors.green
                  : st == 'refuse'
                  ? Colors.red
                  : Colors.orange;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${j['nom']} · ${j['groupe']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Matière : ${j['matiere']}'),
                      if ((j['motif'] ?? '').toString().isNotEmpty)
                        Text('Motif : ${j['motif']}'),
                      const SizedBox(height: 8),
                      if (j['photo'] != null)
                        GestureDetector(
                          onTap: () => showDialog(
                            context: context,
                            builder: (_) => Dialog(
                              child: InteractiveViewer(
                                  child: Image.memory(
                                      base64Decode(j['photo']))),
                            ),
                          ),
                          child: Image.memory(base64Decode(j['photo']),
                              height: 160),
                        ),
                      const SizedBox(height: 8),
                      Text('Statut : $st',
                          style: TextStyle(
                              color: color, fontWeight: FontWeight.bold)),
                      Row(children: [
                        TextButton.icon(
                          onPressed: () => d.reference
                              .update({'statut': 'accepte'}),
                          icon: const Icon(Icons.check, color: Colors.green),
                          label: const Text('Accepter'),
                        ),
                        TextButton.icon(
                          onPressed: () =>
                              d.reference.update({'statut': 'refuse'}),
                          icon: const Icon(Icons.close, color: Colors.red),
                          label: const Text('Refuser'),
                        ),
                      ]),
                    ],
                  ),
                ),
              );
            }).toList(),
          );
        },
      ),
    );
  }
}