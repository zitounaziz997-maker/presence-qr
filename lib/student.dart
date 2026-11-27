import 'package:flutter/material.dart';
import 'stats.dart';
import 'justif.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

// Distance maximale autorisée (en mètres).
const double kDistanceMax = 100;

class StudentHome extends StatefulWidget {
  final String uid;
  final String nom;
  final String groupe;
  final String numero;

  const StudentHome({
    super.key,
    required this.uid,
    required this.nom,
    required this.groupe,
    required this.numero,
  });

  @override
  State<StudentHome> createState() => _StudentHomeState();
}

class _StudentHomeState extends State<StudentHome> {
  final _code = TextEditingController();
  bool _loading = false;
  String? _msg;
  bool _ok = false;


  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  // Retourne null si la présence est enregistrée, sinon le motif du refus.
  Future<String?> _valider(String raw) async {
    final parts = raw.trim().split('|');
    if (parts.length != 2) return 'Code invalide.';
    final id = parts[0];
    final jeton = parts[1];

    final db = FirebaseFirestore.instance;
    final sRef = db.collection('seances').doc(id);
    final snap = await sRef.get();
    if (!snap.exists) return 'Séance introuvable.';
    final s = snap.data()!;

    if (s['ouverte'] != true) return 'Séance clôturée.';
    if (jeton != s['jeton'] && jeton != s['jetonPrecedent']) {
      return 'Code expiré.';
    }
    if ('${s['groupe']}'.trim() != widget.groupe.trim()) {
      return 'Vous n\'appartenez pas à ce groupe.';
    }

    LocationPermission perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied ||
        perm == LocationPermission.deniedForever) {
      return 'Localisation refusée.';
    }
    final pos = await Geolocator.getCurrentPosition();
    final distance = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      (s['lat'] as num).toDouble(),
      (s['lng'] as num).toDouble(),
    );
    if (distance > kDistanceMax) {
      return 'Hors de la salle (${distance.round()} m).';
    }

    final pRef = sRef.collection('presences').doc(widget.uid);
    if ((await pRef.get()).exists) {
      return 'Présence déjà enregistrée.';
    }
    await pRef.set({
      'nom': widget.nom,
      'numeroInscription': widget.numero,
      'groupe': widget.groupe,
      'scanneLe': FieldValue.serverTimestamp(),
      'distance': distance.round(),
      'manuel': false,
      'jeton': jeton,
    });
    return null;
  }

  Future<void> _submit() async {
    if (_code.text.trim().isEmpty) return;
    setState(() {
      _loading = true;
      _msg = null;
    });
    try {
      final erreur = await _valider(_code.text);
      if (!mounted) return;
      setState(() {
        _ok = erreur == null;
        _msg = erreur ?? 'Présence enregistrée ✅';
      });
      if (erreur == null) _code.clear();
    } catch (e) {
      if (mounted) {
        setState(() {
          _ok = false;
          _msg = 'Erreur : $e';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }
  Future<void> _scanner() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          appBar: AppBar(title: const Text('Scanner le QR')),
          body: MobileScanner(
            onDetect: (capture) {
              final v = capture.barcodes.first.rawValue;
              if (v != null) Navigator.of(ctx).pop(v);
            },
          ),
        ),
      ),
    );
    if (code != null) {
      _code.text = code;
      _submit();
    }
  }
  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              const Icon(Icons.school, size: 70, color: Colors.blue),
              const SizedBox(height: 8),
              Text(
                'Bonjour ${widget.nom}',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text('Groupe : ${widget.groupe} · N° ${widget.numero}'),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _scanner,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scanner le QR'),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _code,
                decoration: const InputDecoration(
                  labelText: 'Code de la séance (collez le texte du QR)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  onPressed: _loading ? null : _submit,
                  icon: const Icon(Icons.check),
                  label: _loading
                      ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                      : const Text('Valider ma présence'),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => StudentHistoryPage(
                      uid: widget.uid,
                      groupe: widget.groupe,
                    ),
                  ),
                ),
                icon: const Icon(Icons.history),
                label: const Text('Mon historique'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const JustifierPage()),
                ),
                icon: const Icon(Icons.attach_file),
                label: const Text('Justifier une absence'),
              ),
              if (_msg != null) ...[
                const SizedBox(height: 16),
                Text(
                  _msg!,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: _ok ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}