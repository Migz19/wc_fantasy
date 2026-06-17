import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Manual Android Firebase setup using google-services.json
  await Firebase.initializeApp();

  if (FirebaseAuth.instance.currentUser == null) {
    await FirebaseAuth.instance.signInAnonymously();
  }

  runApp(const FantasyApp());
}

class FantasyApp extends StatelessWidget {
  const FantasyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'World Cup Fantasy',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorSchemeSeed: Colors.green,
        scaffoldBackgroundColor: const Color(0xFF0F172A),
      ),
      home: const HomeScreen(),
    );
  }
}

class FantasyRepo {
  final FirebaseFirestore firestore = FirebaseFirestore.instance;
  final FirebaseAuth auth = FirebaseAuth.instance;

  String get uid => auth.currentUser!.uid;

  DocumentReference<Map<String, dynamic>> leagueRef(String code) {
    return firestore.collection('leagues').doc(code.toUpperCase().trim());
  }

  CollectionReference<Map<String, dynamic>> playersRef(String code) {
    return leagueRef(code).collection('players');
  }

  DocumentReference<Map<String, dynamic>> myPlayerRef(String code) {
    return playersRef(code).doc(uid);
  }

  Future<String> createLeague(String leagueName) async {
    final code = await _generateCode();

    await leagueRef(code).set({
      'name':
          leagueName.trim().isEmpty ? 'World Cup Fantasy' : leagueName.trim(),
      'rounds': ['Matchday 1', 'Matchday 2', 'Matchday 3'],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });

    return code;
  }

  Future<bool> leagueExists(String code) async {
    final doc = await leagueRef(code).get();
    return doc.exists;
  }

  Future<void> joinLeague({
    required String code,
    required String playerName,
  }) async {
    final leagueDoc = await leagueRef(code).get();

    if (!leagueDoc.exists) {
      throw Exception('League not found');
    }

    final data = leagueDoc.data() ?? {};
    final rounds = List<String>.from(
      (data['rounds'] as List<dynamic>? ?? []).map((e) => e.toString()),
    );

    final scores = {
      for (final round in rounds) round: 0,
    };

    await myPlayerRef(code).set({
      'name': playerName.trim(),
      'scores': scores,
      'total': 0,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> updateScore({
    required String code,
    required String round,
    required int score,
  }) async {
    final playerRef = myPlayerRef(code);

    final playerDoc = await playerRef.get();
    final data = playerDoc.data() ?? {};

    final scores = Map<String, dynamic>.from(data['scores'] ?? {});
    scores[round] = score < 0 ? 0 : score;

    final total = scores.values.fold<int>(
      0,
      (runningTotal, value) =>
          runningTotal + (value is num ? value.toInt() : 0),
    );

    await playerRef.set({
      'scores': scores,
      'total': total,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> addRound({
    required String code,
    required String round,
  }) async {
    final cleanRound = round.trim();
    if (cleanRound.isEmpty) return;

    await leagueRef(code).update({
      'rounds': FieldValue.arrayUnion([cleanRound]),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> leagueStream(String code) {
    return leagueRef(code).snapshots();
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> playersStream(String code) {
    return playersRef(code).snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> myPlayerStream(String code) {
    return myPlayerRef(code).snapshots();
  }

  Future<String> _generateCode() async {
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    final random = Random.secure();

    for (int i = 0; i < 20; i++) {
      final code = List.generate(
        6,
        (_) => chars[random.nextInt(chars.length)],
      ).join();

      if (!await leagueExists(code)) {
        return code;
      }
    }

    throw Exception('Could not create league code');
  }
}

final repo = FantasyRepo();

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final leagueNameController = TextEditingController(text: 'World Cup Fantasy');
  final codeController = TextEditingController();

  bool loading = false;

  @override
  void dispose() {
    leagueNameController.dispose();
    codeController.dispose();
    super.dispose();
  }

  Future<void> createLeague() async {
    setState(() => loading = true);

    try {
      final code = await repo.createLeague(leagueNameController.text);

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => JoinScreen(leagueCode: code),
        ),
      );
    } catch (e) {
      showMessage(e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> joinExistingLeague() async {
    final code = codeController.text.trim().toUpperCase();

    if (code.isEmpty) {
      showMessage('Enter league code');
      return;
    }

    setState(() => loading = true);

    try {
      final exists = await repo.leagueExists(code);

      if (!exists) {
        showMessage('League not found');
        return;
      }

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => JoinScreen(leagueCode: code),
        ),
      );
    } catch (e) {
      showMessage(e.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message.replaceFirst('Exception: ', ''))),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'World Cup Fantasy',
              style: TextStyle(fontSize: 34, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Create a league, share the code, and let your friends add their scores.',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 24),
            AppBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Create League',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: leagueNameController,
                    decoration: const InputDecoration(
                      labelText: 'League name',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: loading ? null : createLeague,
                    child: const Text('Create League'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            AppBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Join League',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'League code',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: loading ? null : joinExistingLeague,
                    child: const Text('Join League'),
                  ),
                ],
              ),
            ),
            if (loading) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}

class JoinScreen extends StatefulWidget {
  const JoinScreen({
    super.key,
    required this.leagueCode,
  });

  final String leagueCode;

  @override
  State<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends State<JoinScreen> {
  final nameController = TextEditingController();
  bool loading = false;

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  Future<void> join() async {
    final name = nameController.text.trim();

    if (name.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter your name')),
      );
      return;
    }

    setState(() => loading = true);

    try {
      await repo.joinLeague(
        code: widget.leagueCode,
        playerName: name,
      );

      if (!mounted) return;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => LeagueScreen(leagueCode: widget.leagueCode),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: PageShell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'League Code: ${widget.leagueCode}',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 8),
            Text(
              'Share this code with your friends.',
              style: TextStyle(color: Colors.white.withValues(alpha: 0.7)),
            ),
            const SizedBox(height: 24),
            AppBox(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'Your name',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => join(),
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: loading ? null : join,
                    child: const Text('Enter League'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class LeagueScreen extends StatefulWidget {
  const LeagueScreen({
    super.key,
    required this.leagueCode,
  });

  final String leagueCode;

  @override
  State<LeagueScreen> createState() => _LeagueScreenState();
}

class _LeagueScreenState extends State<LeagueScreen> {
  final roundController = TextEditingController();

  @override
  void dispose() {
    roundController.dispose();
    super.dispose();
  }

  Future<void> addRound() async {
    final round = roundController.text.trim();

    if (round.isEmpty) return;

    await repo.addRound(
      code: widget.leagueCode,
      round: round,
    );

    roundController.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: repo.leagueStream(widget.leagueCode),
        builder: (context, leagueSnapshot) {
          if (leagueSnapshot.hasError) {
            return ErrorBox(message: leagueSnapshot.error.toString());
          }

          if (!leagueSnapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final leagueData = leagueSnapshot.data!.data() ?? {};
          final leagueName = leagueData['name']?.toString() ?? 'Fantasy League';

          final rounds = List<String>.from(
            (leagueData['rounds'] as List<dynamic>? ?? []).map(
              (e) => e.toString(),
            ),
          );

          return CustomScrollView(
            slivers: [
              SliverAppBar.large(
                pinned: true,
                title: Text(leagueName),
                actions: [
                  IconButton(
                    icon: const Icon(Icons.info_outline),
                    onPressed: () {
                      showDialog(
                        context: context,
                        builder: (_) => AlertDialog(
                          title: const Text('League Code'),
                          content: SelectableText(
                            widget.leagueCode,
                            style: const TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Close'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ],
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CodeBox(code: widget.leagueCode),
                      const SizedBox(height: 16),
                      LeaderboardBox(code: widget.leagueCode),
                      const SizedBox(height: 16),
                      MyScoresBox(
                        code: widget.leagueCode,
                        rounds: rounds,
                      ),
                      const SizedBox(height: 16),
                      AppBox(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Add Round / Matchday',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: roundController,
                              decoration: const InputDecoration(
                                labelText: 'Example: Round of 16',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: addRound,
                              child: const Text('Add Round'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class LeaderboardBox extends StatelessWidget {
  const LeaderboardBox({
    super.key,
    required this.code,
  });

  final String code;

  @override
  Widget build(BuildContext context) {
    return AppBox(
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: repo.playersStream(code),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(snapshot.error.toString());
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final players = snapshot.data!.docs.toList();

          players.sort((a, b) {
            final aTotal = a.data()['total'] is num
                ? (a.data()['total'] as num).toInt()
                : 0;
            final bTotal = b.data()['total'] is num
                ? (b.data()['total'] as num).toInt()
                : 0;
            return bTotal.compareTo(aTotal);
          });

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Leaderboard',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 12),
              if (players.isEmpty)
                const Text('No players yet.')
              else
                ...List.generate(players.length, (index) {
                  final data = players[index].data();
                  final name = data['name']?.toString() ?? 'Player';
                  final total =
                      data['total'] is num ? (data['total'] as num).toInt() : 0;
                  final isMe = players[index].id == repo.uid;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isMe
                          ? const Color(0xFF064E3B)
                          : const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 42,
                          child: Text(
                            index == 0
                                ? '🥇'
                                : index == 1
                                    ? '🥈'
                                    : index == 2
                                        ? '🥉'
                                        : '#${index + 1}',
                            style: const TextStyle(fontSize: 20),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            isMe ? '$name  •  You' : name,
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                        Text(
                          total.toString(),
                          style: const TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class MyScoresBox extends StatelessWidget {
  const MyScoresBox({
    super.key,
    required this.code,
    required this.rounds,
  });

  final String code;
  final List<String> rounds;

  @override
  Widget build(BuildContext context) {
    return AppBox(
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: repo.myPlayerStream(code),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Text(snapshot.error.toString());
          }

          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }

          final data = snapshot.data!.data() ?? {};
          final scores = Map<String, dynamic>.from(data['scores'] ?? {});
          final total =
              data['total'] is num ? (data['total'] as num).toInt() : 0;

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'My Scores',
                      style:
                          TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
                    ),
                  ),
                  Chip(label: Text('Total: $total')),
                ],
              ),
              const SizedBox(height: 12),
              if (rounds.isEmpty)
                const Text('No rounds yet.')
              else
                ...rounds.map((round) {
                  final score =
                      scores[round] is num ? (scores[round] as num).toInt() : 0;

                  return ScoreInputRow(
                    code: code,
                    round: round,
                    score: score,
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class ScoreInputRow extends StatefulWidget {
  const ScoreInputRow({
    super.key,
    required this.code,
    required this.round,
    required this.score,
  });

  final String code;
  final String round;
  final int score;

  @override
  State<ScoreInputRow> createState() => _ScoreInputRowState();
}

class _ScoreInputRowState extends State<ScoreInputRow> {
  late final TextEditingController controller;

  @override
  void initState() {
    super.initState();
    controller = TextEditingController(text: widget.score.toString());
  }

  @override
  void didUpdateWidget(covariant ScoreInputRow oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.score != widget.score) {
      controller.text = widget.score.toString();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> saveScore() async {
    final value = int.tryParse(controller.text.trim()) ?? 0;

    await repo.updateScore(
      code: widget.code,
      round: widget.round,
      score: value,
    );

    if (!mounted) return;
    FocusScope.of(context).unfocus();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              widget.round,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          SizedBox(
            width: 90,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) => saveScore(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            onPressed: saveScore,
            icon: const Icon(Icons.check),
          ),
        ],
      ),
    );
  }
}

class CodeBox extends StatelessWidget {
  const CodeBox({
    super.key,
    required this.code,
  });

  final String code;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF064E3B),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        'Share league code: $code',
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }
}

class AppBox extends StatelessWidget {
  const AppBox({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF111827),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    );
  }
}

class PageShell extends StatelessWidget {
  const PageShell({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: child,
          ),
        ),
      ),
    );
  }
}

class ErrorBox extends StatelessWidget {
  const ErrorBox({
    super.key,
    required this.message,
  });

  final String message;

  @override
  Widget build(BuildContext context) {
    return PageShell(
      child: AppBox(
        child: Text(
          message,
          style: const TextStyle(color: Colors.redAccent),
        ),
      ),
    );
  }
}
