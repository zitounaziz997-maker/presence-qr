import 'package:flutter/material.dart';
import 'teacher.dart';
import 'student.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (kIsWeb) {
    await Firebase.initializeApp(
      options: const FirebaseOptions(
        apiKey: 'AIzaSyDpPhL76zz40mIoU9h0ncO81Tr_3_oS2jI',
        authDomain: 'presence-qr-cc8c7.firebaseapp.com',
        projectId: 'presence-qr-cc8c7',
        storageBucket: 'presence-qr-cc8c7.firebasestorage.app',
        messagingSenderId: '301772826102',
        appId: '1:301772826102:web:f8a456794826a083bc13d7',
      ),
    );
  } else {
    await Firebase.initializeApp();
  }
  await FirebaseAppCheck.instance.activate(
    providerAndroid: AndroidDebugProvider(),
    providerWeb: ReCaptchaV3Provider('debug-key'),
  );
  runApp(const PresenceApp());
}

class PresenceApp extends StatelessWidget {
  const PresenceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Presence QR',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}

// Decide quelle page afficher selon l'état de connexion.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final user = snap.data;
        if (user == null) return const HomePage();
        return DashboardPage(uid: user.uid);
      },
    );
  }
}

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  void _open(BuildContext context, String role) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => AuthPage(role: role)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text('Presence QR'),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.qr_code_scanner, size: 90, color: Colors.blue),
              const SizedBox(height: 20),
              const Text(
                'Bienvenue !',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              const Text(
                'Gestion de présence par QR Code',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _open(context, 'etudiant'),
                  icon: const Icon(Icons.school),
                  label: const Text('Espace Étudiant'),
                ),
              ),
              const SizedBox(height: 15),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () => _open(context, 'enseignant'),
                  icon: const Icon(Icons.person),
                  label: const Text('Espace Enseignant'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Page de connexion / inscription (étudiant ou enseignant).
class AuthPage extends StatefulWidget {
  final String role; // 'etudiant' ou 'enseignant'
  const AuthPage({super.key, required this.role});

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _nom = TextEditingController();
  final _groupe = TextEditingController();
  final _numero = TextEditingController();

  bool _isLogin = true;
  bool _loading = false;
  String? _error;

  bool get _isStudent => widget.role == 'etudiant';

  @override
  void dispose() {
    _email.dispose();
    _pass.dispose();
    _nom.dispose();
    _groupe.dispose();
    _numero.dispose();
    super.dispose();
  }

  String _message(String code) {
    switch (code) {
      case 'weak-password':
        return 'Mot de passe trop faible (6 caractères minimum).';
      case 'email-already-in-use':
        return 'Cet e-mail est déjà utilisé.';
      case 'invalid-email':
        return 'Adresse e-mail invalide.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'E-mail ou mot de passe incorrect.';
      case 'network-request-failed':
        return 'Problème de connexion internet.';
      default:
        return 'Erreur : $code';
    }
  }

  Future<void> _submit() async {
    final email = _email.text.trim();
    final pass = _pass.text;

    if (email.isEmpty || pass.isEmpty) {
      setState(() => _error = 'Veuillez remplir l\'e-mail et le mot de passe.');
      return;
    }
    if (!_isLogin) {
      if (_nom.text.trim().isEmpty) {
        setState(() => _error = 'Veuillez saisir votre nom.');
        return;
      }
      if (_isStudent &&
          (_groupe.text.trim().isEmpty || _numero.text.trim().isEmpty)) {
        setState(() => _error = 'Veuillez saisir le groupe et le numéro d\'inscription.');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final auth = FirebaseAuth.instance;
      final db = FirebaseFirestore.instance;

      if (_isLogin) {
        final cred = await auth.signInWithEmailAndPassword(
          email: email,
          password: pass,
        );
        final doc = await db.collection('users').doc(cred.user!.uid).get();
        final role = doc.data()?['role'];
        if (doc.exists && role != widget.role) {
          await auth.signOut();
          if (mounted) {
            setState(() => _error = 'Ce compte est un compte $role, pas ${widget.role}.');
          }
          return;
        }
      } else {
        final cred = await auth.createUserWithEmailAndPassword(
          email: email,
          password: pass,
        );
        await db.collection('users').doc(cred.user!.uid).set({
          'nom': _nom.text.trim(),
          'role': widget.role,
          'groupe': _isStudent ? _groupe.text.trim() : null,
          'numeroInscription': _isStudent ? _numero.text.trim() : null,
        });
      }

      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } on FirebaseAuthException catch (e) {
      if (mounted) setState(() => _error = _message(e.code));
    } catch (e) {
      if (mounted) setState(() => _error = 'Erreur : $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = _isStudent ? 'Espace Étudiant' : 'Espace Enseignant';
    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: Text(title),
        centerTitle: true,
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Text(
                  _isLogin ? 'Connexion' : 'Créer un compte',
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),
                if (!_isLogin) ...[
                  TextField(
                    controller: _nom,
                    decoration: const InputDecoration(
                      labelText: 'Nom complet',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (!_isLogin && _isStudent) ...[
                  TextField(
                    controller: _groupe,
                    decoration: const InputDecoration(
                      labelText: 'Groupe (ex : BC3-1)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _numero,
                    decoration: const InputDecoration(
                      labelText: 'Numéro d\'inscription',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                TextField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'E-mail',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _pass,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: 'Mot de passe',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(_error!, style: const TextStyle(color: Colors.red)),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                        : Text(_isLogin ? 'Se connecter' : 'S\'inscrire'),
                  ),
                ),
                TextButton(
                  onPressed: _loading
                      ? null
                      : () => setState(() {
                    _isLogin = !_isLogin;
                    _error = null;
                  }),
                  child: Text(
                    _isLogin
                        ? 'Pas de compte ? Créer un compte'
                        : 'Déjà un compte ? Se connecter',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Page affichée après connexion : choisit l'espace selon le rôle.
class DashboardPage extends StatelessWidget {
  final String uid;
  const DashboardPage({super.key, required this.uid});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Presence QR'),
        backgroundColor: Colors.blue,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Déconnexion',
            onPressed: () => FirebaseAuth.instance.signOut(),
          ),
        ],
      ),
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .snapshots(),
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('Erreur : ${snap.error}'));
          }
          final data = snap.data?.data();
          if (data == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data['role'] != 'etudiant') {
            return TeacherHome(uid: uid, nom: '${data['nom']}');
          }
          return StudentHome(
            uid: uid,
            nom: '${data['nom']}',
            groupe: '${data['groupe']}',
            numero: '${data['numeroInscription']}',
          );
        },
      ),
    );
  }
}
