#!/bin/bash
set -e

echo "Installing Flutter in Codespace..."
git clone https://github.com/flutter/flutter.git -b stable --depth 1 ~/flutter
export PATH="$PATH:$HOME/flutter/bin"
flutter precache --ios --android

echo "Creating KulVriksh project..."
flutter create --org com.balinder.kulvriksh --project-name kulvriksh .

cat << 'PUBSPEC' > pubspec.yaml
name: kulvriksh
description: KulVriksh - Collaborative family tree app for iOS and Android.
publish_to: 'none'
version: 1.0.0+1

environment:
  sdk: '>=3.4.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  cupertino_icons: ^1.0.8
  supabase_flutter: ^2.8.0
  image_picker: ^1.1.2
  intl: ^0.19.0
  pdf: ^3.11.1
  printing: ^5.13.4

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^4.0.0

flutter:
  uses-material-design: true
PUBSPEC

flutter pub get

mkdir -p lib/models lib/services lib/screens lib/widgets docs

cat << 'MAIN' > lib/main.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'screens/auth_screen.dart';
import 'screens/home_tree_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://gouhnkiciquzagnasyfy.supabase.co',
    anonKey: 'sb_publishable_ka8eraM2GwEJ2OAJSeJ6VA_9rJkG4Kq',
  );

  runApp(const KulVrikshApp());
}

final supabase = Supabase.instance.client;

class KulVrikshApp extends StatelessWidget {
  const KulVrikshApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'KulVriksh',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.light,
        scaffoldBackgroundColor: const Color(0xFFF2F2F7),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF007AFF),
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF2F2F7),
          elevation: 0,
          scrolledUnderElevation: 0.5,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: Colors.black,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
          ),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF000000),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0A84FF),
          brightness: Brightness.dark,
          surface: const Color(0xFF1C1C1E),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF000000),
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.4,
          ),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF1C1C1E),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
      ),
      home: StreamBuilder<AuthState>(
        stream: supabase.auth.onAuthStateChange,
        builder: (context, snapshot) {
          final session = supabase.auth.currentSession;
          if (session != null) {
            return const HomeTreeScreen();
          }
          return const AuthScreen();
        },
      ),
    );
  }
}
MAIN

cat << 'MODELS' > lib/models/tree_models.dart
class FamilyTree {
  final String id;
  final String name;
  final String? description;
  final String inviteCode;

  FamilyTree({
    required this.id,
    required this.name,
    this.description,
    required this.inviteCode,
  });

  factory FamilyTree.fromJson(Map<String, dynamic> json) => FamilyTree(
        id: json['id'],
        name: json['name'],
        description: json['description'],
        inviteCode: json['invite_code'],
      );
}

class Person {
  final String id;
  final String treeId;
  final String firstName;
  final String lastName;
  final String? maidenName;
  final String? gender;
  final DateTime? birthDate;
  final DateTime? deathDate;
  final String? birthPlace;
  final String? bio;
  final String? photoUrl;
  final int generationLevel;

  Person({
    required this.id,
    required this.treeId,
    required this.firstName,
    required this.lastName,
    this.maidenName,
    this.gender,
    this.birthDate,
    this.deathDate,
    this.birthPlace,
    this.bio,
    this.photoUrl,
    this.generationLevel = 0,
  });

  String get fullName => '$firstName $lastName';

  String get lifespan {
    final b = birthDate?.year.toString() ?? '?';
    if (deathDate != null) return '$b – ${deathDate!.year}';
    return birthDate != null ? 'b. $b' : '';
  }

  factory Person.fromJson(Map<String, dynamic> json) => Person(
        id: json['id'],
        treeId: json['tree_id'],
        firstName: json['first_name'],
        lastName: json['last_name'],
        maidenName: json['maiden_name'],
        gender: json['gender'],
        birthDate: json['birth_date'] != null
            ? DateTime.tryParse(json['birth_date'])
            : null,
        deathDate: json['death_date'] != null
            ? DateTime.tryParse(json['death_date'])
            : null,
        birthPlace: json['birth_place'],
        bio: json['bio'],
        photoUrl: json['photo_url'],
        generationLevel: json['generation_level'] ?? 0,
      );
}

class TreeRelationship {
  final String id;
  final String personAId;
  final String personBId;
  final String relationType;

  TreeRelationship({
    required this.id,
    required this.personAId,
    required this.personBId,
    required this.relationType,
  });

  factory TreeRelationship.fromJson(Map<String, dynamic> json) =>
      TreeRelationship(
        id: json['id'],
        personAId: json['person_a_id'],
        personBId: json['person_b_id'],
        relationType: json['relation_type'],
      );
}
MODELS

cat << 'PHOTO' > lib/services/photo_service.dart
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../main.dart';

class PhotoService {
  static final _picker = ImagePicker();

  static Future<String?> pickAndUploadPortrait(String treeId) async {
    final XFile? picked = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 82,
    );
    if (picked == null) return null;

    final file = File(picked.path);
    final ext = picked.path.split('.').last;
    final fileName = '$treeId/${DateTime.now().millisecondsSinceEpoch}.$ext';

    await supabase.storage.from('portraits').upload(
          fileName,
          file,
          fileOptions: const FileOptions(upsert: true),
        );

    return supabase.storage.from('portraits').getPublicUrl(fileName);
  }
}
PHOTO

cat << 'PRINT' > lib/services/print_service.dart
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models/tree_models.dart';

class TreePrintService {
  static Future<void> openPrintPreview(
    BuildContext context, {
    required FamilyTree tree,
    required List<Person> people,
    required List<TreeRelationship> relationships,
  }) async {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _PrintPreviewPage(
          tree: tree,
          people: people,
          relationships: relationships,
        ),
      ),
    );
  }

  static Future<Uint8List> generateTreePosterPdf({
    required PdfPageFormat format,
    required FamilyTree tree,
    required List<Person> people,
    required List<TreeRelationship> relationships,
  }) async {
    final doc = pw.Document();
    final Map<int, List<Person>> generations = {};
    for (final p in people) {
      generations.putIfAbsent(p.generationLevel, () => []).add(p);
    }
    final sortedLevels = generations.keys.toList()..sort();

    doc.addPage(
      pw.Page(
        pageFormat: format.landscape,
        margin: const pw.EdgeInsets.all(28),
        build: (pw.Context ctx) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Text(
                '${tree.name.toUpperCase()} — KULVRIKSH',
                style: pw.TextStyle(
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                  letterSpacing: 1.4,
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Divider(color: PdfColors.grey400, thickness: 0.8),
              pw.SizedBox(height: 16),
              pw.Expanded(
                child: pw.Column(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                  children: sortedLevels.map((level) {
                    final rowPeople = generations[level]!;
                    return pw.Column(
                      children: [
                        pw.Wrap(
                          spacing: 14,
                          runSpacing: 10,
                          alignment: pw.WrapAlignment.center,
                          children: rowPeople.map((person) {
                            return pw.Container(
                              width: 125,
                              padding: const pw.EdgeInsets.all(8),
                              decoration: pw.BoxDecoration(
                                border: pw.Border.all(
                                  color: PdfColors.grey500,
                                  width: 0.8,
                                ),
                                borderRadius: pw.BorderRadius.circular(8),
                                color: PdfColors.grey100,
                              ),
                              child: pw.Column(
                                children: [
                                  pw.Text(
                                    person.fullName,
                                    textAlign: pw.TextAlign.center,
                                    style: pw.TextStyle(
                                      fontSize: 10,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  if (person.maidenName != null &&
                                      person.maidenName!.isNotEmpty)
                                    pw.Text(
                                      '(née ${person.maidenName})',
                                      style: const pw.TextStyle(
                                        fontSize: 8,
                                        color: PdfColors.grey700,
                                      ),
                                    ),
                                  if (person.lifespan.isNotEmpty)
                                    pw.Padding(
                                      padding: const pw.EdgeInsets.only(top: 3),
                                      child: pw.Text(
                                        person.lifespan,
                                        style: const pw.TextStyle(
                                          fontSize: 8.5,
                                          color: PdfColors.grey800,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                        if (level != sortedLevels.last)
                          pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(vertical: 6),
                            child: pw.Container(
                              width: 1.2,
                              height: 18,
                              color: PdfColors.grey500,
                            ),
                          ),
                      ],
                    );
                  }).toList(),
                ),
              ),
              pw.SizedBox(height: 10),
              pw.Text(
                'Created with KulVriksh • ${people.length} Family Members',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static Future<Uint8List> generateDirectoryBookletPdf({
    required PdfPageFormat format,
    required FamilyTree tree,
    required List<Person> people,
  }) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: format.portrait,
        margin: const pw.EdgeInsets.all(32),
        header: (ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 12),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                '${tree.name} — KulVriksh Register',
                style: pw.TextStyle(
                  fontSize: 13,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.Text(
                'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
              ),
            ],
          ),
        ),
        build: (ctx) => people.map((p) {
          return pw.Container(
            margin: const pw.EdgeInsets.only(bottom: 12),
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      p.fullName,
                      style: pw.TextStyle(
                        fontSize: 13,
                        fontWeight: pw.FontWeight.bold,
                      ),
                    ),
                    pw.Text(
                      p.lifespan,
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ],
                ),
                if (p.birthPlace != null && p.birthPlace!.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 3),
                    child: pw.Text(
                      'Birthplace: ${p.birthPlace}',
                      style: const pw.TextStyle(
                        fontSize: 10,
                        color: PdfColors.grey700,
                      ),
                    ),
                  ),
                if (p.bio != null && p.bio!.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(top: 6),
                    child: pw.Text(
                      p.bio!,
                      style: const pw.TextStyle(fontSize: 10.5),
                    ),
                  ),
              ],
            ),
          );
        }).toList(),
      ),
    );
    return doc.save();
  }
}

class _PrintPreviewPage extends StatefulWidget {
  final FamilyTree tree;
  final List<Person> people;
  final List<TreeRelationship> relationships;

  const _PrintPreviewPage({
    required this.tree,
    required this.people,
    required this.relationships,
  });

  @override
  State<_PrintPreviewPage> createState() => _PrintPreviewPageState();
}

class _PrintPreviewPageState extends State<_PrintPreviewPage> {
  bool _isPosterMode = true;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Print & Export PDF'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: true,
                  label: Text('Tree Poster'),
                  icon: Icon(Icons.account_tree_outlined, size: 18),
                ),
                ButtonSegment(
                  value: false,
                  label: Text('Family Booklet'),
                  icon: Icon(Icons.menu_book_outlined, size: 18),
                ),
              ],
              selected: {_isPosterMode},
              onSelectionChanged: (val) {
                setState(() => _isPosterMode = val.first);
              },
            ),
          ),
        ),
      ),
      body: PdfPreview(
        canChangeOrientation: false,
        canDebug: false,
        pdfFileName: '${widget.tree.name.replaceAll(' ', '_')}_KulVriksh.pdf',
        build: (format) {
          if (_isPosterMode) {
            return TreePrintService.generateTreePosterPdf(
              format: format,
              tree: widget.tree,
              people: widget.people,
              relationships: widget.relationships,
            );
          } else {
            return TreePrintService.generateDirectoryBookletPdf(
              format: format,
              tree: widget.tree,
              people: widget.people,
            );
          }
        },
      ),
    );
  }
}
PRINT

cat << 'PAINTER' > lib/widgets/tree_canvas_painter.dart
import 'package:flutter/material.dart';
import '../models/tree_models.dart';

class TreeConnectorPainter extends CustomPainter {
  final Map<String, Offset> nodeCenters;
  final List<TreeRelationship> relationships;
  final Color lineColor;
  final Color spouseColor;

  TreeConnectorPainter({
    required this.nodeCenters,
    required this.relationships,
    required this.lineColor,
    required this.spouseColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final parentPaint = Paint()
      ..color = lineColor
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final spousePaint = Paint()
      ..color = spouseColor
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    for (final rel in relationships) {
      final start = nodeCenters[rel.personAId];
      final end = nodeCenters[rel.personBId];
      if (start == null || end == null) continue;

      if (rel.relationType == 'spouse') {
        canvas.drawLine(start, end, spousePaint);
      } else {
        final midY = (start.dy + end.dy) / 2;
        final path = Path()
          ..moveTo(start.dx, start.dy)
          ..cubicTo(start.dx, midY, end.dx, midY, end.dx, end.dy);
        canvas.drawPath(path, parentPaint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant TreeConnectorPainter oldDelegate) => true;
}
PAINTER

cat << 'AUTH' > lib/screens/auth_screen.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../main.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignUp = false;
  bool _loading = false;

  Future<void> _submit() async {
    setState(() => _loading = true);
    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();
      if (_isSignUp) {
        await supabase.auth.signUp(email: email, password: password);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Account created! Welcome to KulVriksh.')),
          );
        }
      } else {
        await supabase.auth.signInWithPassword(email: email, password: password);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    CupertinoIcons.tree,
                    size: 64,
                    color: Color(0xFF007AFF),
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'KulVriksh',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Preserve your family lineage, connect across generations, and share with relatives and friends.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15,
                      color: Theme.of(context).hintColor,
                    ),
                  ),
                  const SizedBox(height: 32),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          TextField(
                            controller: _emailController,
                            keyboardType: TextInputType.emailAddress,
                            decoration: const InputDecoration(
                              labelText: 'Email',
                              border: InputBorder.none,
                            ),
                          ),
                          const Divider(height: 1),
                          TextField(
                            controller: _passwordController,
                            obscureText: true,
                            decoration: const InputDecoration(
                              labelText: 'Password',
                              border: InputBorder.none,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  CupertinoButton.filled(
                    borderRadius: BorderRadius.circular(14),
                    onPressed: _loading ? null : _submit,
                    child: _loading
                        ? const CupertinoActivityIndicator(color: Colors.white)
                        : Text(_isSignUp ? 'Create Account' : 'Sign In'),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: () => setState(() => _isSignUp = !_isSignUp),
                    child: Text(
                      _isSignUp
                          ? 'Already have an account? Sign In'
                          : 'New here? Create an Account',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
AUTH

cat << 'HOME' > lib/screens/home_tree_screen.dart
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../main.dart';
import '../models/tree_models.dart';
import '../services/photo_service.dart';
import '../services/print_service.dart';
import '../widgets/tree_canvas_painter.dart';

class HomeTreeScreen extends StatefulWidget {
  const HomeTreeScreen({super.key});

  @override
  State<HomeTreeScreen> createState() => _HomeTreeScreenState();
}

class _HomeTreeScreenState extends State<HomeTreeScreen> {
  List<FamilyTree> _trees = [];
  FamilyTree? _activeTree;
  List<Person> _people = [];
  List<TreeRelationship> _relationships = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadTrees();
  }

  Future<void> _loadTrees() async {
    setState(() => _loading = true);
    final res = await supabase.from('family_trees').select();
    final trees = (res as List).map((e) => FamilyTree.fromJson(e)).toList();
    setState(() {
      _trees = trees;
      if (trees.isNotEmpty) {
        _activeTree = _activeTree != null &&
                trees.any((t) => t.id == _activeTree!.id)
            ? trees.firstWhere((t) => t.id == _activeTree!.id)
            : trees.first;
      } else {
        _activeTree = null;
      }
      _loading = false;
    });
    if (_activeTree != null) {
      await _loadTreeData(_activeTree!.id);
    }
  }

  Future<void> _loadTreeData(String treeId) async {
    final pRes = await supabase
        .from('people')
        .select()
        .eq('tree_id', treeId)
        .order('generation_level', ascending: true)
        .order('created_at', ascending: true);
    final rRes = await supabase
        .from('relationships')
        .select()
        .eq('tree_id', treeId);

    setState(() {
      _people = (pRes as List).map((e) => Person.fromJson(e)).toList();
      _relationships =
          (rRes as List).map((e) => TreeRelationship.fromJson(e)).toList();
    });
  }

  Future<void> _showAccountSheet() async {
    final email = supabase.auth.currentUser?.email ?? 'Signed in user';
    await showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: const Text('Account & Privacy'),
        message: Text(email),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.auth.signOut();
            },
            child: const Text('Sign Out'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () {
              Navigator.pop(ctx);
              _confirmDeleteAccount();
            },
            child: const Text('Delete Account & All Data'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
      ),
    );
  }

  Future<void> _confirmDeleteAccount() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Delete Account?'),
        content: const Text(
          'This permanently deletes your login and any family trees you created. This action cannot be undone.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await supabase.rpc('delete_own_account');
      await supabase.auth.signOut();
    }
  }

  Future<void> _showCreateOrJoinTreeDialog() async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();

    await showCupertinoModalPopup(
      context: context,
      builder: (ctx) => Material(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            24,
            24,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Create or Join a Family Tree',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'New Family Tree Name (e.g. Grak Parivaar)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              CupertinoButton.filled(
                onPressed: () async {
                  if (nameCtrl.text.trim().isEmpty) return;
                  final userId = supabase.auth.currentUser!.id;
                  final inserted = await supabase
                      .from('family_trees')
                      .insert({
                        'name': nameCtrl.text.trim(),
                        'created_by': userId,
                      })
                      .select()
                      .single();
                  await supabase.from('tree_members').insert({
                    'tree_id': inserted['id'],
                    'user_id': userId,
                    'role': 'admin',
                  });
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _loadTrees();
                },
                child: const Text('Create New Tree'),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Divider(),
              ),
              TextField(
                controller: codeCtrl,
                textCapitalization: TextCapitalization.characters,
                decoration: const InputDecoration(
                  labelText: 'Have an 8-digit Invite Code? Enter here',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              CupertinoButton(
                color: CupertinoColors.systemGrey5,
                onPressed: () async {
                  if (codeCtrl.text.trim().isEmpty) return;
                  await supabase.rpc(
                    'join_tree_by_code',
                    params: {'code': codeCtrl.text.trim()},
                  );
                  if (ctx.mounted) Navigator.pop(ctx);
                  await _loadTrees();
                },
                child: const Text(
                  'Join Existing Tree',
                  style: TextStyle(color: Colors.black87),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showPersonFormSheet({
    Person? existingPerson,
    Person? relative,
    String? relationType,
  }) async {
    if (_activeTree == null) return;
    final firstCtrl =
        TextEditingController(text: existingPerson?.firstName ?? '');
    final lastCtrl = TextEditingController(
        text: existingPerson?.lastName ?? relative?.lastName ?? '');
    final maidenCtrl =
        TextEditingController(text: existingPerson?.maidenName ?? '');
    final placeCtrl =
        TextEditingController(text: existingPerson?.birthPlace ?? '');
    final bioCtrl = TextEditingController(text: existingPerson?.bio ?? '');
    String? photoUrl = existingPerson?.photoUrl;
    bool uploadingPhoto = false;

    int gen = existingPerson?.generationLevel ?? relative?.generationLevel ?? 0;
    if (existingPerson == null) {
      if (relationType == 'parent') gen -= 1;
      if (relationType == 'child') gen += 1;
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existingPerson != null
                      ? 'Edit ${existingPerson.fullName}'
                      : relative == null
                          ? 'Add Family Member'
                          : 'Add ${relationType?.toUpperCase()} of ${relative.firstName}',
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 14),
                Center(
                  child: GestureDetector(
                    onTap: uploadingPhoto
                        ? null
                        : () async {
                            setModalState(() => uploadingPhoto = true);
                            final url = await PhotoService.pickAndUploadPortrait(
                                _activeTree!.id);
                            setModalState(() {
                              if (url != null) photoUrl = url;
                              uploadingPhoto = false;
                            });
                          },
                    child: Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        CircleAvatar(
                          radius: 40,
                          backgroundColor:
                              const Color(0xFF007AFF).withValues(alpha: 0.12),
                          backgroundImage: photoUrl != null
                              ? NetworkImage(photoUrl!)
                              : null,
                          child: uploadingPhoto
                              ? const CupertinoActivityIndicator()
                              : photoUrl == null
                                  ? const Icon(CupertinoIcons.camera_fill,
                                      size: 28, color: Color(0xFF007AFF))
                                  : null,
                        ),
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: const BoxDecoration(
                            color: Color(0xFF007AFF),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(CupertinoIcons.pencil,
                              size: 13, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: firstCtrl,
                        decoration: const InputDecoration(
                          labelText: 'First Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: lastCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Last Name',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: maidenCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Maiden / Birth Surname (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: placeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Birthplace / Village / City (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bioCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Short Bio / Notes (optional)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 16),
                CupertinoButton.filled(
                  onPressed: () async {
                    if (firstCtrl.text.trim().isEmpty) return;

                    if (existingPerson != null) {
                      await supabase.from('people').update({
                        'first_name': firstCtrl.text.trim(),
                        'last_name': lastCtrl.text.trim(),
                        'maiden_name': maidenCtrl.text.trim(),
                        'birth_place': placeCtrl.text.trim(),
                        'bio': bioCtrl.text.trim(),
                        'photo_url': photoUrl,
                      }).eq('id', existingPerson.id);
                    } else {
                      final newPerson = await supabase
                          .from('people')
                          .insert({
                            'tree_id': _activeTree!.id,
                            'first_name': firstCtrl.text.trim(),
                            'last_name': lastCtrl.text.trim(),
                            'maiden_name': maidenCtrl.text.trim(),
                            'birth_place': placeCtrl.text.trim(),
                            'bio': bioCtrl.text.trim(),
                            'photo_url': photoUrl,
                            'generation_level': gen,
                            'created_by': supabase.auth.currentUser!.id,
                          })
                          .select()
                          .single();

                      if (relative != null && relationType != null) {
                        await supabase.from('relationships').insert({
                          'tree_id': _activeTree!.id,
                          'person_a_id': relationType == 'parent'
                              ? newPerson['id']
                              : relative.id,
                          'person_b_id': relationType == 'parent'
                              ? relative.id
                              : newPerson['id'],
                          'relation_type': relationType == 'spouse'
                              ? 'spouse'
                              : 'parent_child',
                        });
                      }
                    }

                    if (ctx.mounted) Navigator.pop(ctx);
                    await _loadTreeData(_activeTree!.id);
                  },
                  child: Text(
                      existingPerson != null ? 'Update Member' : 'Save Member'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showPersonActions(Person person) {
    showCupertinoModalPopup(
      context: context,
      builder: (ctx) => CupertinoActionSheet(
        title: Text(person.fullName),
        message: Text(
          [
            if (person.maidenName != null && person.maidenName!.isNotEmpty)
              'née ${person.maidenName}',
            if (person.lifespan.isNotEmpty) person.lifespan,
            if (person.birthPlace != null && person.birthPlace!.isNotEmpty)
              person.birthPlace!,
            if (person.bio != null && person.bio!.isNotEmpty) person.bio!,
          ].join('\n'),
        ),
        actions: [
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(existingPerson: person);
            },
            child: const Text('Edit Profile & Photo'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'parent');
            },
            child: const Text('Add Parent'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'spouse');
            },
            child: const Text('Add Spouse / Partner'),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.pop(ctx);
              _showPersonFormSheet(relative: person, relationType: 'child');
            },
            child: const Text('Add Child'),
          ),
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.pop(ctx);
              await supabase.from('people').delete().eq('id', person.id);
              await _loadTreeData(_activeTree!.id);
            },
            child: const Text('Remove from Tree'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Close'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(CupertinoIcons.folder_badge_plus),
          tooltip: 'Switch / Create / Join Tree',
          onPressed: _showCreateOrJoinTreeDialog,
        ),
        title: _trees.isEmpty
            ? const Text('KulVriksh')
            : DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _activeTree?.id,
                  items: _trees
                      .map((t) => DropdownMenuItem(
                            value: t.id,
                            child: Text(
                              t.name,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ))
                      .toList(),
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() {
                      _activeTree = _trees.firstWhere((t) => t.id == id);
                    });
                    _loadTreeData(id);
                  },
                ),
              ),
        actions: [
          if (_activeTree != null)
            IconButton(
              icon: const Icon(CupertinoIcons.printer),
              tooltip: 'Print or Export PDF',
              onPressed: () => TreePrintService.openPrintPreview(
                context,
                tree: _activeTree!,
                people: _people,
                relationships: _relationships,
              ),
            ),
          if (_activeTree != null)
            IconButton(
              icon: const Icon(CupertinoIcons.person_add),
              tooltip: 'Share Invite Code',
              onPressed: () {
                Clipboard.setData(
                  ClipboardData(text: _activeTree!.inviteCode),
                );
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Invite code ${_activeTree!.inviteCode} copied! Share with family.',
                    ),
                  ),
                );
              },
            ),
          IconButton(
            icon: const Icon(CupertinoIcons.person_crop_circle),
            tooltip: 'Account & Privacy',
            onPressed: _showAccountSheet,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CupertinoActivityIndicator())
          : _activeTree == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(CupertinoIcons.tree,
                            size: 56, color: Colors.grey),
                        const SizedBox(height: 12),
                        const Text(
                          'Welcome to KulVriksh',
                          style: TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        const Text(
                          'Create a tree for your family or enter an invite code from a relative or friend.',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 20),
                        CupertinoButton.filled(
                          onPressed: _showCreateOrJoinTreeDialog,
                          child: const Text('Get Started'),
                        ),
                      ],
                    ),
                  ),
                )
              : _buildInteractiveTreeCanvas(),
      floatingActionButton: _activeTree == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showPersonFormSheet(),
              icon: const Icon(CupertinoIcons.add),
              label: const Text('Add Person'),
            ),
    );
  }

  Widget _buildInteractiveTreeCanvas() {
    if (_people.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
                'Your tree is empty. Start by adding yourself or an ancestor.'),
            const SizedBox(height: 12),
            CupertinoButton.filled(
              onPressed: () => _showPersonFormSheet(),
              child: const Text('Add First Person'),
            ),
          ],
        ),
      );
    }

    final Map<int, List<Person>> generations = {};
    for (final p in _people) {
      generations.putIfAbsent(p.generationLevel, () => []).add(p);
    }
    final sortedLevels = generations.keys.toList()..sort();

    const double cardWidth = 152;
    const double cardHeight = 136;
    const double horizontalGap = 28;
    const double verticalGap = 72;

    int maxCols = 1;
    for (final level in sortedLevels) {
      if (generations[level]!.length > maxCols) {
        maxCols = generations[level]!.length;
      }
    }

    final double canvasWidth = (maxCols * (cardWidth + horizontalGap)) + 200;
    final double canvasHeight =
        (sortedLevels.length * (cardHeight + verticalGap)) + 200;

    final Map<String, Offset> nodeCenters = {};
    final List<Widget> positionedCards = [];

    for (int rowIdx = 0; rowIdx < sortedLevels.length; rowIdx++) {
      final level = sortedLevels[rowIdx];
      final rowPeople = generations[level]!;
      final double rowWidth =
          rowPeople.length * cardWidth + (rowPeople.length - 1) * horizontalGap;
      final double startX = (canvasWidth - rowWidth) / 2;
      final double topY = 80 + rowIdx * (cardHeight + verticalGap);

      for (int colIdx = 0; colIdx < rowPeople.length; colIdx++) {
        final person = rowPeople[colIdx];
        final double leftX = startX + colIdx * (cardWidth + horizontalGap);

        nodeCenters[person.id] = Offset(
          leftX + cardWidth / 2,
          topY + cardHeight / 2,
        );

        positionedCards.add(
          Positioned(
            left: leftX,
            top: topY,
            width: cardWidth,
            height: cardHeight,
            child: GestureDetector(
              onTap: () => _showPersonActions(person),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.06),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor:
                          const Color(0xFF007AFF).withValues(alpha: 0.12),
                      backgroundImage: person.photoUrl != null
                          ? NetworkImage(person.photoUrl!)
                          : null,
                      child: person.photoUrl == null
                          ? Text(
                              person.firstName[0].toUpperCase(),
                              style: const TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF007AFF),
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      person.fullName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    if (person.lifespan.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          person.lifespan,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: Theme.of(context).hintColor,
                          ),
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

    return InteractiveViewer(
      constrained: false,
      boundaryMargin: const EdgeInsets.all(300),
      minScale: 0.35,
      maxScale: 2.5,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: Stack(
          children: [
            CustomPaint(
              size: Size(canvasWidth, canvasHeight),
              painter: TreeConnectorPainter(
                nodeCenters: nodeCenters,
                relationships: _relationships,
                lineColor: Theme.of(context).dividerColor,
                spouseColor: const Color(0xFF007AFF),
              ),
            ),
            ...positionedCards,
          ],
        ),
      ),
    );
  }
}
HOME

cat << 'PRIVACY' > docs/index.html
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>KulVriksh - Privacy Policy</title>
  <style>
    body { font-family: -apple-system, BlinkMacSystemFont, sans-serif; max-width: 680px; margin: 40px auto; padding: 0 20px; line-height: 1.6; color: #1c1c1e; }
    h1 { font-size: 28px; }
    h2 { font-size: 18px; margin-top: 24px; }
  </style>
</head>
<body>
  <h1>KulVriksh Privacy Policy</h1>
  <p>Last updated: December 2026</p>
  <p>KulVriksh is a private, collaborative family tree application. Your family records, portraits, and biographical notes belong solely to you and the family members you explicitly invite.</p>
  <h2>1. Data We Collect</h2>
  <p>We collect your email address for account authentication and the family tree details (names, dates, birthplaces, biographies, and portraits) that you voluntarily enter.</p>
  <h2>2. How Data Is Shared</h2>
  <p>Your family tree is strictly isolated and accessible only to users who join using your private 8-character invite code. We never sell, rent, or share your data with advertisers or third parties.</p>
  <h2>3. Account & Data Deletion</h2>
  <p>You can permanently delete your account and all associated family trees at any time directly inside the KulVriksh app under <strong>Account & Privacy &rarr; Delete Account &amp; All Data</strong>.</p>
</body>
</html>
PRIVACY

# Inject iOS Photo/Camera Permissions into Info.plist
python3 -c '
plist_path = "ios/Runner/Info.plist"
with open(plist_path, "r") as f:
    content = f.read()
insert = """\t<key>NSPhotoLibraryUsageDescription</key>
\t<string>KulVriksh needs access to your photo library to add portraits to family members.</string>
\t<key>NSCameraUsageDescription</key>
\t<string>KulVriksh needs camera access to take portraits of family members.</string>
</dict>"""
if "NSPhotoLibraryUsageDescription" not in content:
    content = content.replace("</dict>", insert)
    with open(plist_path, "w") as f:
        f.write(content)
'

git add .
git commit -m "Build complete KulVriksh iOS and Android app"
git push -u origin main
echo "✅ KulVriksh is completely built and pushed to GitHub!"
